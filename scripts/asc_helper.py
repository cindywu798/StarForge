#!/usr/bin/env python3
"""
Zero-dependency App Store Connect API helper (Python 3 stdlib + openssl).
Works identically on Linux and macOS GitHub Actions runners.

Environment variables required:
  ASC_ISSUER_ID   - App Store Connect API Issuer ID (UUID)
  ASC_KEY_ID      - App Store Connect API Key ID (10 chars)
  ASC_KEY_PATH    - Path to AuthKey_<KEY_ID>.p8 file

Commands:
  ensure-bundle-id <bundle_id> <name>
  check-app <bundle_id>
  next-build-number <bundle_id>
  ensure-internal-group <bundle_id> [group_name]
"""
import base64
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BASE_URL = "https://api.appstoreconnect.apple.com"


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def der_to_raw_es256(der: bytes) -> bytes:
    if len(der) < 8 or der[0] != 0x30:
        raise ValueError("Invalid DER ECDSA signature")
    idx = 2
    if der[1] & 0x80:
        idx += der[1] & 0x7F
    if der[idx] != 0x02:
        raise ValueError("Expected ASN.1 INTEGER for r")
    r_len = der[idx + 1]
    r_bytes = der[idx + 2 : idx + 2 + r_len]
    idx = idx + 2 + r_len
    if der[idx] != 0x02:
        raise ValueError("Expected ASN.1 INTEGER for s")
    s_len = der[idx + 1]
    s_bytes = der[idx + 2 : idx + 2 + s_len]
    r_int = int.from_bytes(r_bytes, "big")
    s_int = int.from_bytes(s_bytes, "big")
    return r_int.to_bytes(32, "big") + s_int.to_bytes(32, "big")


def make_jwt() -> str:
    issuer_id = os.environ["ASC_ISSUER_ID"].strip()
    key_id = os.environ["ASC_KEY_ID"].strip()
    key_path = os.environ["ASC_KEY_PATH"].strip()

    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {
        "iss": issuer_id,
        "iat": now - 30,
        "exp": now + 1140,
        "aud": "appstoreconnect-v1",
    }
    signing_input = (
        b64url(json.dumps(header, separators=(",", ":")).encode("utf-8"))
        + "."
        + b64url(json.dumps(payload, separators=(",", ":")).encode("utf-8"))
    ).encode("ascii")

    proc = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", key_path],
        input=signing_input,
        capture_output=True,
        check=True,
    )
    raw_sig = der_to_raw_es256(proc.stdout)
    return signing_input.decode("ascii") + "." + b64url(raw_sig)


def api_request(method: str, path: str, body: dict = None) -> dict:
    token = make_jwt()
    url = BASE_URL + path
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("Authorization", f"Bearer {token}")
    req.add_header("Accept", "application/json")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as exc:
        err_body = exc.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"ASC API {method} {path} failed ({exc.code}): {err_body}")


def ensure_bundle_id(bundle_id: str, name: str) -> str:
    q = urllib.parse.urlencode({"filter[identifier]": bundle_id})
    res = api_request("GET", f"/v1/bundleIds?{q}")
    for item in res.get("data", []):
        if item.get("attributes", {}).get("identifier") == bundle_id:
            print(f"Bundle ID already registered: {bundle_id} (id={item['id']})")
            return item["id"]

    created = api_request(
        "POST",
        "/v1/bundleIds",
        {
            "data": {
                "type": "bundleIds",
                "attributes": {
                    "identifier": bundle_id,
                    "name": name,
                    "platform": "IOS",
                },
            }
        },
    )
    bid = created["data"]["id"]
    print(f"Registered new Bundle ID: {bundle_id} (id={bid})")
    return bid


def find_app(bundle_id: str):
    q = urllib.parse.urlencode({"filter[bundleId]": bundle_id})
    res = api_request("GET", f"/v1/apps?{q}")
    for item in res.get("data", []):
        if item.get("attributes", {}).get("bundleId") == bundle_id:
            return item
    return None


def next_build_number(bundle_id: str) -> int:
    app = find_app(bundle_id)
    if not app:
        return 1
    app_id = app["id"]
    q = urllib.parse.urlencode({"filter[app]": app_id, "sort": "-uploadedDate", "limit": "20"})
    res = api_request("GET", f"/v1/builds?{q}")
    max_num = 0
    for b in res.get("data", []):
        ver = str(b.get("attributes", {}).get("version", "0"))
        if ver.isdigit():
            max_num = max(max_num, int(ver))
    return max_num + 1


