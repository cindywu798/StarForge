import SwiftUI

struct MinimapView: View {
    @ObservedObject var engine: RTSGameEngine
    let scene: BattlefieldScene
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        // Bind to hudRevision so minimap refreshes smoothly at 10Hz
        let _ = engine.hudRevision

        Canvas { ctx, size in
            let map = engine.map
            let cols = map.config.cols
            let rows = map.config.rows
            let cellW = size.width / CGFloat(cols)
            let cellH = size.height / CGFloat(rows)

            // 1. Terrain & Fog of War
            for r in 0..<rows {
                // Flip Y: world row 0 is at bottom of minimap
                let drawY = size.height - CGFloat(r + 1) * cellH
                for c in 0..<cols {
                    let fog = engine.fogStateAt(col: c, row: r)
                    let rect = CGRect(x: CGFloat(c) * cellW, y: drawY, width: cellW + 0.5, height: cellH + 0.5)
                    if fog == 0 {
                        ctx.fill(Path(rect), with: .color(Color(red: 0.03, green: 0.05, blue: 0.08)))
                        continue
                    }
                    let tile = map.tile(col: c, row: r)
                    let baseColor: Color
                    switch tile {
                    case .lowGround:  baseColor = Color(red: 0.16, green: 0.21, blue: 0.28)
                    case .highGround: baseColor = Color(red: 0.28, green: 0.34, blue: 0.42)
                    case .ramp:       baseColor = Color(red: 0.22, green: 0.28, blue: 0.36)
                    case .cliff:      baseColor = Color(red: 0.08, green: 0.09, blue: 0.12)
                    case .chasm:      baseColor = Color(red: 0.04, green: 0.06, blue: 0.11)
                    }
                    ctx.fill(Path(rect), with: .color(fog == 1 ? baseColor.opacity(0.45) : baseColor))
                }
            }

            func toMini(_ pos: Vec2) -> CGPoint {
                CGPoint(
                    x: (pos.x / map.config.worldWidth) * size.width,
                    y: size.height - (pos.y / map.config.worldHeight) * size.height
                )
            }

            // 2. Resources (show in explored & visible areas)
            for res in engine.resources where !res.isDepleted {
                let p = toMini(res.position)
                let col: Color = res.type == .gasGeyser ? SFTheme.gasGreen : (res.type == .goldCrystals ? SFTheme.supplyGold : SFTheme.crystalBlue)
                ctx.fill(Path(CGRect(x: p.x - 1.4, y: p.y - 1.4, width: 2.8, height: 2.8)), with: .color(col.opacity(0.85)))
            }

            // 3. Watchtowers
            for wt in engine.watchtowers {
                let p = toMini(wt.position)
                let col: Color = wt.owner == .player ? SFTheme.crystalBlue : (wt.owner == .enemy ? SFTheme.dangerRed : .white)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(col))
            }

            // 4. Remembered Enemy Buildings
            for (_, mem) in engine.rememberedEnemyBuildings {
                let p = toMini(mem.position)
                ctx.fill(Path(CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(SFTheme.dangerRed.opacity(0.48)))
            }

            // 5. Live Entities
            for e in engine.entities where e.hp > 0 {
                if e.team == .enemy && !engine.isVisibleToPlayer(worldPos: e.position) { continue }
                let p = toMini(e.position)
                let dot: CGFloat = e.spec.isBuilding ? 4.4 : 2.8
                let col: Color = e.team == .player ? engine.playerFaction.accentColor : SFTheme.dangerRed
                ctx.fill(Path(CGRect(x: p.x - dot * 0.5, y: p.y - dot * 0.5, width: dot, height: dot)), with: .color(col))
            }

            // 6. Active Orbital Scans
            for scan in engine.orbitalScans where scan.team == .player {
                let p = toMini(scan.position)
                let rad = (scan.radius / map.config.worldWidth) * size.width
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - rad, y: p.y - rad, width: rad * 2, height: rad * 2)), with: .color(SFTheme.crystalBlue), lineWidth: 1.3)
            }

            // 7. Alert Ping
            if let alertPos = engine.lastAlertWorldPos,
               let first = engine.activeAlerts.first,
               engine.elapsedTime - first.createdAt < 4.0 {
                let p = toMini(alertPos)
                ctx.stroke(Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)), with: .color(first.isDanger ? SFTheme.dangerRed : SFTheme.supplyGold), lineWidth: 1.8)
            }

            // 8. Camera Viewport Frustum Rectangle
            let cam = scene.currentCameraWorldRect
            if cam.width > 10 && cam.height > 10 {
                let rx = (cam.minX / map.config.worldWidth) * size.width
                let rw = (cam.width / map.config.worldWidth) * size.width
                let rh = (cam.height / map.config.worldHeight) * size.height
                let ry = size.height - ((cam.maxY / map.config.worldHeight) * size.height)
                let camRect = CGRect(x: rx, y: ry, width: rw, height: rh)
                ctx.stroke(Path(camRect), with: .color(.white.opacity(0.90)), lineWidth: 1.4)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(SFTheme.borderCyan.opacity(0.65), lineWidth: 1.5)
        )
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let nx = max(0, min(1, value.location.x / max(1, width)))
                    let ny = max(0, min(1, 1.0 - value.location.y / max(1, height)))
                    let worldTarget = Vec2(
                        x: nx * engine.map.config.worldWidth,
                        y: ny * engine.map.config.worldHeight
                    )
                    if engine.commandMode == .attackMove {
                        // A-Move directly onto minimap!
                        engine.issueAttackMove(to: worldTarget, unitIds: engine.selectedIds)
                        engine.commandMode = .normal
                    } else if case .abilityTarget(.orbitalScan) = engine.commandMode {
                        engine.issueSmartCommand(at: worldTarget, tappedEntityId: nil, tappedResourceId: nil)
                    } else {
                        scene.focusCamera(on: worldTarget)
                    }
                }
        )
    }
}
