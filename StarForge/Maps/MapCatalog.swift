import Foundation
import CoreGraphics

struct BuiltMap {
    let config: SkirmishMapConfig
    let tiles: [TileKind] // rows * cols
    let playerStart: Vec2
    let enemyStart: Vec2
    let playerNatural: Vec2
    let enemyNatural: Vec2
    let resources: [ResourceNode]
    let watchtowers: [Watchtower]

    func tile(col: Int, row: Int) -> TileKind {
        guard col >= 0, col < config.cols, row >= 0, row < config.rows else { return .cliff }
        return tiles[row * config.cols + col]
    }

    func tileAt(worldPos: Vec2) -> TileKind {
        let col = Int(worldPos.x / config.tileSize)
        let row = Int(worldPos.y / config.tileSize)
        return tile(col: col, row: row)
    }

    func tileCenter(col: Int, row: Int) -> Vec2 {
        Vec2(x: (CGFloat(col) + 0.5) * config.tileSize, y: (CGFloat(row) + 0.5) * config.tileSize)
    }
}

enum MapCatalog {
    static let skirmishMaps: [SkirmishMapConfig] = [
        SkirmishMapConfig(
            id: "crimson_mesa",
            nameEn: "Crimson Mesa", nameZh: "绯红高地",
            descEn: "Classic 1v1 competitive macro arena with high-ground ramps, natural expansions & twin watchtowers.",
            descZh: "经典 1v1 竞技宏图：双高地坡道、天然二矿、中心黄金矿与双瞭望塔。",
            theme: .crimsonMesa, cols: 60, rows: 44, tileSize: 44
        ),
        SkirmishMapConfig(
            id: "twin_caldera",
            nameEn: "Twin Caldera", nameZh: "双子火山口",
            descEn: "Volcanic canyon flanking lanes with rich Gold Crystal veins guarding the central ridge.",
            descZh: "火山峡谷三路包抄，中央山脊蕴藏高产黄金晶体矿脉。",
            theme: .calderaVolcanic, cols: 60, rows: 44, tileSize: 44
        ),
        SkirmishMapConfig(
            id: "aether_archipelago",
            nameEn: "Aether Bridges", nameZh: "以太星桥",
            descEn: "Frozen ice chasms linked by tactical chokepoint bridges — ideal for Siege Tanks & Air drops.",
            descZh: "冰原裂谷由三条战术星桥相连，攻城坦克架设与空军偷袭的绝佳舞台。",
            theme: .aetherIce, cols: 60, rows: 44, tileSize: 44
        ),
        SkirmishMapConfig(
            id: "shattered_bastion",
            nameEn: "Shattered Bastion", nameZh: "破碎要塞",
            descEn: "Compact orbital alloy platform built for intense early rushes and sharp micro battles.",
            descZh: "紧凑的轨道合金要塞，短距离快攻与高频微操对抗。",
            theme: .shatteredSteel, cols: 54, rows: 40, tileSize: 44
        )
    ]