def ensure_internal_group(bundle_id: str, group_name: str = "Internal Testers"):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    res = api_request("GET", f"/v1/apps/{app_id}/betaGroups")
    group_id = None
    for g in res.get("data", []):
        attrs = g.get("attributes", {})
        if attrs.get("isInternalGroup"):
            group_id = g["id"]
            print(f"Internal beta group already exists: {attrs.get('name')} (id={group_id})")
            break

    if not group_id:
        created = api_request(
            "POST",
            "/v1/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {
                        "name": group_name,
                        "isInternalGroup": True,
                        "hasAccessToAllBuilds": True,
                    },
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}}
                    },
                }
            },
        )
        group_id = created["data"]["id"]
        print(f"Created internal beta group with automatic build access: {group_id}")

    # Automatically invite all team users (Account Holder / Admin) if not already in group
    existing = api_request("GET", f"/v1/betaGroups/{group_id}/betaTesters").get("data", [])
    existing_emails = {
        (t.get("attributes", {}).get("email") or "").lower()
        for t in existing
    }
    users = api_request("GET", "/v1/users").get("data", [])
    for u in users:
        attrs = u.get("attributes", {})
        email = (attrs.get("username") or "").strip()
        if not email or email.lower() in existing_emails:
            continue
        first = attrs.get("firstName") or "Team"
        last = attrs.get("lastName") or "Tester"
        try:
            invited = api_request(
                "POST",
                "/v1/betaTesters",
                {
                    "data": {
                        "type": "betaTesters",
                        "attributes": {
                            "email": email,
                            "firstName": first,
                            "lastName": last,
                        },
                        "relationships": {
                            "betaGroups": {
                                "data": [{"type": "betaGroups", "id": group_id}]
                            }
                        },
                    }
                },
            )
            print(f"Invited internal tester {email} (id={invited['data']['id']})")
        except Exception as exc:
            print(f"Skipping tester {email}: {exc}")


def list_builds(bundle_id: str):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    q = urllib.parse.urlencode({"filter[app]": app_id, "sort": "-uploadedDate", "limit": "10"})
    res = api_request("GET", f"/v1/builds?{q}")
    print(f"=== TestFlight Builds for {bundle_id} (app_id={app_id}) ===")
    for b in res.get("data", []):
        a = b.get("attributes", {})
        print(
            f"  - Build {a.get('version')} | state={a.get('processingState')} | "
            f"expired={a.get('expired')} | uploaded={a.get('uploadedDate')}"
        )


def inspect_and_disable_xcode_cloud(bundle_id: str, disable: bool = True):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    q = urllib.parse.urlencode({"filter[app]": app_id})
    products = api_request("GET", f"/v1/ciProducts?{q}").get("data", [])
    if not products:
        print(f"No Xcode Cloud ciProducts found for {bundle_id} (app_id={app_id}).")
        return

    for prod in products:
        pid = prod["id"]
        pname = prod.get("attributes", {}).get("name")
        print(f"=== Xcode Cloud Product: {pname} (id={pid}) ===")
        workflows = api_request("GET", f"/v1/ciProducts/{pid}/workflows").get("data", [])
        if not workflows:
            print("  (No workflows configured)")
            continue
        for wf in workflows:
            wid = wf["id"]
            attrs = wf.get("attributes", {})
            wname = attrs.get("name")
            enabled = attrs.get("isEnabled")
            print(f"  Workflow: {wname} (id={wid}) | isEnabled={enabled}")

            # Show recent build runs for visibility
            try:
                runs = api_request("GET", f"/v1/ciWorkflows/{wid}/buildRuns?limit=5").get("data", [])
                for r in runs:
                    ra = r.get("attributes", {})
                    print(
                        f"    - Run #{ra.get('number')} | progress={ra.get('executionProgress')} | "
                        f"status={ra.get('completionStatus')} | started={ra.get('startedDate')}"
                    )
            except Exception as exc:
                print(f"    (Could not fetch buildRuns: {exc})")

            if disable and enabled:
                try:
                    updated = api_request(
                        "PATCH",
                        f"/v1/ciWorkflows/{wid}",
                        {
                            "data": {
                                "type": "ciWorkflows",
                                "id": wid,
                                "attributes": {"isEnabled": False},
                            }
                        },
                    )
                    new_enabled = updated.get("data", {}).get("attributes", {}).get("isEnabled")
                    print(f"  ✅ Disabled Xcode Cloud workflow '{wname}' (isEnabled={new_enabled})")
                except Exception as exc:
                    print(f"  ⚠️ Failed to disable workflow '{wname}': {exc}")


