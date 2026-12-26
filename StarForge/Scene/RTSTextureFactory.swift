import UIKit
import SpriteKit

@MainActor
final class RTSTextureFactory {
    static let shared = RTSTextureFactory()

    private var entityCache: [String: SKTexture] = [:]
    private var resourceCache: [ResourceType: SKTexture] = [:]
    private var watchtowerCache: [PlayerTeam: SKTexture] = [:]

    private init() {}

    // MARK: - Team Palettes

    private func teamPrimary(_ team: PlayerTeam, faction: Faction) -> UIColor {
        if team == .enemy {
            switch faction {
            case .vanguard: return UIColor(red: 0.96, green: 0.28, blue: 0.34, alpha: 1)
            case .swarm:    return UIColor(red: 0.92, green: 0.24, blue: 0.68, alpha: 1)
            case .conclave: return UIColor(red: 1.00, green: 0.44, blue: 0.18, alpha: 1)
            }
        }
        switch faction {
        case .vanguard: return UIColor(red: 0.18, green: 0.78, blue: 1.00, alpha: 1)
        case .swarm:    return UIColor(red: 0.76, green: 0.36, blue: 0.98, alpha: 1)
        case .conclave: return UIColor(red: 1.00, green: 0.80, blue: 0.22, alpha: 1)
        }
    }

    private func hullBase(_ faction: Faction) -> UIColor {
        switch faction {
        case .vanguard: return UIColor(red: 0.34, green: 0.40, blue: 0.48, alpha: 1)
        case .swarm:    return UIColor(red: 0.36, green: 0.19, blue: 0.32, alpha: 1)
        case .conclave: return UIColor(red: 0.76, green: 0.63, blue: 0.34, alpha: 1)
        }
    }

    // MARK: - Entity 2.5D Sprite Generator