    static let campaignMissions: [CampaignMission] = [
        CampaignMission(
            id: 1,
            mapId: "shattered_bastion",
            titleEn: "01 · First Drop",
            titleZh: "01 · 星尘降临",
            briefingEn: "Establish your Vanguard outpost on Sector 7. Harvest Crystals & Gas, construct a Barracks, train a strike squad, and eradicate the forward Chitin Hive.",
            briefingZh: "在第七星区建立先锋前哨！采集晶体与高能瓦斯，建造补给站与兵营，训练陆战队员并摧毁前方虫群巢穴。",
            playerFaction: .vanguard, enemyFaction: .swarm, difficulty: .recruit,
            startingCrystals: 260, startingGas: 60, surviveSeconds: nil, requireWatchtower: false
        ),
        CampaignMission(
            id: 2,
            mapId: "crimson_mesa",
            titleEn: "02 · Steel Line",
            titleZh: "02 · 钢铁防线",
            briefingEn: "Deploy Siege Cannon Tanks on the high-ground ramp! Hold off relentless Swarm assaults for 150 seconds, then crush the opposing Hive.",
            briefingZh: "在高地坡道部署攻城重型坦克与防御炮台！顶住虫群 150 秒的猛攻，随后全线反推摧毁敌方主巢。",
            playerFaction: .vanguard, enemyFaction: .swarm, difficulty: .veteran,
            startingCrystals: 360, startingGas: 180, surviveSeconds: 150, requireWatchtower: false
        ),
        CampaignMission(
            id: 3,
            mapId: "twin_caldera",
            titleEn: "03 · Creep Tide",
            titleZh: "03 · 菌毯狂潮",
            briefingEn: "Take command of the Chitin Swarm! Spread Bio-Creep, morph rapid Claw Skitters & Acid Spitters, secure the central Watchtower, and overwhelm the Vanguard garrison.",
            briefingZh: "统帅异星虫群！扩张菌毯加速全军，双倍孵化迅爪虫配合酸液刺蛇，夺取中央瞭望塔并淹没先锋基地。",
            playerFaction: .swarm, enemyFaction: .vanguard, difficulty: .veteran,
            startingCrystals: 320, startingGas: 120, surviveSeconds: nil, requireWatchtower: true
        ),
        CampaignMission(
            id: 4,
            mapId: "aether_archipelago",
            titleEn: "04 · Blades of Aether",
            titleZh: "04 · 以太之刃",
            briefingEn: "Awaken the Aether Conclave across the frozen bridges. Power Warp Gateways with Pylons, use Chrono Surge & Blink Stalkers, and dismantle the mechanized Armada.",
            briefingZh: "在冰原星桥唤醒以太星灵！部署能量水晶塔驱动折跃门，善用时空加速与追猎者相位闪烁击溃钢铁舰队。",
            playerFaction: .conclave, enemyFaction: .vanguard, difficulty: .commander,
            startingCrystals: 380, startingGas: 180, surviveSeconds: nil, requireWatchtower: true
        ),
        CampaignMission(
            id: 5,
            mapId: "crimson_mesa",
            titleEn: "05 · Battle of StarForge",
            titleZh: "05 · 终极星炉之战",
            briefingEn: "Full three-tier orbital war! Expand early, research Weapon & Armor upgrades, field Capital Ships, seize the Watchtowers, and shatter the Grandmaster Conclave Citadel.",
            briefingZh: "全科技终极决战！迅速开二矿、升级三攻三防、建造无畏战列舰夺取制空与制图权，击败宗师级以太星灵！",
            playerFaction: .vanguard, enemyFaction: .conclave, difficulty: .grandmaster,
            startingCrystals: 450, startingGas: 220, surviveSeconds: nil, requireWatchtower: true
        )
    ]

    static func config(for id: String) -> SkirmishMapConfig {
        skirmishMaps.first(where: { $0.id == id }) ?? skirmishMaps[0]
    }