def check_review(bundle_id: str, submission_id: str = ""):
    app = find_app(bundle_id)
    if not app:
        print(f"App not found in App Store Connect for {bundle_id}")
        return
    app_id = app["id"]
    a_attrs = app.get("attributes", {})
    print(f"=== App Store Review Status for {bundle_id} (app_id={app_id}) ===")
    print(
        f"  App Name={a_attrs.get('name')} | primaryLocale={a_attrs.get('primaryLocale')} | "
        f"sku={a_attrs.get('sku')}"
    )

    # 1. App Store Versions + Build + AppStoreReviewDetail
    versions_res = api_request(
        "GET",
        f"/v1/apps/{app_id}/appStoreVersions?include=build,appStoreReviewDetail&limit=10",
    )
    included_map = {
        (inc.get("type"), inc.get("id")): inc
        for inc in versions_res.get("included", [])
    }
    print("\n--- App Store Versions ---")
    for v in versions_res.get("data", []):
        va = v.get("attributes", {})
        rels = v.get("relationships", {})
        b_ref = (rels.get("build") or {}).get("data")
        b_ver = None
        if b_ref:
            b_obj = included_map.get((b_ref.get("type"), b_ref.get("id")), {})
            b_ver = b_obj.get("attributes", {}).get("version")
        print(
            f"  Version {va.get('versionString')} (id={v['id']}) | "
            f"appStoreState={va.get('appStoreState')} | build={b_ver} | "
            f"releaseType={va.get('releaseType')} | created={va.get('createdDate')}"
        )

        # App Review Detail (Notes + Contact completeness + Attachments)
        d_ref = (rels.get("appStoreReviewDetail") or {}).get("data")
        detail_obj = None
        if d_ref:
            detail_obj = included_map.get((d_ref.get("type"), d_ref.get("id")))
        if not detail_obj:
            try:
                detail_obj = api_request(
                    "GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail"
                ).get("data")
            except Exception as exc:
                print(f"    (Could not fetch appStoreReviewDetail: {exc})")

        if detail_obj:
            da = detail_obj.get("attributes", {})
            contact_ok = all(
                bool((da.get(k) or "").strip())
                for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
            )
            notes = da.get("notes") or ""
            print(
                f"    ReviewDetail id={detail_obj['id']} | contactComplete={contact_ok} | "
                f"demoAccountRequired={da.get('demoAccountRequired')} | notesLen={len(notes)}"
            )
            if notes:
                print("    --- Review Notes ---")
                for line in notes.splitlines():
                    print(f"      {line}")
                print("    --- End Review Notes ---")
            else:
                print("    ⚠️ Review Notes is EMPTY!")

            try:
                atts = api_request(
                    "GET",
                    f"/v1/appStoreReviewDetails/{detail_obj['id']}/appStoreReviewAttachments",
                ).get("data", [])
                print(f"    Review Attachments ({len(atts)}):")
                for att in atts:
                    aa = att.get("attributes", {})
                    st = (aa.get("assetDeliveryState") or {}).get("state")
                    errs = (aa.get("assetDeliveryState") or {}).get("errors")
                    print(
                        f"      - {aa.get('fileName')} | size={aa.get('fileSize')} | "
                        f"state={st} | errors={errs}"
                    )
            except Exception as exc:
                print(f"    (Could not fetch review attachments: {exc})")

    # 2. Review Submissions (all recent + specific submission_id if given)
    print("\n--- Review Submissions ---")
    try:
        subs_res = api_request(
            "GET",
            f"/v1/apps/{app_id}/reviewSubmissions?include=items&limit=10",
        )
        sub_inc = {
            (inc.get("type"), inc.get("id")): inc
            for inc in subs_res.get("included", [])
        }
        for s in subs_res.get("data", []):
            sa = s.get("attributes", {})
            print(
                f"  Submission id={s['id']} | platform={sa.get('platform')} | "
                f"state={sa.get('state')} | submittedDate={sa.get('submittedDate')}"
            )
            item_refs = ((s.get("relationships") or {}).get("items") or {}).get("data", [])
            for iref in item_refs:
                iobj = sub_inc.get((iref.get("type"), iref.get("id")), {})
                ia = iobj.get("attributes", {})
                irels = iobj.get("relationships", {})
                targets = [
                    f"{k}:{v['data']['type']}/{v['data']['id']}"
                    for k, v in irels.items()
                    if isinstance(v, dict) and v.get("data")
                ]
                print(
                    f"    - Item id={iref.get('id')} | state={ia.get('state')} | "
                    f"targets={', '.join(targets) or 'n/a'}"
                )
    except Exception as exc:
        print(f"  (Could not list reviewSubmissions: {exc})")

    if submission_id:
        print(f"\n--- Direct Submission Lookup ({submission_id}) ---")
        try:
            sres = api_request(
                "GET", f"/v1/reviewSubmissions/{submission_id}?include=items"
            )
            s = sres.get("data", {})
            sa = s.get("attributes", {})
            print(
                f"  id={s.get('id')} | state={sa.get('state')} | "
                f"submittedDate={sa.get('submittedDate')} | platform={sa.get('platform')}"
            )
            for inc in sres.get("included", []):
                if inc.get("type") == "reviewSubmissionItems":
                    ia = inc.get("attributes", {})
                    print(f"    - Item id={inc.get('id')} | state={ia.get('state')}")
        except Exception as exc:
            print(f"  (Direct lookup failed: {exc})")


