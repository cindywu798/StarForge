import SwiftUI

struct BattleScreenView: View {
    @StateObject private var engine: RTSGameEngine
    @State private var scene: BattlefieldScene
    @State private var showPauseMenu = false
    @State private var showControlsGuide = false
    @State private var showBriefingBanner = true

    let onExitToMenu: () -> Void
    let onNextMission: ((CampaignMission) -> Void)?
    let onRestart: () -> Void

    init(skirmish: SkirmishSetup, onExitToMenu: @escaping () -> Void, onRestart: @escaping () -> Void) {
        let eng = RTSGameEngine(skirmish: skirmish)
        let scn = BattlefieldScene(engine: eng, size: CGSize(width: 1180, height: 820))
        eng.onRequestCameraFocus = { [weak scn] pos in scn?.focusCamera(on: pos) }
        eng.onSoundEvent = { ev in SoundEngine.shared.play(ev) }
        eng.onHapticEvent = { ev in HapticsManager.shared.play(ev) }
        _engine = StateObject(wrappedValue: eng)
        _scene = State(initialValue: scn)
        self.onExitToMenu = onExitToMenu
        self.onNextMission = nil
        self.onRestart = onRestart
    }

    init(mission: CampaignMission, onExitToMenu: @escaping () -> Void, onRestart: @escaping () -> Void, onNextMission: ((CampaignMission) -> Void)?) {
        let eng = RTSGameEngine(mission: mission)
        let scn = BattlefieldScene(engine: eng, size: CGSize(width: 1180, height: 820))
        eng.onRequestCameraFocus = { [weak scn] pos in scn?.focusCamera(on: pos) }
        eng.onSoundEvent = { ev in SoundEngine.shared.play(ev) }
        eng.onHapticEvent = { ev in HapticsManager.shared.play(ev) }
        _engine = StateObject(wrappedValue: eng)
        _scene = State(initialValue: scn)
        self.onExitToMenu = onExitToMenu
        self.onNextMission = onNextMission
        self.onRestart = onRestart
    }