    static func buildMap(id: String) -> BuiltMap {
        let cfg = config(for: id)
        let cols = cfg.cols
        let rows = cfg.rows
        var tiles = Array(repeating: TileKind.lowGround, count: cols * rows)

        func setTile(_ c: Int, _ r: Int, _ kind: TileKind) {
            guard c >= 0, c < cols, r >= 0, r < rows else { return }
            tiles[r * cols + c] = kind
        }

        func fillRect(_ c0: Int, _ r0: Int, _ c1: Int, _ r1: Int, _ kind: TileKind) {
            for r in max(0, r0)...min(rows - 1, r1) {
                for c in max(0, c0)...min(cols - 1, c1) {
                    tiles[r * cols + c] = kind
                }
            }
        }

        // Border cliffs (1 tile thick)
        for c in 0..<cols {
            setTile(c, 0, .cliff)
            setTile(c, rows - 1, .cliff)
        }
        for r in 0..<rows {
            setTile(0, r, .cliff)
            setTile(cols - 1, r, .cliff)
        }

        // Helper for symmetric plateau + cliff border + wide passable ramp
        func paintBasePlateau(bottomLeft: Bool) {
            let w = 15
            let h = 13
            if bottomLeft {
                fillRect(1, 1, w, h, .highGround)
                // Cliff rim on top and right edges of plateau
                for c in 1...(w + 1) { setTile(c, h + 1, .cliff) }
                for r in 1...(h + 1) { setTile(w + 1, r, .cliff) }
                // Wide ramp on upper-right edge so armies never jam
                fillRect(w - 1, h, w + 2, h + 1, .ramp)
                fillRect(w, h - 2, w + 1, h + 1, .ramp)
            } else {
                let cStart = cols - 1 - w
                let rStart = rows - 1 - h
                fillRect(cStart, rStart, cols - 2, rows - 2, .highGround)
                for c in (cStart - 1)...(cols - 2) { setTile(c, rStart - 1, .cliff) }
                for r in (rStart - 1)...(rows - 2) { setTile(cStart - 1, r, .cliff) }
                // Wide symmetric ramp on lower-left edge
                fillRect(cStart - 2, rStart - 1, cStart + 1, rStart, .ramp)
                fillRect(cStart - 1, rStart - 1, cStart, rStart + 2, .ramp)
            }
        }

        paintBasePlateau(bottomLeft: true)
        paintBasePlateau(bottomLeft: false)

        // Map-specific terrain landmarks (guaranteed symmetrical & wide corridors)
        let midC = cols / 2
        let midR = rows / 2

        switch cfg.theme {
        case .crimsonMesa:
            // Two flanking high-ground mesas in mid-map with ramps
            fillRect(midC - 5, midR - 11, midC + 5, midR - 8, .cliff)
            fillRect(midC - 5, midR + 8, midC + 5, midR + 11, .cliff)
            // Center elevated overlook platform with ramps on all sides
            fillRect(midC - 3, midR - 2, midC + 3, midR + 2, .highGround)
            fillRect(midC - 4, midR - 1, midC - 3, midR + 1, .ramp)
            fillRect(midC + 3, midR - 1, midC + 4, midR + 1, .ramp)

        case .calderaVolcanic:
            // Central twin volcanic craters creating 3 lanes (top, mid, bottom)
            fillRect(midC - 8, midR - 4, midC - 4, midR + 4, .cliff)
            fillRect(midC + 4, midR - 4, midC + 8, midR + 4, .cliff)
            // Corner ridges
            fillRect(midC - 2, 3, midC + 2, 7, .cliff)
            fillRect(midC - 2, rows - 8, midC + 2, rows - 4, .cliff)

        case .aetherIce:
            // Ice chasm bisecting the map vertically with 3 wide tactical bridges!
            fillRect(midC - 2, 1, midC + 2, rows - 2, .chasm)
            // Top bridge
            fillRect(midC - 3, rows - 10, midC + 3, rows - 6, .lowGround)
            // Center grand bridge
            fillRect(midC - 3, midR - 3, midC + 3, midR + 3, .lowGround)
            // Bottom bridge
            fillRect(midC - 3, 6, midC + 3, 10, .lowGround)

        case .shatteredSteel:
            // Compact steel pillars creating tactical cover near middle
            fillRect(midC - 6, midR - 2, midC - 4, midR + 2, .cliff)
            fillRect(midC + 4, midR - 2, midC + 6, midR + 2, .cliff)
        }

        let ts = cfg.tileSize
        func world(_ c: CGFloat, _ r: CGFloat) -> Vec2 {
            Vec2(x: c * ts, y: r * ts)
        }

        let playerStart = world(8.5, 7.5)
        let enemyStart = world(CGFloat(cols) - 8.5, CGFloat(rows) - 7.5)

        // Natural expansions (二矿) tucked cleanly just outside each ramp
        let playerNatural = world(22.5, 8.0)
        let enemyNatural = world(CGFloat(cols) - 22.5, CGFloat(rows) - 8.0)

        // Third expansions (黄金三矿) in opposite corners
        let goldExp1 = world(10.0, CGFloat(rows) - 9.0)
        let goldExp2 = world(CGFloat(cols) - 10.0, 9.0)

        var resources: [ResourceNode] = []
        var nextResId = 1

        func addMineralLine(center: Vec2, offsetAngle: CGFloat, isGold: Bool, count: Int) {
            let dist: CGFloat = 155
            for i in 0..<count {
                let spread = CGFloat(i) - CGFloat(count - 1) * 0.5
                let ang = offsetAngle + spread * 0.24
                let pos = Vec2(
                    x: max(ts * 2, min(cfg.worldWidth - ts * 2, center.x + cos(ang) * dist)),
                    y: max(ts * 2, min(cfg.worldHeight - ts * 2, center.y + sin(ang) * dist))
                )
                let type: ResourceType = isGold ? .goldCrystals : .crystals
                let amount = isGold ? 1800 : 1200
                resources.append(ResourceNode(id: nextResId, type: type, position: pos, remaining: amount, maxAmount: amount))
                nextResId += 1
            }
        }

        func addGeyser(center: Vec2, angle: CGFloat) {
            let dist: CGFloat = 178
            let pos = Vec2(
                x: max(ts * 2.2, min(cfg.worldWidth - ts * 2.2, center.x + cos(angle) * dist)),
                y: max(ts * 2.2, min(cfg.worldHeight - ts * 2.2, center.y + sin(angle) * dist))
            )
            resources.append(ResourceNode(id: nextResId, type: .gasGeyser, position: pos, remaining: 2200, maxAmount: 2200))
            nextResId += 1
        }

        // Player Main Base resources (bottom-left arc)
        addMineralLine(center: playerStart, offsetAngle: .pi * 1.22, isGold: false, count: 6)
        addGeyser(center: playerStart, angle: .pi * 0.68)
        addGeyser(center: playerStart, angle: -.pi * 0.16)

        // Enemy Main Base resources (top-right arc)
        addMineralLine(center: enemyStart, offsetAngle: .pi * 0.22, isGold: false, count: 6)
        addGeyser(center: enemyStart, angle: -.pi * 0.32)
        addGeyser(center: enemyStart, angle: .pi * 0.84)

        // Natural Expansions
        addMineralLine(center: playerNatural, offsetAngle: -.pi * 0.48, isGold: false, count: 5)
        addGeyser(center: playerNatural, angle: -.pi * 0.12)

        addMineralLine(center: enemyNatural, offsetAngle: .pi * 0.52, isGold: false, count: 5)
        addGeyser(center: enemyNatural, angle: .pi * 0.88)

        // Rich Gold Crystal Third Bases!
        addMineralLine(center: goldExp1, offsetAngle: .pi * 0.78, isGold: true, count: 5)
        addGeyser(center: goldExp1, angle: .pi * 0.28)

        addMineralLine(center: goldExp2, offsetAngle: -.pi * 0.22, isGold: true, count: 5)
        addGeyser(center: goldExp2, angle: -.pi * 0.72)

        // Central Watchtowers (Xel'Naga style tactical vision beacons)
        var watchtowers: [Watchtower] = []
        if cfg.theme == .crimsonMesa || cfg.theme == .calderaVolcanic {
            watchtowers.append(Watchtower(id: 1, position: world(CGFloat(midC), CGFloat(midR)), visionRadius: 430))
        } else if cfg.theme == .aetherIce {
            watchtowers.append(Watchtower(id: 1, position: world(CGFloat(midC) - 6.5, CGFloat(midR)), visionRadius: 380))
            watchtowers.append(Watchtower(id: 2, position: world(CGFloat(midC) + 6.5, CGFloat(midR)), visionRadius: 380))
        } else {
            watchtowers.append(Watchtower(id: 1, position: world(CGFloat(midC), CGFloat(midR)), visionRadius: 400))
        }

        return BuiltMap(
            config: cfg,
            tiles: tiles,
            playerStart: playerStart,
            enemyStart: enemyStart,
            playerNatural: playerNatural,
            enemyNatural: enemyNatural,
            resources: resources,
            watchtowers: watchtowers
        )
    }
}