def invite_external_tester(bundle_id: str, email: str, build_version: str = "3", group_name: str = "Friends Beta"):
    app = find_app(bundle_id)
    if not app:
        raise RuntimeError(f"App not found for {bundle_id}")
    app_id = app["id"]
    print(f"=== Inviting External TestFlight Tester for {bundle_id} (app_id={app_id}) ===")

    # 1. Locate target VALID build
    q = urllib.parse.urlencode({"filter[app]": app_id, "sort": "-uploadedDate", "limit": "20"})
    builds = api_request("GET", f"/v1/builds?{q}").get("data", [])
    target_build = None
    for b in builds:
        a = b.get("attributes", {})
        if a.get("processingState") == "VALID" and str(a.get("version")) == str(build_version):
            target_build = b
            break
    if not target_build:
        for b in builds:
            if b.get("attributes", {}).get("processingState") == "VALID":
                target_build = b
                break
    if not target_build:
        raise RuntimeError(f"No VALID build found for {bundle_id}")
    build_id = target_build["id"]
    bver = target_build["attributes"]["version"]
    print(f"  [OK] Selected Build {bver} (id={build_id})")

    # 2. Fetch verified contact info from App Store Review Detail (kept in memory, redacted from logs)
    contact = {}
    try:
        vers = api_request("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=5").get("data", [])
        for v in vers:
            try:
                rd = api_request("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
                if rd:
                    a = rd.get("attributes", {})
                    for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail"):
                        if a.get(k):
                            contact[k] = a[k]
                    if len(contact) == 4:
                        break
            except Exception:
                continue
    except Exception as exc:
        print(f"  [WARN] Could not read appStoreReviewDetail contact: {exc}")

    # 3. Ensure betaAppReviewDetail has contact info + demoAccountRequired=False
    try:
        brd = api_request("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data")
        if brd:
            ba = brd.get("attributes", {})
            patch_attrs = {"demoAccountRequired": False}
            for k, v in contact.items():
                if not (ba.get(k) or "").strip():
                    patch_attrs[k] = v
            if not (ba.get("notes") or "").strip():
                patch_attrs["notes"] = (
                    "Meadow Match v1.0 (Build 3) is an offline-friendly 3-tile matching puzzle game. "
                    "No account or login is required; tap Play Level or Daily Challenge to play immediately."
                )
            api_request(
                "PATCH",
                f"/v1/betaAppReviewDetails/{brd['id']}",
                {"data": {"type": "betaAppReviewDetails", "id": brd["id"], "attributes": patch_attrs}},
            )
            print("  [OK] betaAppReviewDetail updated (contact redacted)")
    except Exception as exc:
        print(f"  [WARN] betaAppReviewDetail update skipped/failed: {exc}")

    # 4. Ensure betaAppLocalization (en-US) has feedbackEmail & description
    try:
        balocs = api_request("GET", f"/v1/apps/{app_id}/betaAppLocalizations").get("data", [])
        en_bal = next((x for x in balocs if x.get("attributes", {}).get("locale") == "en-US"), None)
        bal_attrs = {
            "description": "Meadow Match — Relaxing 3-tile layered puzzle adventure with 40 levels, Daily Challenge, and 3 themes.",
        }
        if contact.get("contactEmail"):
            bal_attrs["feedbackEmail"] = contact["contactEmail"]
        if en_bal:
            api_request(
                "PATCH",
                f"/v1/betaAppLocalizations/{en_bal['id']}",
                {"data": {"type": "betaAppLocalizations", "id": en_bal["id"], "attributes": bal_attrs}},
            )
        else:
            api_request(
                "POST",
                "/v1/betaAppLocalizations",
                {
                    "data": {
                        "type": "betaAppLocalizations",
                        "attributes": {"locale": "en-US", **bal_attrs},
                        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                    }
                },
            )
        print("  [OK] betaAppLocalization[en-US] updated")
    except Exception as exc:
        print(f"  [WARN] betaAppLocalization update warning: {exc}")

    # 5. Ensure betaBuildLocalization (en-US) has whatsNew
    try:
        bblocs = api_request("GET", f"/v1/builds/{build_id}/betaBuildLocalizations").get("data", [])
        en_bbl = next((x for x in bblocs if x.get("attributes", {}).get("locale") == "en-US"), None)
        whats_new = "Welcome to Meadow Match! Play 40 handcrafted 3-tile layered puzzle levels, today's Daily Challenge, and unlock 3 charming themes."
        if en_bbl:
            api_request(
                "PATCH",
                f"/v1/betaBuildLocalizations/{en_bbl['id']}",
                {"data": {"type": "betaBuildLocalizations", "id": en_bbl["id"], "attributes": {"whatsNew": whats_new}}},
            )
        else:
            api_request(
                "POST",
                "/v1/betaBuildLocalizations",
                {
                    "data": {
                        "type": "betaBuildLocalizations",
                        "attributes": {"locale": "en-US", "whatsNew": whats_new},
                        "relationships": {"build": {"data": {"type": "builds", "id": build_id}}},
                    }
                },
            )
        print("  [OK] betaBuildLocalization[en-US] updated")
    except Exception as exc:
        print(f"  [WARN] betaBuildLocalization update warning: {exc}")

    # 6. Find or create External Beta Group (isInternalGroup=False)
    groups = api_request("GET", f"/v1/apps/{app_id}/betaGroups").get("data", [])
    ext_group = next(
        (g for g in groups if not g.get("attributes", {}).get("isInternalGroup") and g.get("attributes", {}).get("name") == group_name),
        None,
    )
    if not ext_group:
        ext_group = next((g for g in groups if not g.get("attributes", {}).get("isInternalGroup")), None)
    if not ext_group:
        ext_group = api_request(
            "POST",
            "/v1/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {
                        "name": group_name,
                        "isInternalGroup": False,
                        "publicLinkEnabled": False,
                    },
                    "relationships": {
                        "app": {"data": {"type": "apps", "id": app_id}},
                    },
                }
            },
        )["data"]
        print(f"  [OK] Created external beta group '{group_name}' (id={ext_group['id']})")
    else:
        print(f"  [OK] Using external beta group '{ext_group['attributes'].get('name')}' (id={ext_group['id']})")
    group_id = ext_group["id"]

    # 7. Attach target build to external beta group
    try:
        api_request(
            "POST",
            f"/v1/betaGroups/{group_id}/relationships/builds",
            {"data": [{"type": "builds", "id": build_id}]},
        )
        print(f"  [OK] Attached Build {bver} to external beta group")
    except Exception as exc:
        print(f"  [INFO] Build attach response: {exc}")

    # 8. Add tester email to external beta group (creates or links existing tester)
    email_clean = email.strip()
    eq = urllib.parse.urlencode({"filter[email]": email_clean})
    found_testers = api_request("GET", f"/v1/betaTesters?{eq}").get("data", [])
    tester_id = None
    if found_testers:
        tester_id = found_testers[0]["id"]
        api_request(
            "POST",
            f"/v1/betaGroups/{group_id}/relationships/betaTesters",
            {"data": [{"type": "betaTesters", "id": tester_id}]},
        )
        print(f"  [OK] Added existing betaTester {email_clean} (id={tester_id}) to external group")
    else:
        created_t = api_request(
            "POST",
            "/v1/betaTesters",
            {
                "data": {
                    "type": "betaTesters",
                    "attributes": {
                        "email": email_clean,
                        "firstName": "Beta",
                        "lastName": "Tester",
                    },
                    "relationships": {
                        "betaGroups": {"data": [{"type": "betaGroups", "id": group_id}]},
                    },
                }
            },
        )["data"]
        tester_id = created_t["id"]
        print(f"  [OK] Created & invited betaTester {email_clean} (id={tester_id})")

    # 9. Ensure Beta App Review submission exists for this build (required for first external build)
    beta_review_state = "UNKNOWN"
    try:
        existing_sub = api_request("GET", f"/v1/builds/{build_id}/betaAppReviewSubmission").get("data")
        if existing_sub:
            beta_review_state = existing_sub.get("attributes", {}).get("betaReviewState", "EXISTING")
            print(f"  [OK] Existing Beta App Review submission: state={beta_review_state}")
        else:
            sub = api_request(
                "POST",
                "/v1/betaAppReviewSubmissions",
                {
                    "data": {
                        "type": "betaAppReviewSubmissions",
                        "relationships": {
                            "build": {"data": {"type": "builds", "id": build_id}},
                        },
                    }
                },
            )["data"]
            beta_review_state = sub.get("attributes", {}).get("betaReviewState", "SUBMITTED")
            print(f"  [OK] Submitted Build {bver} to Beta App Review: state={beta_review_state}")
    except Exception as exc:
        print(f"  [INFO] Beta App Review submission check: {exc}")

    # 10. Attempt explicit betaTesterInvitation (succeeds immediately if build is already APPROVED for external testing)
    if tester_id:
        try:
            inv = api_request(
                "POST",
                "/v1/betaTesterInvitations",
                {
                    "data": {
                        "type": "betaTesterInvitations",
                        "relationships": {
                            "app": {"data": {"type": "apps", "id": app_id}},
                            "betaTester": {"data": {"type": "betaTesters", "id": tester_id}},
                        },
                    }
                },
            )
            print(f"  [OK] Sent explicit TestFlight invitation email (id={inv.get('data', {}).get('id')})")
        except Exception as exc:
            print(f"  [INFO] Explicit invitation pending Beta App Review approval ({beta_review_state}): {exc}")