    func texture(for kind: UnitKind, team: PlayerTeam, sieged: Bool = false) -> SKTexture {
        let key = "\(kind.rawValue)_\(team.rawValue)_\(sieged ? 1 : 0)"
        if let cached = entityCache[key] { return cached }

        let spec = kind.spec
        let size = max(44, spec.radius * 2.65)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            let g = ctx.cgContext
            let cx = size * 0.5
            let cy = size * 0.5
            let r = spec.radius * 0.92
            let accent = teamPrimary(team, faction: spec.faction)
            let hull = hullBase(spec.faction)

            if spec.isBuilding {
                drawBuilding(g: g, kind: kind, cx: cx, cy: cy, r: r, hull: hull, accent: accent)
            } else {
                drawUnit(g: g, kind: kind, sieged: sieged, cx: cx, cy: cy, r: r, hull: hull, accent: accent)
            }
        }

        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        entityCache[key] = tex
        return tex
    }

    private func drawBuilding(g: CGContext, kind: UnitKind, cx: CGFloat, cy: CGFloat, r: CGFloat, hull: UIColor, accent: UIColor) {
        let spec = kind.spec

        // 2.5D dark foundation bevel
        g.setFillColor(UIColor(white: 0.08, alpha: 0.78).cgColor)
        let basePath = polygonPath(cx: cx, cy: cy + 3, r: r * 1.04, sides: spec.faction == .swarm ? 10 : (spec.faction == .conclave ? 6 : 8), rotation: .pi / 8)
        g.addPath(basePath)
        g.fillPath()

        // Main hull
        let mainPath = polygonPath(cx: cx, cy: cy - 1, r: r * 0.95, sides: spec.faction == .swarm ? 9 : (spec.faction == .conclave ? 6 : 8), rotation: .pi / 8)
        g.setFillColor(hull.cgColor)
        g.addPath(mainPath)
        g.fillPath()

        // Metallic/organic highlight rim
        g.setStrokeColor(UIColor(white: 1.0, alpha: 0.35).cgColor)
        g.setLineWidth(1.8)
        g.addPath(mainPath)
        g.strokePath()

        // Inner structure plate
        let innerR = r * 0.68
        let innerPath = polygonPath(cx: cx, cy: cy - 2, r: innerR, sides: spec.faction == .conclave ? 6 : 4, rotation: .pi / 4)
        g.setFillColor(hull.withAlphaComponent(0.75).cgColor)
        g.addPath(innerPath)
        g.fillPath()
        g.setStrokeColor(accent.cgColor)
        g.setLineWidth(2.2)
        g.addPath(innerPath)
        g.strokePath()

        // Archetype-specific visual landmarks
        if spec.isBase {
            // Iconic central reactor core & 4 docking bays
            for k in 0..<4 {
                let ang = CGFloat(k) * (.pi / 2) + .pi / 4
                let bx = cx + cos(ang) * r * 0.62
                let by = cy + sin(ang) * r * 0.62
                g.setFillColor(accent.withAlphaComponent(0.85).cgColor)
                g.fillEllipse(in: CGRect(x: bx - 5, y: by - 5, width: 10, height: 10))
            }
            drawGlowCircle(g: g, cx: cx, cy: cy - 2, radius: r * 0.34, color: accent)
        } else if kind == .cPylon || kind == .sBioNode || kind == .vSupplyDepot {
            // Distinct Supply landmark
            drawGlowCircle(g: g, cx: cx, cy: cy - 2, radius: r * 0.42, color: spec.faction == .conclave ? UIColor(red: 0.25, green: 0.90, blue: 1.0, alpha: 1) : accent)
        } else if spec.isRefinery {
            // Green gas extractor dome + pipes
            drawGlowCircle(g: g, cx: cx, cy: cy - 2, radius: r * 0.44, color: UIColor(red: 0.22, green: 0.95, blue: 0.52, alpha: 1))
        } else if spec.attackDamage > 0 {
            // Turret barrel & radar dish
            g.setFillColor(UIColor(white: 0.16, alpha: 1).cgColor)
            g.fillEllipse(in: CGRect(x: cx - r * 0.45, y: cy - r * 0.45, width: r * 0.9, height: r * 0.9))
            g.setFillColor(accent.cgColor)
            g.fill(CGRect(x: cx, y: cy - 3.5, width: r * 0.85, height: 7))
            drawGlowCircle(g: g, cx: cx, cy: cy, radius: r * 0.24, color: accent)
        } else if !spec.trainableUnits.isEmpty {
            // Production hangar bay glow
            g.setFillColor(UIColor(white: 0.10, alpha: 0.9).cgColor)
            g.fill(CGRect(x: cx - r * 0.42, y: cy - r * 0.22, width: r * 0.84, height: r * 0.44))
            g.setStrokeColor(accent.cgColor)
            g.setLineWidth(2.0)
            g.stroke(CGRect(x: cx - r * 0.42, y: cy - r * 0.22, width: r * 0.84, height: r * 0.44))
            drawGlowCircle(g: g, cx: cx, cy: cy, radius: r * 0.22, color: accent)
        } else {
            // Upgrade forge core
            drawGlowCircle(g: g, cx: cx, cy: cy - 2, radius: r * 0.30, color: UIColor(red: 1.0, green: 0.72, blue: 0.22, alpha: 1))
        }
    }

    private func drawUnit(g: CGContext, kind: UnitKind, sieged: Bool, cx: CGFloat, cy: CGFloat, r: CGFloat, hull: UIColor, accent: UIColor) {
        let spec = kind.spec

        // Unit faces RIGHT (+X) in canonical sprite space so SpriteKit zRotation = entity.facing aligns naturally!
        if kind == .vSiegeTank {
            // Heavy armored tracks + rotating artillery turret
            if sieged {
                // Deployed tripod stabilizer legs!
                g.setStrokeColor(UIColor(white: 0.78, alpha: 1).cgColor)
                g.setLineWidth(3.5)
                for ang in [CGFloat(0.7), 2.4, -0.7, -2.4] {
                    g.move(to: CGPoint(x: cx, y: cy))
                    g.addLine(to: CGPoint(x: cx + cos(ang) * r * 1.18, y: cy + sin(ang) * r * 1.18))
                }
                g.strokePath()
            }
            // Tank chassis
            g.setFillColor(UIColor(white: 0.16, alpha: 1).cgColor)
            g.fill(CGRect(x: cx - r * 0.9, y: cy - r * 0.72, width: r * 1.8, height: r * 1.44))
            g.setFillColor(hull.cgColor)
            g.fill(CGRect(x: cx - r * 0.74, y: cy - r * 0.56, width: r * 1.48, height: r * 1.12))
            g.setStrokeColor(accent.cgColor)
            g.setLineWidth(2.0)
            g.stroke(CGRect(x: cx - r * 0.74, y: cy - r * 0.56, width: r * 1.48, height: r * 1.12))
            // Heavy cannon barrel
            let barrelLen = sieged ? r * 1.32 : r * 0.95
            let barrelW: CGFloat = sieged ? 6.5 : 4.5
            g.setFillColor(UIColor(white: 0.85, alpha: 1).cgColor)
            g.fill(CGRect(x: cx - 2, y: cy - barrelW * 0.5, width: barrelLen, height: barrelW))
            drawGlowCircle(g: g, cx: cx - 2, cy: cy, radius: r * 0.36, color: sieged ? UIColor(red: 1.0, green: 0.62, blue: 0.16, alpha: 1) : accent)
            return
        }

        if spec.isAir {
            // Sleek sci-fi starship / wing silhouette pointing +X
            let wingPath = CGMutablePath()
            wingPath.move(to: CGPoint(x: cx + r * 1.12, y: cy))
            wingPath.addLine(to: CGPoint(x: cx - r * 0.42, y: cy - r * 0.95))
            wingPath.addLine(to: CGPoint(x: cx - r * 0.85, y: cy - r * 0.35))
            wingPath.addLine(to: CGPoint(x: cx - r * 0.55, y: cy))
            wingPath.addLine(to: CGPoint(x: cx - r * 0.85, y: cy + r * 0.35))
            wingPath.addLine(to: CGPoint(x: cx - r * 0.42, y: cy + r * 0.95))
            wingPath.closeSubpath()

            g.setFillColor(hull.cgColor)
            g.addPath(wingPath)
            g.fillPath()
            g.setStrokeColor(accent.cgColor)
            g.setLineWidth(2.0)
            g.addPath(wingPath)
            g.strokePath()

            // Glowing engines & cockpit
            drawGlowCircle(g: g, cx: cx + r * 0.32, cy: cy, radius: r * 0.24, color: spec.isHealer ? UIColor.systemGreen : accent)
            drawGlowCircle(g: g, cx: cx - r * 0.65, cy: cy, radius: r * 0.22, color: UIColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 0.9))
            return
        }

        if spec.faction == .swarm {
            // Bio-organic segmented carapace + forward mandibles pointing +X
            g.setFillColor(hull.cgColor)
            g.fillEllipse(in: CGRect(x: cx - r * 0.95, y: cy - r * 0.68, width: r * 1.75, height: r * 1.36))
            g.setStrokeColor(accent.cgColor)
            g.setLineWidth(2.0)
            g.strokeEllipse(in: CGRect(x: cx - r * 0.95, y: cy - r * 0.68, width: r * 1.75, height: r * 1.36))
            // Mandibles / pincers
            g.setStrokeColor(UIColor(red: 0.96, green: 0.82, blue: 0.62, alpha: 1).cgColor)
            g.setLineWidth(kind == .sBehemoth ? 4.0 : 2.5)
            g.move(to: CGPoint(x: cx + r * 0.45, y: cy - r * 0.45))
            g.addLine(to: CGPoint(x: cx + r * 1.08, y: cy - r * 0.20))
            g.move(to: CGPoint(x: cx + r * 0.45, y: cy + r * 0.45))
            g.addLine(to: CGPoint(x: cx + r * 1.08, y: cy + r * 0.20))
            g.strokePath()
            drawGlowCircle(g: g, cx: cx + r * 0.12, cy: cy, radius: r * 0.28, color: accent)
            return
        }

        if spec.faction == .conclave {
            // Sleek golden angular walker / templar with glowing cyan psionic core
            let body = polygonPath(cx: cx, cy: cy, r: r * 0.96, sides: kind == .cColossus ? 6 : 5, rotation: 0)
            g.setFillColor(hull.cgColor)
            g.addPath(body)
            g.fillPath()
            g.setStrokeColor(accent.cgColor)
            g.setLineWidth(2.2)
            g.addPath(body)
            g.strokePath()
            // Twin energy blades or thermal emitters
            g.setStrokeColor(UIColor(red: 0.28, green: 0.94, blue: 1.0, alpha: 1).cgColor)
            g.setLineWidth(kind == .cColossus ? 3.5 : 2.4)
            g.move(to: CGPoint(x: cx + r * 0.3, y: cy - r * 0.42))
            g.addLine(to: CGPoint(x: cx + r * 1.05, y: cy - r * 0.22))
            g.move(to: CGPoint(x: cx + r * 0.3, y: cy + r * 0.42))
            g.addLine(to: CGPoint(x: cx + r * 1.05, y: cy + r * 0.22))
            g.strokePath()
            drawGlowCircle(g: g, cx: cx + r * 0.1, cy: cy, radius: r * 0.32, color: UIColor(red: 0.32, green: 0.92, blue: 1.0, alpha: 1))
            return
        }

        // Default Vanguard Armored Infantry / Worker
        g.setFillColor(hull.cgColor)
        g.fillEllipse(in: CGRect(x: cx - r * 0.82, y: cy - r * 0.82, width: r * 1.64, height: r * 1.64))
        g.setStrokeColor(accent.cgColor)
        g.setLineWidth(2.2)
        g.strokeEllipse(in: CGRect(x: cx - r * 0.82, y: cy - r * 0.82, width: r * 1.64, height: r * 1.64))
        // Rifle or Mining Claw
        g.setFillColor(UIColor(white: 0.88, alpha: 1).cgColor)
        g.fill(CGRect(x: cx + r * 0.15, y: cy - 2.2, width: r * 0.95, height: 4.4))
        // Glowing visor
        drawGlowCircle(g: g, cx: cx + r * 0.24, cy: cy, radius: r * 0.28, color: accent)
    }

    // MARK: - Resource & Watchtower Textures

    func resourceTexture(_ type: ResourceType) -> SKTexture {
        if let cached = resourceCache[type] { return cached }
        let size: CGFloat = type == .gasGeyser ? 74 : 58
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            let g = ctx.cgContext
            let cx = size * 0.5
            let cy = size * 0.5

            if type == .gasGeyser {
                // Rocky crater + emerald glowing plasma vent
                g.setFillColor(UIColor(red: 0.16, green: 0.20, blue: 0.22, alpha: 1).cgColor)
                g.fillEllipse(in: CGRect(x: 6, y: 8, width: size - 12, height: size - 16))
                g.setStrokeColor(UIColor(red: 0.22, green: 0.88, blue: 0.48, alpha: 0.75).cgColor)
                g.setLineWidth(2.5)
                g.strokeEllipse(in: CGRect(x: 10, y: 12, width: size - 20, height: size - 24))
                drawGlowCircle(g: g, cx: cx, cy: cy, radius: 16, color: UIColor(red: 0.24, green: 0.98, blue: 0.54, alpha: 1))
            } else {
                // Multi-shard glowing crystal cluster!
                let baseCol = type == .goldCrystals
                    ? UIColor(red: 1.00, green: 0.78, blue: 0.18, alpha: 1)
                    : UIColor(red: 0.18, green: 0.80, blue: 1.00, alpha: 1)
                let hiCol = type == .goldCrystals
                    ? UIColor(red: 1.00, green: 0.95, blue: 0.65, alpha: 1)
                    : UIColor(red: 0.72, green: 0.97, blue: 1.00, alpha: 1)

                drawGlowCircle(g: g, cx: cx, cy: cy, radius: 22, color: baseCol.withAlphaComponent(0.45))

                let shards: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (-10, 4, 10, 20), (0, -2, 12, 26), (11, 5, 9, 18), (-5, 8, 8, 14), (6, 9, 8, 14)
                ]
                for (ox, oy, w, h) in shards {
                    let path = CGMutablePath()
                    path.move(to: CGPoint(x: cx + ox, y: cy + oy - h * 0.6))
                    path.addLine(to: CGPoint(x: cx + ox + w * 0.55, y: cy + oy))
                    path.addLine(to: CGPoint(x: cx + ox, y: cy + oy + h * 0.45))
                    path.addLine(to: CGPoint(x: cx + ox - w * 0.55, y: cy + oy))
                    path.closeSubpath()
                    g.setFillColor(baseCol.cgColor)
                    g.addPath(path)
                    g.fillPath()
                    g.setStrokeColor(hiCol.cgColor)
                    g.setLineWidth(1.4)
                    g.addPath(path)
                    g.strokePath()
                }
            }
        }

        let tex = SKTexture(image: img)
        resourceCache[type] = tex
        return tex
    }

    func watchtowerTexture(owner: PlayerTeam) -> SKTexture {
        if let cached = watchtowerCache[owner] { return cached }
        let size: CGFloat = 76
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = false

        let img = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format).image { ctx in
            let g = ctx.cgContext
            let cx = size * 0.5
            let cy = size * 0.5
            let col: UIColor = owner == .player
                ? UIColor(red: 0.20, green: 0.90, blue: 1.00, alpha: 1)
                : (owner == .enemy ? UIColor(red: 1.00, green: 0.32, blue: 0.36, alpha: 1) : UIColor(white: 0.72, alpha: 1))

            let outer = polygonPath(cx: cx, cy: cy, r: 28, sides: 6, rotation: .pi / 6)
            g.setFillColor(UIColor(red: 0.14, green: 0.17, blue: 0.24, alpha: 1).cgColor)
            g.addPath(outer)
            g.fillPath()
            g.setStrokeColor(col.cgColor)
            g.setLineWidth(2.6)
            g.addPath(outer)
            g.strokePath()
            drawGlowCircle(g: g, cx: cx, cy: cy, radius: 13, color: col)
        }
        let tex = SKTexture(image: img)
        watchtowerCache[owner] = tex
        return tex
    }

    // MARK: - Baked High-Detail 2.5D Terrain Map

    func buildTerrainTexture(for map: BuiltMap) -> SKTexture {
        let cols = map.config.cols
        let rows = map.config.rows
        // Render at clean 0.5x world resolution (1320 x 968) for instant load & smooth 120fps memory footprint
        let scale: CGFloat = 0.5
        let w = map.config.worldWidth * scale
        let h = map.config.worldHeight * scale
        let ts = map.config.tileSize * scale

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true

        let palette: (low: UIColor, high: UIColor, ramp: UIColor, cliff: UIColor, chasm: UIColor, grid: UIColor)
        switch map.config.theme {
        case .crimsonMesa:
            palette = (
                UIColor(red: 0.16, green: 0.13, blue: 0.15, alpha: 1),
                UIColor(red: 0.26, green: 0.20, blue: 0.21, alpha: 1),
                UIColor(red: 0.22, green: 0.18, blue: 0.20, alpha: 1),
                UIColor(red: 0.08, green: 0.06, blue: 0.08, alpha: 1),
                UIColor(red: 0.04, green: 0.04, blue: 0.07, alpha: 1),
                UIColor(white: 1.0, alpha: 0.045)
            )
        case .calderaVolcanic:
            palette = (
                UIColor(red: 0.15, green: 0.12, blue: 0.11, alpha: 1),
                UIColor(red: 0.25, green: 0.17, blue: 0.14, alpha: 1),
                UIColor(red: 0.22, green: 0.16, blue: 0.14, alpha: 1),
                UIColor(red: 0.08, green: 0.05, blue: 0.05, alpha: 1),
                UIColor(red: 0.28, green: 0.09, blue: 0.04, alpha: 1),
                UIColor(red: 1.0, green: 0.55, blue: 0.25, alpha: 0.04)
            )
        case .aetherIce:
            palette = (
                UIColor(red: 0.11, green: 0.17, blue: 0.24, alpha: 1),
                UIColor(red: 0.19, green: 0.28, blue: 0.37, alpha: 1),
                UIColor(red: 0.16, green: 0.23, blue: 0.31, alpha: 1),
                UIColor(red: 0.06, green: 0.10, blue: 0.16, alpha: 1),
                UIColor(red: 0.03, green: 0.05, blue: 0.10, alpha: 1),
                UIColor(red: 0.45, green: 0.85, blue: 1.0, alpha: 0.05)
            )
        case .shatteredSteel:
            palette = (
                UIColor(red: 0.12, green: 0.15, blue: 0.19, alpha: 1),
                UIColor(red: 0.20, green: 0.24, blue: 0.30, alpha: 1),
                UIColor(red: 0.17, green: 0.21, blue: 0.26, alpha: 1),
                UIColor(red: 0.06, green: 0.08, blue: 0.11, alpha: 1),
                UIColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 1),
                UIColor(red: 0.35, green: 0.80, blue: 1.0, alpha: 0.05)
            )
        }

        let img = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { ctx in
            let g = ctx.cgContext
            // Flip Y so row 0 is at bottom matching SpriteKit world coordinates!
            g.translateBy(x: 0, y: h)
            g.scaleBy(x: 1, y: -1)

            for r in 0..<rows {
                for c in 0..<cols {
                    let tile = map.tile(col: c, row: r)
                    let rect = CGRect(x: CGFloat(c) * ts, y: CGFloat(r) * ts, width: ts + 0.5, height: ts + 0.5)
                    let noise = CGFloat(((c * 73856093) ^ (r * 19349663)) & 0xF) / 15.0 * 0.03 - 0.015

                    var col: UIColor
                    switch tile {
                    case .lowGround:  col = palette.low
                    case .highGround: col = palette.high
                    case .ramp:       col = palette.ramp
                    case .cliff:      col = palette.cliff
                    case .chasm:      col = palette.chasm
                    }
                    col = adjustBrightness(col, delta: noise)
                    g.setFillColor(col.cgColor)
                    g.fill(rect)

                    // 2.5D cliff ridge highlight & shadow bevel
                    if tile == .cliff {
                        g.setStrokeColor(UIColor(white: 1.0, alpha: 0.10).cgColor)
                        g.setLineWidth(1.0)
                        g.stroke(rect.insetBy(dx: 1, dy: 1))
                    } else if tile == .ramp {
                        // Subtle ramp traction stripes
                        g.setStrokeColor(UIColor(white: 1.0, alpha: 0.16).cgColor)
                        g.setLineWidth(1.2)
                        g.move(to: CGPoint(x: rect.minX + 3, y: rect.midY))
                        g.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.midY))
                        g.strokePath()
                    } else if tile == .highGround {
                        // Crisp high-ground border rim next to lower tiles
                        if map.tile(col: c, row: r - 1) != .highGround {
                            g.setFillColor(UIColor(white: 1.0, alpha: 0.14).cgColor)
                            g.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 2.5))
                        }
                        if map.tile(col: c + 1, row: r) != .highGround {
                            g.setFillColor(UIColor(white: 1.0, alpha: 0.12).cgColor)
                            g.fill(CGRect(x: rect.maxX - 2.5, y: rect.minY, width: 2.5, height: rect.height))
                        }
                    }

                    // Tactical subtle floor grid
                    if tile.isWalkable {
                        g.setStrokeColor(palette.grid.cgColor)
                        g.setLineWidth(0.6)
                        g.stroke(rect)
                    }
                }
            }
        }

        let tex = SKTexture(image: img)
        tex.filteringMode = .linear
        return tex
    }

    // MARK: - Drawing Primitives

    private func polygonPath(cx: CGFloat, cy: CGFloat, r: CGFloat, sides: Int, rotation: CGFloat) -> CGPath {
        let p = CGMutablePath()
        for i in 0..<sides {
            let ang = rotation + CGFloat(i) * (.pi * 2 / CGFloat(sides))
            let pt = CGPoint(x: cx + cos(ang) * r, y: cy + sin(ang) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    private func drawGlowCircle(g: CGContext, cx: CGFloat, cy: CGFloat, radius: CGFloat, color: UIColor) {
        g.setFillColor(color.withAlphaComponent(0.32).cgColor)
        g.fillEllipse(in: CGRect(x: cx - radius * 1.4, y: cy - radius * 1.4, width: radius * 2.8, height: radius * 2.8))
        g.setFillColor(color.cgColor)
        g.fillEllipse(in: CGRect(x: cx - radius * 0.78, y: cy - radius * 0.78, width: radius * 1.56, height: radius * 1.56))
        g.setFillColor(UIColor.white.withAlphaComponent(0.75).cgColor)
        g.fillEllipse(in: CGRect(x: cx - radius * 0.34, y: cy - radius * 0.34, width: radius * 0.68, height: radius * 0.68))
    }

    private func adjustBrightness(_ color: UIColor, delta: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(
            red: max(0, min(1, r + delta)),
            green: max(0, min(1, g + delta)),
            blue: max(0, min(1, b + delta)),
            alpha: a
        )
    }
}