    var body: some View {
        let _ = engine.hudRevision

        GeometryReader { geo in
            let isCompact = geo.size.height < 520 || geo.size.width < 820

            ZStack {
                // Full-screen 2.5D SpriteKit Battlefield
                BattlefieldContainerView(engine: engine, scene: scene)
                    .ignoresSafeArea()

                // HUD Chrome
                VStack(spacing: 0) {
                    topResourceBar(isCompact: isCompact)

                    // Sub-bar: Objectives (left), Mode Hint (center), Tactical Alerts (right)
                    HStack(alignment: .top, spacing: 10) {
                        if !engine.objectives.isEmpty {
                            objectivesPanel
                        }

                        Spacer(minLength: 0)

                        if engine.commandMode != .normal {
                            activeModeBanner
                        }

                        Spacer(minLength: 0)

                        alertsStack
                    }
                    .padding(.horizontal, isCompact ? 8 : 14)
                    .padding(.top, 6)

                    Spacer(minLength: 0)

                    // Optional Campaign Briefing Toast on launch
                    if let m = engine.mission, showBriefingBanner {
                        missionBriefingCard(m)
                            .padding(.bottom, 6)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }

                    // Bottom Classic 3-Zone Tactical Command Console
                    CommandConsoleView(engine: engine, scene: scene, isCompact: isCompact)
                }

                // Controls Guide Sheet
                if showControlsGuide {
                    controlsOverlay
                }

                // Pause Overlay
                if showPauseMenu {
                    pauseOverlay
                }

                // Post-Game Telemetry Debrief
                if let summary = engine.matchSummary {
                    PostGameSummaryView(
                        summary: summary,
                        onRematch: onRestart,
                        onNextMission: nextMissionIfAvailable,
                        onReturnMenu: onExitToMenu
                    )
                    .transition(.opacity)
                }
            }
        }
        .statusBarHidden(true)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 9.0) {
                withAnimation { showBriefingBanner = false }
            }
        }
    }

    private var nextMissionIfAvailable: (() -> Void)? {
        guard let m = engine.mission,
              let next = MapCatalog.campaignMissions.first(where: { $0.id == m.id + 1 }),
              let cb = onNextMission else { return nil }
        return { cb(next) }
    }

    // MARK: - Top Tactical Resource Bar

    private func topResourceBar(isCompact: Bool) -> some View {
        let econ = engine.playerEcon
        let supplyFull = econ.supplyUsed >= econ.supplyCap

        return HStack(spacing: isCompact ? 8 : 14) {
            // Faction & Match Title
            HStack(spacing: 6) {
                Image(systemName: engine.playerFaction.iconName)
                    .foregroundColor(engine.playerFaction.accentColor)
                Text(engine.mission?.title ?? engine.map.config.displayName)
                    .font(.system(size: isCompact ? 11 : 13, weight: .bold))
                    .foregroundColor(SFTheme.textPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .scifiPanel(border: engine.playerFaction.accentColor.opacity(0.55), radius: 8)

            Spacer(minLength: 0)

            // Resources Pill (Crystals + Plasma Gas + Supply + Upgrades)
            HStack(spacing: isCompact ? 10 : 18) {
                resourceReadout(icon: "rhombus.fill", value: "\(econ.crystals)", color: SFTheme.crystalBlue, label: L10n.t("CRYSTALS", "晶体"))
                resourceReadout(icon: "flame.fill", value: "\(econ.gas)", color: SFTheme.gasGreen, label: L10n.t("GAS", "瓦斯"))
                resourceReadout(
                    icon: "person.3.fill",
                    value: "\(econ.supplyUsed)/\(econ.supplyCap)",
                    color: supplyFull ? SFTheme.dangerRed : SFTheme.supplyGold,
                    label: L10n.t("SUPPLY", "人口")
                )

                if !isCompact {
                    Divider().frame(height: 18).background(Color.white.opacity(0.18))
                    HStack(spacing: 8) {
                        Label("+\(econ.weaponLevel)", systemImage: "burst.fill")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(SFTheme.supplyGold)
                        Label("+\(econ.armorLevel)", systemImage: "shield.fill")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(SFTheme.crystalBlue)
                    }
                }
            }
            .padding(.horizontal, isCompact ? 10 : 16)
            .padding(.vertical, 5)
            .scifiPanel(border: supplyFull ? SFTheme.dangerRed.opacity(0.85) : SFTheme.borderCyan.opacity(0.5), radius: 8)

            Spacer(minLength: 0)

            // Timer + Speed + Help + Pause
            HStack(spacing: 6) {
                Text(SFTheme.formatTime(engine.elapsedTime))
                    .font(.system(size: isCompact ? 11 : 13, weight: .bold, design: .monospaced))
                    .foregroundColor(SFTheme.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .scifiPanel(radius: 7)

                Button {
                    let all = GameSpeed.allCases
                    if let idx = all.firstIndex(of: engine.gameSpeed) {
                        engine.gameSpeed = all[(idx + 1) % all.count]
                    }
                    HapticsManager.shared.play(.light)
                } label: {
                    Text(engine.gameSpeed.label)
                        .font(.system(size: isCompact ? 11 : 12, weight: .heavy, design: .monospaced))
                        .foregroundColor(engine.gameSpeed == .normal ? SFTheme.textPrimary : SFTheme.supplyGold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .scifiPanel(radius: 7)
                }
                .buttonStyle(.plain)

                Button {
                    showControlsGuide = true
                    engine.isPaused = true
                } label: {
                    Image(systemName: "questionmark.circle.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(SFTheme.crystalBlue)
                        .padding(6)
                        .scifiPanel(radius: 7)
                }
                .buttonStyle(.plain)

                Button {
                    engine.isPaused = true
                    showPauseMenu = true
                } label: {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .padding(6)
                        .scifiPanel(radius: 7)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, isCompact ? 8 : 14)
        .padding(.top, isCompact ? 4 : 8)
    }

    private func resourceReadout(icon: String, value: String, color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.system(size: 13, weight: .heavy, design: .monospaced))
                    .foregroundColor(color == SFTheme.dangerRed ? SFTheme.dangerRed : .white)
                Text(label)
                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                    .foregroundColor(SFTheme.textMuted)
            }
        }
    }

    // MARK: - Objectives, Mode Banner & Alerts

    private var objectivesPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "target")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(SFTheme.supplyGold)
                Text(L10n.t("OBJECTIVES", "战役目标"))
                    .font(.system(size: 9.5, weight: .heavy, design: .monospaced))
                    .foregroundColor(SFTheme.supplyGold)
                if let survive = engine.mission?.surviveSeconds, engine.elapsedTime < survive {
                    Spacer(minLength: 6)
                    Text(SFTheme.formatTime(survive - engine.elapsedTime))
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundColor(SFTheme.crystalBlue)
                }
            }
            ForEach(engine.objectives) { obj in
                HStack(spacing: 5) {
                    Image(systemName: obj.completed ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(obj.completed ? SFTheme.gasGreen : SFTheme.textMuted)
                    Text(obj.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(obj.completed ? SFTheme.gasGreen : SFTheme.textPrimary)
                        .strikethrough(obj.completed)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .scifiPanel(border: SFTheme.supplyGold.opacity(0.45), radius: 8)
    }

    private var activeModeBanner: some View {
        let prompt: String
        switch engine.commandMode {
        case .attackMove:
            prompt = L10n.t("ATTACK-MOVE: Tap terrain or Minimap", "攻击移动：点击战场或小地图")
        case .patrol:
            prompt = L10n.t("PATROL: Tap destination point", "巡逻：点击目标巡逻点")
        case .rallyPoint:
            prompt = L10n.t("RALLY POINT: Tap destination", "集结点：点击部队集合位置")
        case .buildPlacement(let k):
            prompt = L10n.t("BUILD \(k.spec.nameEn.uppercased()): Drag or tap valid ground", "建造 \(k.spec.nameZh)：拖动预览并点击空地放置")
        case .abilityTarget(let ab):
            prompt = L10n.t("\(ab.title.uppercased()): Tap target location", "\(ab.title)：点击目标位置释放")
        case .normal:
            prompt = ""
        }

        return Button {
            engine.commandMode = .normal
        } label: {
            HStack(spacing: 8) {
                Text(prompt)
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundColor(.black)
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.black.opacity(0.75))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(SFTheme.supplyGold))
            .shadow(color: SFTheme.supplyGold.opacity(0.45), radius: 8)
        }
        .buttonStyle(.plain)
    }

    private var alertsStack: some View {
        VStack(alignment: .trailing, spacing: 4) {
            ForEach(engine.activeAlerts.prefix(3)) { alert in
                Button {
                    if let pos = alert.worldPosition {
                        scene.focusCamera(on: pos)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: alert.isDanger ? "exclamationmark.triangle.fill" : "antenna.radiowaves.left.and.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(alert.isDanger ? SFTheme.dangerRed : SFTheme.crystalBlue)
                        Text(alert.message)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .scifiPanel(border: (alert.isDanger ? SFTheme.dangerRed : SFTheme.crystalBlue).opacity(0.65), radius: 7)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func missionBriefingCard(_ m: CampaignMission) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "radio.fill")
                .font(.system(size: 18))
                .foregroundColor(SFTheme.crystalBlue)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("TACTICAL BRIEFING — \(m.titleEn)", "战术简报 — \(m.titleZh)"))
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundColor(SFTheme.crystalBlue)
                Text(m.briefing)
                    .font(.system(size: 11.5))
                    .foregroundColor(.white)
                    .lineLimit(2)
            }
            Button {
                withAnimation { showBriefingBanner = false }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(SFTheme.textMuted)
                    .padding(6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: 640)
        .scifiPanel(border: SFTheme.crystalBlue.opacity(0.7), radius: 10)
    }

    // MARK: - Pause & Controls Overlays

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 14) {
                Text(L10n.t("COMMAND PAUSED", "指挥暂停"))
                    .font(.system(size: 22, weight: .black, design: .monospaced))
                    .foregroundColor(SFTheme.crystalBlue)

                VStack(spacing: 10) {
                    menuButton(title: L10n.t("Resume Battle", "继续战斗"), icon: "play.fill", accent: SFTheme.gasGreen) {
                        showPauseMenu = false
                        engine.isPaused = false
                    }
                    menuButton(title: L10n.t("Controls & Hotkeys", "触控与快捷键说明"), icon: "hand.tap.fill", accent: SFTheme.crystalBlue) {
                        showPauseMenu = false
                        showControlsGuide = true
                    }
                    menuButton(title: L10n.t("Restart Mission", "重新开始本局"), icon: "arrow.clockwise", accent: SFTheme.supplyGold) {
                        onRestart()
                    }
                    menuButton(title: L10n.t("Surrender & Main Menu", "退出至主界面"), icon: "flag.slash.fill", accent: SFTheme.dangerRed) {
                        onExitToMenu()
                    }
                }
                .frame(width: 280)
            }
            .padding(24)
            .scifiPanel(border: SFTheme.crystalBlue.opacity(0.7), radius: 14)
        }
    }

    private var controlsOverlay: some View {
        ZStack {
            Color.black.opacity(0.70).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(L10n.t("iPad COMMAND CONTROLS", "iPad 战术操控指南"))
                        .font(.system(size: 18, weight: .black, design: .monospaced))
                        .foregroundColor(SFTheme.crystalBlue)
                    Spacer()
                    Button {
                        showControlsGuide = false
                        engine.isPaused = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundColor(SFTheme.textMuted)
                    }
                }

                Group {
                    controlRow("hand.tap.fill", L10n.t("Single Tap Friendly / Ground / Enemy", "单指点击友军 / 空地 / 敌军"),
                               L10n.t("Select unit or building; with units selected, tap ground to Move, enemy to Focus-Fire, or crystal/gas to Harvest.", "选中单位或建筑；已有选中时，点空地移动、点敌军集火、点矿石/气泉采矿。"))
                    controlRow("rectangle.dashed", L10n.t("1-Finger Drag (BOX Mode) / Double-Tap", "单指拖框（框选模式）/ 双击同兵种"),
                               L10n.t("Drag green marquee box to select squads; double-tap any unit to select all visible units of that type.", "单指拉出绿色选框快速框选部队；双击任意单位选中屏幕内全部同类型兵种。"))
                    controlRow("hand.draw.fill", L10n.t("2-Finger Pan & Pinch Zoom / Minimap", "双指平移缩放 / 点击小地图"),
                               L10n.t("Pinch to zoom between tactical micro & macro overview; drag Minimap to snap camera instantly.", "双指随时平移与缩放视角；点击或拖动左下角小地图瞬间切换战区。"))
                    controlRow("keyboard.fill", L10n.t("External Keyboard Shortcuts (iPad)", "外接键盘快捷键（iPad）"),
                               L10n.t("A (Attack-Move) · S (Stop) · H (Hold) · B/V (Build) · 1-4 (Squads) · ⌘1-4 (Bind) · Space (Last Alert)", "A 攻击移动 · S 停止 · H 原地防守 · B/V 建造 · 1-4 切编队 · ⌘1-4 绑编队 · 空格 跳至警报"))
                }

                Button {
                    showControlsGuide = false
                    engine.isPaused = false
                } label: {
                    Text(L10n.t("Got It — Back to Battle", "明白 — 返回战场"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(SFTheme.crystalBlue))
                }
                .buttonStyle(.plain)
            }
            .padding(22)
            .frame(maxWidth: 560)
            .scifiPanel(border: SFTheme.crystalBlue.opacity(0.75), radius: 14)
        }
    }

    private func controlRow(_ icon: String, _ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(SFTheme.supplyGold)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Text(desc)
                    .font(.system(size: 11.5))
                    .foregroundColor(SFTheme.textMuted)
            }
        }
    }

    private func menuButton(title: String, icon: String, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                Spacer()
            }
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.22)))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(accent.opacity(0.75), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
    }
}