def check_testers(bundle_id: str):
    app = find_app(bundle_id)
    if not app:
        raise RuntimeError(f"App not found for {bundle_id}")
    app_id = app["id"]
    print(f"=== ASC Users & TestFlight Groups for {bundle_id} (app_id={app_id}) ===")

    try:
        users = api_request("GET", "/v1/users?limit=50").get("data", [])
        print(f"--- ASC Team Users ({len(users)}) ---")
        for u in users:
            a = u.get("attributes", {})
            uname = a.get("username") or ""
            masked = uname[:2] + "***@" + uname.split("@")[1] if "@" in uname else uname
            print(f"  - id={u['id']} | user={masked} | roles={a.get('roles')} | allApps={a.get('allAppsVisible')}")
    except Exception as exc:
        print(f"  (users check failed: {exc})")

    try:
        invs = api_request("GET", "/v1/userInvitations?limit=50").get("data", [])
        print(f"--- Pending User Invitations ({len(invs)}) ---")
        for inv in invs:
            a = inv.get("attributes", {})
            email = a.get("email") or ""
            masked = email[:2] + "***@" + email.split("@")[1] if "@" in email else email
            print(f"  - id={inv['id']} | email={masked} | roles={a.get('roles')} | exp={a.get('expirationDate')}")
    except Exception as exc:
        print(f"  (userInvitations check failed: {exc})")

    groups = api_request("GET", f"/v1/apps/{app_id}/betaGroups").get("data", [])
    print(f"--- Beta Groups ({len(groups)}) ---")
    for g in groups:
        a = g.get("attributes", {})
        testers = api_request("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=50").get("data", [])
        builds = api_request("GET", f"/v1/betaGroups/{g['id']}/builds?limit=10").get("data", [])
        bvers = [b.get("attributes", {}).get("version") for b in builds]
        print(
            f"  - {a.get('name')} (id={g['id']}) | internal={a.get('isInternalGroup')} | "
            f"publicLink={a.get('publicLinkEnabled')} | testers={len(testers)} | builds={bvers}"
        )
        for t in testers:
            ta = t.get("attributes", {})
            em = ta.get("email") or ""
            masked = em[:3] + "***@" + em.split("@")[1] if "@" in em else em
            print(f"      * {masked} | state={ta.get('state')} | inviteType={ta.get('inviteType')}")


def _mask_email(email: str) -> str:
    if "@" in email:
        local, dom = email.split("@", 1)
        return f"{local[:3]}***@{dom}"
    return email


def invite_internal_users(bundle_id: str, emails_csv: str, first_name: str = "Meadow", last_name: str = "Tester"):
    app = find_app(bundle_id)
    if not app:
        raise RuntimeError(f"App not found for {bundle_id}")
    app_id = app["id"]
    emails = [e.strip() for e in emails_csv.split(",") if e.strip()]
    if not emails:
        raise RuntimeError("No emails provided")

    print(f"=== Inviting ASC Users (MARKETING, scoped to {bundle_id} / app_id={app_id}) ===")
    existing_users = api_request("GET", "/v1/users?limit=100").get("data", [])
    existing_user_map = {
        (u.get("attributes", {}).get("username") or "").lower(): u
        for u in existing_users
    }
    pending_invs = api_request("GET", "/v1/userInvitations?limit=100").get("data", [])
    pending_inv_map = {
        (inv.get("attributes", {}).get("email") or "").lower(): inv
        for inv in pending_invs
    }

    ready_emails = []
    for em in emails:
        key = em.lower()
        masked = _mask_email(em)
        if key in existing_user_map:
            u = existing_user_map[key]
            print(f"  [OK] Already an ASC user: {masked} (id={u['id']}, roles={u.get('attributes', {}).get('roles')})")
            ready_emails.append(em)
            continue
        if key in pending_inv_map:
            inv = pending_inv_map[key]
            print(f"  [OK] Pending ASC invitation already exists for {masked} (id={inv['id']}, exp={inv.get('attributes', {}).get('expirationDate')})")
            continue

        payload = {
            "data": {
                "type": "userInvitations",
                "attributes": {
                    "email": em,
                    "firstName": first_name,
                    "lastName": last_name,
                    "roles": ["MARKETING"],
                    "allAppsVisible": False,
                    "provisioningAllowed": False,
                },
                "relationships": {
                    "visibleApps": {
                        "data": [{"type": "apps", "id": app_id}],
                    }
                },
            }
        }
        try:
            created = api_request("POST", "/v1/userInvitations", payload)["data"]
        except Exception as exc:
            # Fallback in case provisioningAllowed is disallowed for MARKETING on Individual accounts
            print(f"  [INFO] First attempt note for {masked}: {exc}")
            payload["data"]["attributes"].pop("provisioningAllowed", None)
            created = api_request("POST", "/v1/userInvitations", payload)["data"]
        ca = created.get("attributes", {})
        print(
            f"  [OK] Sent ASC team invitation to {masked} | id={created['id']} | "
            f"roles={ca.get('roles')} | allApps={ca.get('allAppsVisible')} | exp={ca.get('expirationDate')}"
        )

    if ready_emails:
        add_internal_testers(bundle_id, ",".join(ready_emails))


def add_internal_testers(bundle_id: str, emails_csv: str = "", build_version: str = "3"):
    """Add accepted ASC users to an internal TestFlight group (auto-removing from external groups first)."""
    app = find_app(bundle_id)
    if not app:
        raise RuntimeError(f"App not found for {bundle_id}")
    app_id = app["id"]
    raw_tokens = [e.strip() for e in emails_csv.split(",") if e.strip()]
    match_marketing = any(t.lower() == "role:marketing" for t in raw_tokens)
    target_emails = {t.lower() for t in raw_tokens if t.lower() != "role:marketing"}

    print(f"=== Syncing Internal TestFlight Testers for {bundle_id} (app_id={app_id}) ===")
    # Locate target clean build (default Build 3)
    bq = urllib.parse.urlencode({"filter[app]": app_id, "sort": "-uploadedDate", "limit": "20"})
    builds = api_request("GET", f"/v1/builds?{bq}").get("data", [])
    target_build = next(
        (b for b in builds if b.get("attributes", {}).get("processingState") == "VALID" and str(b.get("attributes", {}).get("version")) == str(build_version)),
        None,
    )

    groups = api_request("GET", f"/v1/apps/{app_id}/betaGroups").get("data", [])
    # Prefer a dedicated internal group pinned to clean Build 3; fall back to existing internal group
    internal_group = next(
        (g for g in groups if g.get("attributes", {}).get("isInternalGroup") and g.get("attributes", {}).get("name") == "Friends Internal"),
        None,
    )
    if not internal_group and target_build:
        try:
            internal_group = api_request(
                "POST",
                "/v1/betaGroups",
                {
                    "data": {
                        "type": "betaGroups",
                        "attributes": {
                            "name": "Friends Internal",
                            "isInternalGroup": True,
                            "hasAccessToAllBuilds": False,
                        },
                        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                    }
                },
            )["data"]
            print(f"  [OK] Created internal group 'Friends Internal' (id={internal_group['id']})")
        except Exception as exc:
            print(f"  [INFO] Could not create dedicated internal group ({exc}); falling back to existing internal group")

    if not internal_group:
        internal_group = next((g for g in groups if g.get("attributes", {}).get("isInternalGroup")), None)
    if not internal_group:
        internal_group = api_request(
            "POST",
            "/v1/betaGroups",
            {
                "data": {
                    "type": "betaGroups",
                    "attributes": {
                        "name": "Internal Testers",
                        "isInternalGroup": True,
                        "hasAccessToAllBuilds": True,
                    },
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            },
        )["data"]
        print(f"  [OK] Created internal group (id={internal_group['id']})")
    else:
        print(f"  [OK] Using internal group '{internal_group.get('attributes', {}).get('name')}' (id={internal_group['id']})")
    int_gid = internal_group["id"]

    # Ensure clean Build 3 is attached if this internal group doesn't auto-include all builds
    if target_build and not internal_group.get("attributes", {}).get("hasAccessToAllBuilds", False):
        try:
            api_request(
                "POST",
                f"/v1/betaGroups/{int_gid}/relationships/builds",
                {"data": [{"type": "builds", "id": target_build["id"]}]},
            )
            print(f"  [OK] Attached clean Build {build_version} (id={target_build['id']}) to internal group")
        except Exception as exc:
            print(f"  [INFO] Build attach note: {exc}")

    # Map existing external testers so we can remove conflicts before internal invite
    ext_groups = [g for g in groups if not g.get("attributes", {}).get("isInternalGroup")]
    existing_internal = api_request("GET", f"/v1/betaGroups/{int_gid}/betaTesters?limit=100").get("data", [])
    internal_emails = {(t.get("attributes", {}).get("email") or "").lower() for t in existing_internal}

    users = api_request("GET", "/v1/users?limit=100").get("data", [])
    eligible_roles = {"ACCOUNT_HOLDER", "ADMIN", "APP_MANAGER", "DEVELOPER", "MARKETING"}
    matched_any = False

    for u in users:
        ua = u.get("attributes", {})
        uname = (ua.get("username") or "").strip()
        uroles = set(ua.get("roles") or [])
        if not uname or not (uroles & eligible_roles):
            continue
        is_target = False
        if target_emails and uname.lower() in target_emails:
            is_target = True
        if match_marketing and uroles == {"MARKETING"}:
            is_target = True
        if not target_emails and not match_marketing:
            is_target = True
        if not is_target:
            continue

        matched_any = True
        masked = _mask_email(uname)
        if uname.lower() in internal_emails:
            print(f"  [OK] Already in internal group: {masked}")
            continue

        # Remove from external groups if present (Apple forbids same user in both internal & external)
        for eg in ext_groups:
            eg_testers = api_request("GET", f"/v1/betaGroups/{eg['id']}/betaTesters?limit=100").get("data", [])
            for et in eg_testers:
                et_email = (et.get("attributes", {}).get("email") or "").lower()
                if et_email == uname.lower() or et_email in target_emails:
                    try:
                        api_request(
                            "DELETE",
                            f"/v1/betaGroups/{eg['id']}/relationships/betaTesters",
                            {"data": [{"type": "betaTesters", "id": et["id"]}]},
                        )
                        print(f"  [OK] Removed {_mask_email(et_email)} from external group '{eg.get('attributes', {}).get('name')}'")
                    except Exception as exc:
                        print(f"  [WARN] Could not remove {_mask_email(et_email)} from external group: {exc}")

        # Check if betaTester record already exists
        eq = urllib.parse.urlencode({"filter[email]": uname})
        existing_bt = api_request("GET", f"/v1/betaTesters?{eq}").get("data", [])
        tester_id = None
        if existing_bt:
            tester_id = existing_bt[0]["id"]
            try:
                api_request(
                    "POST",
                    f"/v1/betaGroups/{int_gid}/relationships/betaTesters",
                    {"data": [{"type": "betaTesters", "id": tester_id}]},
                )
                print(f"  [OK] Added existing betaTester {masked} (id={tester_id}) to internal group")
            except Exception as exc:
                print(f"  [WARN] Link existing betaTester {masked}: {exc}")
        else:
            created_bt = api_request(
                "POST",
                "/v1/betaTesters",
                {
                    "data": {
                        "type": "betaTesters",
                        "attributes": {
                            "email": uname,
                            "firstName": ua.get("firstName") or "Meadow",
                            "lastName": ua.get("lastName") or "Tester",
                        },
                        "relationships": {
                            "betaGroups": {"data": [{"type": "betaGroups", "id": int_gid}]}
                        },
                    }
                },
            )["data"]
            tester_id = created_bt["id"]
            print(f"  [OK] Invited internal tester {masked} (id={tester_id})")

        # Trigger explicit TestFlight invitation email if needed
        if tester_id:
            try:
                inv = api_request(
                    "POST",
                    "/v1/betaTesterInvitations",
                    {
                        "data": {
                            "type": "betaTesterInvitations",
                            "relationships": {
                                "app": {"data": {"type": "apps", "id": app_id}},
                                "betaTester": {"data": {"type": "betaTesters", "id": tester_id}},
                            },
                        }
                    },
                )
                print(f"  [OK] Sent instant internal TestFlight invite to {masked} (id={inv.get('data', {}).get('id')})")
            except Exception as exc:
                print(f"  [INFO] Explicit internal invite response for {masked}: {exc}")

    if not matched_any:
        print("  [INFO] Target user(s) have not accepted the ASC team invitation yet (still pending in userInvitations).")

    print("")
    check_testers(bundle_id)


def main():
    if len(sys.argv) < 2:
        print(
            "Usage: asc_helper.py <ensure-bundle-id|check-app|next-build-number|"
            "ensure-internal-group|list-apps|list-builds|disable-xcode-cloud|"
            "check-xcode-cloud|check-review|invite-external-tester|check-testers|"
            "invite-internal-users|add-internal-testers> ..."
        )
        sys.exit(2)
    cmd = sys.argv[1]
    if cmd == "ensure-bundle-id":
        ensure_bundle_id(sys.argv[2], sys.argv[3])
    elif cmd == "check-app":
        app = find_app(sys.argv[2])
        if app:
            attrs = app.get("attributes", {})
            print(f"FOUND app_id={app['id']} name={attrs.get('name')} bundleId={attrs.get('bundleId')}")
            sys.exit(0)
        else:
            print(f"NOT_FOUND bundleId={sys.argv[2]}")
            sys.exit(3)
    elif cmd == "next-build-number":
        print(next_build_number(sys.argv[2]))
    elif cmd == "ensure-internal-group":
        gname = sys.argv[3] if len(sys.argv) > 3 else "Internal Testers"
        ensure_internal_group(sys.argv[2], gname)
    elif cmd == "list-apps":
        res = api_request("GET", "/v1/apps?limit=50")
        for item in res.get("data", []):
            a = item.get("attributes", {})
            print(f"  - {a.get('name')} | {a.get('bundleId')} | id={item['id']}")
    elif cmd == "list-builds":
        list_builds(sys.argv[2])
    elif cmd == "check-xcode-cloud":
        inspect_and_disable_xcode_cloud(sys.argv[2], disable=False)
    elif cmd == "disable-xcode-cloud":
        inspect_and_disable_xcode_cloud(sys.argv[2], disable=True)
    elif cmd == "check-review":
        sub_id = sys.argv[3] if len(sys.argv) > 3 else ""
        check_review(sys.argv[2], sub_id)
    elif cmd == "invite-external-tester":
        email = sys.argv[3]
        bver = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] else "3"
        invite_external_tester(sys.argv[2], email, bver)
    elif cmd == "check-testers":
        check_testers(sys.argv[2])
    elif cmd == "invite-internal-users":
        emails_csv = sys.argv[3]
        first = sys.argv[4] if len(sys.argv) > 4 and sys.argv[4] else "Meadow"
        last = sys.argv[5] if len(sys.argv) > 5 and sys.argv[5] else "Tester"
        invite_internal_users(sys.argv[2], emails_csv, first, last)
    elif cmd == "add-internal-testers":
        emails_csv = sys.argv[3] if len(sys.argv) > 3 else ""
        add_internal_testers(sys.argv[2], emails_csv)
    else:
        print(f"Unknown command: {cmd}")
        sys.exit(2)


if __name__ == "__main__":
    main()
