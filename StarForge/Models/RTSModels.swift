import Foundation
import CoreGraphics
import SwiftUI

// MARK: - Math Vector

struct Vec2: Equatable, Hashable, Codable {
    var x: CGFloat
    var y: CGFloat

    static let zero = Vec2(x: 0, y: 0)

    init(x: CGFloat, y: CGFloat) {
        self.x = x
        self.y = y
    }

    init(_ pt: CGPoint) {
        self.x = pt.x
        self.y = pt.y
    }

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }

    var lengthSquared: CGFloat { x * x + y * y }
    var length: CGFloat { sqrt(lengthSquared) }

    func distance(to other: Vec2) -> CGFloat {
        let dx = other.x - x
        let dy = other.y - y
        return sqrt(dx * dx + dy * dy)
    }

    func distanceSquared(to other: Vec2) -> CGFloat {
        let dx = other.x - x
        let dy = other.y - y
        return dx * dx + dy * dy
    }

    func normalized() -> Vec2 {
        let len = length
        guard len > 0.0001 else { return .zero }
        return Vec2(x: x / len, y: y / len)
    }

    var angle: CGFloat { atan2(y, x) }

    static func + (lhs: Vec2, rhs: Vec2) -> Vec2 { Vec2(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: Vec2, rhs: Vec2) -> Vec2 { Vec2(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static func * (lhs: Vec2, rhs: CGFloat) -> Vec2 { Vec2(x: lhs.x * rhs, y: lhs.y * rhs) }
    static func / (lhs: Vec2, rhs: CGFloat) -> Vec2 { Vec2(x: lhs.x / rhs, y: lhs.y / rhs) }
}

// MARK: - Factions & Core Enums

enum Faction: String, CaseIterable, Codable, Identifiable {
    case vanguard
    case swarm
    case conclave

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vanguard: return L10n.t("Terran Vanguard", "星际先锋")
        case .swarm:    return L10n.t("Chitin Swarm", "异星虫群")
        case .conclave: return L10n.t("Aether Conclave", "以太星灵")
        }
    }

    var shortTag: String {
        switch self {
        case .vanguard: return L10n.t("VANGUARD", "先锋")
        case .swarm:    return L10n.t("SWARM", "虫群")
        case .conclave: return L10n.t("CONCLAVE", "星灵")
        }
    }

    var subtitle: String {
        switch self {
        case .vanguard:
            return L10n.t("Adaptive Armor, Siege Artillery & Orbital Intel", "钢铁防线 · 攻城重炮 · 轨道扫描")
        case .swarm:
            return L10n.t("Rapid Bio-Swarm, Creep Acceleration & Regeneration", "极速虫海 · 菌毯增速 · 生物自愈")
        case .conclave:
            return L10n.t("Regenerating Shields, Pylon Power & Warp Tech", "能量护盾 · 水晶力场 · 时空加速")
        }
    }

    var signatureTrait: String {
        switch self {
        case .vanguard:
            return L10n.t("Stim Overdrive, Siege Tank Deployment, Orbital Scan", "兴奋超频 · 坦克攻城架设 · 雷达扫描")
        case .swarm:
            return L10n.t("Dual Skitter Morphs, Bio-Creep Speed +28%, Passive Regen", "双倍迅虫孵化 · 菌毯移速+28% · 全军回血")
        case .conclave:
            return L10n.t("Recharging Plasma Shields, Instant Probe Warp-In, Chrono Surge", "脱战护盾充能 · 探针折跃建造 · 时空加速")
        }
    }

    var iconName: String {
        switch self {
        case .vanguard: return "shield.lefthalf.filled"
        case .swarm:    return "ant.fill"
        case .conclave: return "diamond.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .vanguard: return Color(red: 0.22, green: 0.78, blue: 1.00)
        case .swarm:    return Color(red: 0.85, green: 0.30, blue: 0.92)
        case .conclave: return Color(red: 1.00, green: 0.78, blue: 0.24)
        }
    }

    var baseKind: UnitKind {
        switch self {
        case .vanguard: return .vCommandNexus
        case .swarm:    return .sHatchery
        case .conclave: return .cAetherCore
        }
    }

    var workerKind: UnitKind {
        switch self {
        case .vanguard: return .vWorker
        case .swarm:    return .sHarvester
        case .conclave: return .cProbe
        }
    }

    var supplyKind: UnitKind {
        switch self {
        case .vanguard: return .vSupplyDepot
        case .swarm:    return .sBioNode
        case .conclave: return .cPylon
        }
    }

    var refineryKind: UnitKind {
        switch self {
        case .vanguard: return .vRefinery
        case .swarm:    return .sExtractor
        case .conclave: return .cAssimilator
        }
    }

    var tier1ProdKind: UnitKind {
        switch self {
        case .vanguard: return .vBarracks
        case .swarm:    return .sSpawningDen
        case .conclave: return .cGateway
        }
    }

    var upgradeBuildingKind: UnitKind {
        switch self {
        case .vanguard: return .vEngineeringBay
        case .swarm:    return .sEvolutionPit
        case .conclave: return .cForge
        }
    }

    var turretKind: UnitKind {
        switch self {
        case .vanguard: return .vMissileTurret
        case .swarm:    return .sSpineCrawler
        case .conclave: return .cPhotonSpire
        }
    }

    var tier2ProdKind: UnitKind {
        switch self {
        case .vanguard: return .vFactory
        case .swarm:    return .sSpireRoost
        case .conclave: return .cRoboticsBay
        }
    }

    var tier3ProdKind: UnitKind {
        switch self {
        case .vanguard: return .vStarport
        case .swarm:    return .sSpireRoost
        case .conclave: return .cStargate
        }
    }

    var allUnits: [UnitKind] {
        UnitKind.allCases.filter { $0.spec.faction == self && !$0.spec.isBuilding }
    }

    var allBuildings: [UnitKind] {
        UnitKind.allCases.filter { $0.spec.faction == self && $0.spec.isBuilding }
    }
}

enum PlayerTeam: Int, Codable {
    case player = 0
    case enemy = 1
    case neutral = 2
}

enum AIDifficulty: String, CaseIterable, Codable, Identifiable {
    case recruit
    case veteran
    case commander
    case grandmaster

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .recruit:     return L10n.t("Recruit", "新兵")
        case .veteran:     return L10n.t("Veteran", "老兵")
        case .commander:   return L10n.t("Commander", "指挥官")
        case .grandmaster: return L10n.t("Grandmaster", "宗师")
        }
    }

    var incomeMultiplier: CGFloat {
        switch self {
        case .recruit:     return 0.72
        case .veteran:     return 0.95
        case .commander:   return 1.12
        case .grandmaster: return 1.32
        }
    }

    var thinkInterval: TimeInterval {
        switch self {
        case .recruit:     return 3.4
        case .veteran:     return 2.1
        case .commander:   return 1.3
        case .grandmaster: return 0.75
        }
    }

    var attackThresholdSupply: Int {
        switch self {
        case .recruit:     return 12
        case .veteran:     return 16
        case .commander:   return 20
        case .grandmaster: return 22
        }
    }
}

enum GameSpeed: Double, CaseIterable, Identifiable {
    case normal = 1.0
    case fast = 1.4
    case hyper = 1.85

    var id: Double { rawValue }

    var label: String {
        switch self {
        case .normal: return "1.0×"
        case .fast:   return "1.4×"
        case .hyper:  return "1.8×"
        }
    }
}

enum ArmorClass: String, Codable {
    case light
    case armored
    case massive
    case structure
}

enum UpgradeKind: String, CaseIterable, Codable, Identifiable {
    case weapons
    case armor

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weapons: return L10n.t("Weapons", "武器升级")
        case .armor:   return L10n.t("Plating", "护甲升级")
        }
    }

    var iconName: String {
        switch self {
        case .weapons: return "burst.fill"
        case .armor:   return "shield.fill"
        }
    }

    func costCrystals(nextLevel: Int) -> Int { 100 + (nextLevel - 1) * 75 }
    func costGas(nextLevel: Int) -> Int { 100 + (nextLevel - 1) * 75 }
    func researchTime(nextLevel: Int) -> TimeInterval { 18.0 + Double(nextLevel - 1) * 8.0 }
}

enum AbilityKind: String, Codable, Hashable {
    case stimOverdrive     // Vanguard Bio: -10 HP, +45% speed & attack speed for 10s
    case toggleSiegeMode   // Vanguard Tank: Toggle immobile massive range splash artillery
    case orbitalScan       // Vanguard Nexus: Target anywhere on map, reveal fog for 12s
    case yamatoPlasma      // Vanguard Dreadnought: Target enemy for 180 heavy plasma burst
    case swarmFrenzy       // Swarm Skitter: +40% move & attack speed burst for 8s
    case corrosiveBile     // Swarm Ravager: Target area mortar splash 65 dmg
    case chronoSurge       // Conclave Core: Boosts all friendly production buildings 1.75x for 15s
    case phaseBlink        // Conclave Stalker: Teleport toward target location up to 240pt
    case barrierOverload   // Conclave Immortal: Restores +80 shields immediately

    var title: String {
        switch self {
        case .stimOverdrive:   return L10n.t("Stimpack", "兴奋超频")
        case .toggleSiegeMode: return L10n.t("Siege Mode", "攻城架设")
        case .orbitalScan:     return L10n.t("Orbital Scan", "雷达扫描")
        case .yamatoPlasma:    return L10n.t("Nova Cannon", "星焰主炮")
        case .swarmFrenzy:     return L10n.t("Frenzy", "狂暴突袭")
        case .corrosiveBile:   return L10n.t("Acid Mortar", "酸液轰击")
        case .chronoSurge:     return L10n.t("Chrono Surge", "时空加速")
        case .phaseBlink:      return L10n.t("Phase Blink", "相位闪烁")
        case .barrierOverload: return L10n.t("Barrier", "护盾过载")
        }
    }

    var shortDesc: String {
        switch self {
        case .stimOverdrive:   return L10n.t("-10 HP: +45% speed & fire rate (10s)", "消耗10血量：攻速移速+45%（10秒）")
        case .toggleSiegeMode: return L10n.t("Deploy artillery: huge range & splash", "切换攻城模式：超远射程+溅射")
        case .orbitalScan:     return L10n.t("Reveal any battlefield area (12s)", "侦测任意区域战争迷雾（12秒）")
        case .yamatoPlasma:    return L10n.t("Fire 180-damage orbital beam at target", "对目标发射180伤星焰主炮")
        case .swarmFrenzy:     return L10n.t("+40% attack & move speed (8s)", "攻速与移速+40%（8秒）")
        case .corrosiveBile:   return L10n.t("Launch 65-damage splash acid shell", "定点发射65伤溅射酸液炮")
        case .chronoSurge:     return L10n.t("Speed up all production +75% (15s)", "所有建筑生产速度+75%（15秒）")
        case .phaseBlink:      return L10n.t("Short-range tactical teleport", "短距离战术瞬移")
        case .barrierOverload: return L10n.t("Instantly restore +80 plasma shield", "立即恢复80点等离子护盾")
        }
    }

    var iconName: String {
        switch self {
        case .stimOverdrive:   return "bolt.heart.fill"
        case .toggleSiegeMode: return "scope"
        case .orbitalScan:     return "dot.radiowaves.left.and.right"
        case .yamatoPlasma:    return "sun.max.fill"
        case .swarmFrenzy:     return "flame.fill"
        case .corrosiveBile:   return "drop.triangle.fill"
        case .chronoSurge:     return "clock.arrow.2.circlepath"
        case .phaseBlink:      return "sparkles"
        case .barrierOverload: return "shield.checkered"
        }
    }

    var requiresTarget: Bool {
        switch self {
        case .orbitalScan, .yamatoPlasma, .corrosiveBile, .phaseBlink:
            return true
        case .stimOverdrive, .toggleSiegeMode, .swarmFrenzy, .chronoSurge, .barrierOverload:
            return false
        }
    }

    var cooldown: TimeInterval {
        switch self {
        case .stimOverdrive:   return 14.0
        case .toggleSiegeMode: return 2.0
        case .orbitalScan:     return 28.0
        case .yamatoPlasma:    return 24.0
        case .swarmFrenzy:     return 15.0
        case .corrosiveBile:   return 10.0
        case .chronoSurge:     return 25.0
        case .phaseBlink:      return 9.0
        case .barrierOverload: return 18.0
        }
    }

    var hotkey: String {
        switch self {
        case .stimOverdrive:   return "T"
        case .toggleSiegeMode: return "E"
        case .orbitalScan:     return "C"
        case .yamatoPlasma:    return "Y"
        case .swarmFrenzy:     return "F"
        case .corrosiveBile:   return "C"
        case .chronoSurge:     return "C"
        case .phaseBlink:      return "B"
        case .barrierOverload: return "R"
        }
    }
}

// MARK: - Complete Unit & Building Catalog

struct UnitSpec {
    let kind: UnitKind
    let faction: Faction
    let nameEn: String
    let nameZh: String
    let roleEn: String
    let roleZh: String
    let isBuilding: Bool
    let isWorker: Bool
    let isBase: Bool
    let isRefinery: Bool
    let isAir: Bool
    let isHealer: Bool
    let isDetector: Bool
    let requiresPower: Bool
    let powerRadius: CGFloat
    let creepRadius: CGFloat
    let maxHP: CGFloat
    let maxShield: CGFloat
    let armor: CGFloat
    let armorClass: ArmorClass
    let moveSpeed: CGFloat
    let attackDamage: CGFloat
    let bonusVsArmored: CGFloat
    let bonusVsLight: CGFloat
    let attackRange: CGFloat
    let attackCooldown: TimeInterval
    let splashRadius: CGFloat
    let canHitGround: Bool
    let canHitAir: Bool
    let sightRange: CGFloat
    let costCrystals: Int
    let costGas: Int
    let supplyCost: Int
    let supplyProvided: Int
    let buildTime: TimeInterval
    let trainCount: Int
    let radius: CGFloat
    let prerequisite: UnitKind?
    let trainableUnits: [UnitKind]
    let abilities: [AbilityKind]
    let hotkey: String

    var displayName: String { L10n.t(nameEn, nameZh) }
    var roleText: String { L10n.t(roleEn, roleZh) }
}

enum UnitKind: String, CaseIterable, Codable, Identifiable {
    // Terran Vanguard Buildings
    case vCommandNexus
    case vSupplyDepot
    case vBarracks
    case vRefinery
    case vEngineeringBay
    case vFactory
    case vStarport
    case vMissileTurret
    // Terran Vanguard Units
    case vWorker
    case vTrooper
    case vMarauder
    case vMedic
    case vSiegeTank
    case vValkyrie
    case vDreadnought

    // Chitin Swarm Buildings
    case sHatchery
    case sBioNode
    case sSpawningDen
    case sExtractor
    case sEvolutionPit
    case sSpireRoost
    case sSpineCrawler
    // Chitin Swarm Units
    case sHarvester
    case sSkitter
    case sSpitter
    case sRavager
    case sScreecher
    case sBehemoth

    // Aether Conclave Buildings
    case cAetherCore
    case cPylon
    case cGateway
    case cAssimilator
    case cForge
    case cRoboticsBay
    case cStargate
    case cPhotonSpire
    // Aether Conclave Units
    case cProbe
    case cTemplar
    case cStalker
    case cImmortal
    case cColossus
    case cVoidRay
    case cCarrier

    var id: String { rawValue }

    var spec: UnitSpec {
        UnitCatalog.specs[self]!
    }
}

enum UnitCatalog {
    static let specs: [UnitKind: UnitSpec] = {
        var dict: [UnitKind: UnitSpec] = [:]
        func add(_ s: UnitSpec) { dict[s.kind] = s }

        // ================= TERRAN VANGUARD BUILDINGS =================
        add(UnitSpec(
            kind: .vCommandNexus, faction: .vanguard,
            nameEn: "Command Nexus", nameZh: "指挥枢纽",
            roleEn: "Main HQ · Trains Workers · Orbital Scan", roleZh: "主基地 · 生产工程车 · 雷达扫描",
            isBuilding: true, isWorker: false, isBase: true, isRefinery: false, isAir: false, isHealer: false, isDetector: true,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 1400, maxShield: 0, armor: 2, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 340, costCrystals: 380, costGas: 0, supplyCost: 0, supplyProvided: 12,
            buildTime: 24, trainCount: 1, radius: 44, prerequisite: nil,
            trainableUnits: [.vWorker], abilities: [.orbitalScan], hotkey: "C"
        ))
        add(UnitSpec(
            kind: .vSupplyDepot, faction: .vanguard,
            nameEn: "Supply Depot", nameZh: "补给站",
            roleEn: "Provides +10 Supply Capacity", roleZh: "提供 +10 人口上限",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 420, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 210, costCrystals: 90, costGas: 0, supplyCost: 0, supplyProvided: 10,
            buildTime: 9, trainCount: 1, radius: 26, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "S"
        ))
        add(UnitSpec(
            kind: .vRefinery, faction: .vanguard,
            nameEn: "Gas Refinery", nameZh: "瓦斯提炼厂",
            roleEn: "Built on Gas Geysers to harvest Plasma Gas", roleZh: "建在气泉上，供工程车采集高能瓦斯",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: true, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 520, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 210, costCrystals: 75, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 10, trainCount: 1, radius: 30, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "R"
        ))
        add(UnitSpec(
            kind: .vBarracks, faction: .vanguard,
            nameEn: "Barracks", nameZh: "兵营",
            roleEn: "Trains Infantry & Support Medics", roleZh: "训练先锋步兵与医疗支援机",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 950, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 140, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 13, trainCount: 1, radius: 36, prerequisite: nil,
            trainableUnits: [.vTrooper, .vMarauder, .vMedic], abilities: [], hotkey: "B"
        ))
        add(UnitSpec(
            kind: .vEngineeringBay, faction: .vanguard,
            nameEn: "Engineering Bay", nameZh: "工程湾",
            roleEn: "Researches Weapon & Armor Upgrades", roleZh: "研发全军攻防科技 · 解锁防御炮台",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 760, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 240, costCrystals: 125, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 12, trainCount: 1, radius: 32, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "E"
        ))
        add(UnitSpec(
            kind: .vFactory, faction: .vanguard,
            nameEn: "Heavy Factory", nameZh: "重工厂",
            roleEn: "Builds Siege Cannon Tanks (Requires Barracks)", roleZh: "制造攻城重型坦克（需兵营）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 1150, maxShield: 0, armor: 2, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 150, costGas: 80, supplyCost: 0, supplyProvided: 0,
            buildTime: 15, trainCount: 1, radius: 38, prerequisite: .vBarracks,
            trainableUnits: [.vSiegeTank], abilities: [], hotkey: "F"
        ))
        add(UnitSpec(
            kind: .vStarport, faction: .vanguard,
            nameEn: "Starport", nameZh: "星港",
            roleEn: "Builds Air Fleet & Dreadnoughts (Requires Factory)", roleZh: "建造战机与无畏战列舰（需重工厂）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 1150, maxShield: 0, armor: 2, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 260, costCrystals: 160, costGas: 100, supplyCost: 0, supplyProvided: 0,
            buildTime: 16, trainCount: 1, radius: 38, prerequisite: .vFactory,
            trainableUnits: [.vValkyrie, .vDreadnought], abilities: [], hotkey: "V"
        ))
        add(UnitSpec(
            kind: .vMissileTurret, faction: .vanguard,
            nameEn: "Defense Turret", nameZh: "全向防御炮台",
            roleEn: "Automated Anti-Ground & Anti-Air Bunker", roleZh: "自动防空防地炮塔（需工程湾）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: true,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 360, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 18, bonusVsArmored: 6, bonusVsLight: 0,
            attackRange: 235, attackCooldown: 0.78, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 300, costCrystals: 110, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 10, trainCount: 1, radius: 24, prerequisite: .vEngineeringBay,
            trainableUnits: [], abilities: [], hotkey: "T"
        ))

        // ================= TERRAN VANGUARD UNITS =================
        add(UnitSpec(
            kind: .vWorker, faction: .vanguard,
            nameEn: "Rig Worker", nameZh: "工程车",
            roleEn: "Harvests Crystals & Gas · Constructs Buildings", roleZh: "采集晶体与瓦斯 · 建造基地设施",
            isBuilding: false, isWorker: true, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 50, maxShield: 0, armor: 0, armorClass: .light,
            moveSpeed: 106, attackDamage: 6, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 28, attackCooldown: 1.15, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 210, costCrystals: 50, costGas: 0, supplyCost: 1, supplyProvided: 0,
            buildTime: 6.5, trainCount: 1, radius: 13, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "W"
        ))
        add(UnitSpec(
            kind: .vTrooper, faction: .vanguard,
            nameEn: "Vanguard Trooper", nameZh: "先锋陆战队员",
            roleEn: "Versatile Rifleman · Hits Ground & Air · Stimpack", roleZh: "全能步兵 · 对地对空 · 可用兴奋超频",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 52, maxShield: 0, armor: 0, armorClass: .light,
            moveSpeed: 102, attackDamage: 8, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 155, attackCooldown: 0.65, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 250, costCrystals: 50, costGas: 0, supplyCost: 1, supplyProvided: 0,
            buildTime: 6.0, trainCount: 1, radius: 12, prerequisite: nil,
            trainableUnits: [], abilities: [.stimOverdrive], hotkey: "A"
        ))
        add(UnitSpec(
            kind: .vMarauder, faction: .vanguard,
            nameEn: "Heavy Marauder", nameZh: "重甲突击兵",
            roleEn: "Armored Anti-Mech Infantry · Stimpack", roleZh: "重甲反装甲步兵 · 擅长打击重坦与建筑",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 130, maxShield: 0, armor: 1, armorClass: .armored,
            moveSpeed: 94, attackDamage: 12, bonusVsArmored: 10, bonusVsLight: 0,
            attackRange: 170, attackCooldown: 1.05, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 260, costCrystals: 95, costGas: 25, supplyCost: 2, supplyProvided: 0,
            buildTime: 8.5, trainCount: 1, radius: 15, prerequisite: nil,
            trainableUnits: [], abilities: [.stimOverdrive], hotkey: "D"
        ))
        add(UnitSpec(
            kind: .vMedic, faction: .vanguard,
            nameEn: "Medic Drone", nameZh: "医疗支援机",
            roleEn: "Flying Support Craft · Auto-Heals Nearby Units", roleZh: "空中医疗单位 · 自动治疗周围友军",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: true, isHealer: true, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 120, maxShield: 0, armor: 1, armorClass: .armored,
            moveSpeed: 126, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 145, attackCooldown: 0.45, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 280, costCrystals: 85, costGas: 60, supplyCost: 2, supplyProvided: 0,
            buildTime: 10.0, trainCount: 1, radius: 16, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "M"
        ))
        add(UnitSpec(
            kind: .vSiegeTank, faction: .vanguard,
            nameEn: "Siege Cannon Tank", nameZh: "攻城重型坦克",
            roleEn: "Heavy Armor · Toggle Siege Mode for Massive Splash", roleZh: "重装战车 · 切换攻城模式获得超远溅射火力",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 185, maxShield: 0, armor: 2, armorClass: .armored,
            moveSpeed: 86, attackDamage: 18, bonusVsArmored: 10, bonusVsLight: 0,
            attackRange: 195, attackCooldown: 1.05, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 310, costCrystals: 150, costGas: 110, supplyCost: 3, supplyProvided: 0,
            buildTime: 13.0, trainCount: 1, radius: 19, prerequisite: nil,
            trainableUnits: [], abilities: [.toggleSiegeMode], hotkey: "S"
        ))
        add(UnitSpec(
            kind: .vValkyrie, faction: .vanguard,
            nameEn: "Valkyrie Gunship", nameZh: "女武神战机",
            roleEn: "Fast Strike Aircraft · Ground & Air Lasers", roleZh: "高速空优战机 · 对地对空灵活骚扰",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: true, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 145, maxShield: 0, armor: 1, armorClass: .light,
            moveSpeed: 150, attackDamage: 14, bonusVsArmored: 6, bonusVsLight: 0,
            attackRange: 190, attackCooldown: 0.85, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 320, costCrystals: 135, costGas: 85, supplyCost: 2, supplyProvided: 0,
            buildTime: 11.5, trainCount: 1, radius: 17, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "V"
        ))
        add(UnitSpec(
            kind: .vDreadnought, faction: .vanguard,
            nameEn: "Dreadnought Cruiser", nameZh: "无畏战列舰",
            roleEn: "Capital Airship · Twin Lasers & Nova Cannon", roleZh: "终极空中巨舰 · 极高血甲与星焰主炮",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: true, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 520, maxShield: 0, armor: 3, armorClass: .massive,
            moveSpeed: 84, attackDamage: 16, bonusVsArmored: 4, bonusVsLight: 4,
            attackRange: 215, attackCooldown: 0.42, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 350, costCrystals: 340, costGas: 240, supplyCost: 6, supplyProvided: 0,
            buildTime: 22.0, trainCount: 1, radius: 26, prerequisite: nil,
            trainableUnits: [], abilities: [.yamatoPlasma], hotkey: "B"
        ))

        // ================= CHITIN SWARM BUILDINGS =================
        add(UnitSpec(
            kind: .sHatchery, faction: .swarm,
            nameEn: "Hive Hatchery", nameZh: "虫群主巢",
            roleEn: "Main Bio-Hive · Spreads Creep · Trains Harvesters", roleZh: "虫群主基地 · 蔓延菌毯 · 孵化虫群单位",
            isBuilding: true, isWorker: false, isBase: true, isRefinery: false, isAir: false, isHealer: false, isDetector: true,
            requiresPower: false, powerRadius: 0, creepRadius: 340,
            maxHP: 1450, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 340, costCrystals: 320, costGas: 0, supplyCost: 0, supplyProvided: 12,
            buildTime: 22, trainCount: 1, radius: 44, prerequisite: nil,
            trainableUnits: [.sHarvester], abilities: [], hotkey: "H"
        ))
        add(UnitSpec(
            kind: .sBioNode, faction: .swarm,
            nameEn: "Creep Node", nameZh: "菌毯囊巢",
            roleEn: "Provides +10 Supply & Expands Bio-Creep", roleZh: "提供 +10 人口并扩散加速菌毯",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 270,
            maxHP: 360, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 85, costGas: 0, supplyCost: 0, supplyProvided: 10,
            buildTime: 8, trainCount: 1, radius: 24, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "N"
        ))
        add(UnitSpec(
            kind: .sExtractor, faction: .swarm,
            nameEn: "Bio-Extractor", nameZh: "瓦斯萃取巢",
            roleEn: "Built on Gas Geysers to harvest Plasma Gas", roleZh: "建在气泉上采集高能瓦斯",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: true, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 120,
            maxHP: 500, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 210, costCrystals: 60, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 9, trainCount: 1, radius: 30, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "E"
        ))
        add(UnitSpec(
            kind: .sSpawningDen, faction: .swarm,
            nameEn: "Spawning Den", nameZh: "孵化血池",
            roleEn: "Morphs Skitters (×2), Acid Spitters & Ravagers", roleZh: "孵化双倍迅爪虫、酸液刺蛇与重甲蟑螂",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 210,
            maxHP: 960, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 145, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 12, trainCount: 1, radius: 36, prerequisite: nil,
            trainableUnits: [.sSkitter, .sSpitter, .sRavager], abilities: [], hotkey: "S"
        ))
        add(UnitSpec(
            kind: .sEvolutionPit, faction: .swarm,
            nameEn: "Evolution Pit", nameZh: "进化腔",
            roleEn: "Evolves Claws & Carapace Upgrades", roleZh: "进化利爪攻击与甲壳防御 · 解锁脊刺炮台",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 180,
            maxHP: 760, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 240, costCrystals: 110, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 11, trainCount: 1, radius: 32, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "V"
        ))
        add(UnitSpec(
            kind: .sSpireRoost, faction: .swarm,
            nameEn: "Apex Spire", nameZh: "虫群尖塔",
            roleEn: "Morphs Winged Screechers & Behemoths (Req. Den)", roleZh: "孵化飞螳空军与泰坦巨兽（需血池）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 210,
            maxHP: 1020, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 260, costCrystals: 175, costGas: 130, supplyCost: 0, supplyProvided: 0,
            buildTime: 16, trainCount: 1, radius: 36, prerequisite: .sSpawningDen,
            trainableUnits: [.sScreecher, .sBehemoth], abilities: [], hotkey: "A"
        ))
        add(UnitSpec(
            kind: .sSpineCrawler, faction: .swarm,
            nameEn: "Spine Crawler", nameZh: "脊刺地堡",
            roleEn: "Organic Anti-Ground & Anti-Air Defense", roleZh: "生物对地对空触手防线（需进化腔）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: true,
            requiresPower: false, powerRadius: 0, creepRadius: 190,
            maxHP: 390, maxShield: 0, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 22, bonusVsArmored: 8, bonusVsLight: 0,
            attackRange: 225, attackCooldown: 0.90, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 300, costCrystals: 105, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 10, trainCount: 1, radius: 24, prerequisite: .sEvolutionPit,
            trainableUnits: [], abilities: [], hotkey: "C"
        ))

        // ================= CHITIN SWARM UNITS =================
        add(UnitSpec(
            kind: .sHarvester, faction: .swarm,
            nameEn: "Grub Harvester", nameZh: "工虫",
            roleEn: "Harvests Resources & Grows Hive Structures", roleZh: "采集资源并孵化虫群建筑",
            isBuilding: false, isWorker: true, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 48, maxShield: 0, armor: 0, armorClass: .light,
            moveSpeed: 108, attackDamage: 6, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 28, attackCooldown: 1.10, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 210, costCrystals: 50, costGas: 0, supplyCost: 1, supplyProvided: 0,
            buildTime: 6.0, trainCount: 1, radius: 13, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "W"
        ))
        add(UnitSpec(
            kind: .sSkitter, faction: .swarm,
            nameEn: "Claw Skitter (×2)", nameZh: "迅爪虫 (×2)",
            roleEn: "Spawns in Pairs! Blistering Fast Melee Swarm", roleZh: "一次孵化两只！极速近战虫海突袭",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 40, maxShield: 0, armor: 0, armorClass: .light,
            moveSpeed: 148, attackDamage: 6.5, bonusVsArmored: 0, bonusVsLight: 2,
            attackRange: 26, attackCooldown: 0.52, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 230, costCrystals: 50, costGas: 0, supplyCost: 1, supplyProvided: 0,
            buildTime: 5.5, trainCount: 2, radius: 11, prerequisite: nil,
            trainableUnits: [], abilities: [.swarmFrenzy], hotkey: "Z"
        ))
        add(UnitSpec(
            kind: .sSpitter, faction: .swarm,
            nameEn: "Acid Spitter", nameZh: "酸液刺蛇",
            roleEn: "High-DPS Ranged Spine Volley · Ground & Air", roleZh: "高爆发远程骨干 · 兼顾对地与防空",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 92, maxShield: 0, armor: 0, armorClass: .light,
            moveSpeed: 108, attackDamage: 13, bonusVsArmored: 0, bonusVsLight: 4,
            attackRange: 175, attackCooldown: 0.62, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 270, costCrystals: 95, costGas: 45, supplyCost: 2, supplyProvided: 0,
            buildTime: 8.5, trainCount: 1, radius: 14, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "H"
        ))
        add(UnitSpec(
            kind: .sRavager, faction: .swarm,
            nameEn: "Carapace Ravager", nameZh: "重甲蟑螂",
            roleEn: "Armored Frontline Bruiser · Acid Mortar Splash", roleZh: "高防自愈前排 · 可发射定点酸液迫击炮",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 165, maxShield: 0, armor: 2, armorClass: .armored,
            moveSpeed: 98, attackDamage: 16, bonusVsArmored: 6, bonusVsLight: 0,
            attackRange: 130, attackCooldown: 1.0, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 260, costCrystals: 100, costGas: 45, supplyCost: 2, supplyProvided: 0,
            buildTime: 9.0, trainCount: 1, radius: 16, prerequisite: nil,
            trainableUnits: [], abilities: [.corrosiveBile], hotkey: "R"
        ))
        add(UnitSpec(
            kind: .sScreecher, faction: .swarm,
            nameEn: "Winged Screecher", nameZh: "飞螳翼龙",
            roleEn: "Agile Air Raider · Fast Ground & Air Strike", roleZh: "超高机动飞龙 · 擅长偷袭矿区与制空",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: true, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 130, maxShield: 0, armor: 0, armorClass: .light,
            moveSpeed: 162, attackDamage: 14, bonusVsArmored: 0, bonusVsLight: 5,
            attackRange: 145, attackCooldown: 0.78, splashRadius: 28, canHitGround: true, canHitAir: true,
            sightRange: 310, costCrystals: 110, costGas: 90, supplyCost: 2, supplyProvided: 0,
            buildTime: 10.5, trainCount: 1, radius: 16, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "M"
        ))
        add(UnitSpec(
            kind: .sBehemoth, faction: .swarm,
            nameEn: "Behemoth Titan", nameZh: "泰坦雷兽",
            roleEn: "Colossal Armored Juggernaut · Cleaving Blades", roleZh: "终极近战巨兽 · 极高护甲与范围横扫",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 540, maxShield: 0, armor: 4, armorClass: .massive,
            moveSpeed: 112, attackDamage: 38, bonusVsArmored: 10, bonusVsLight: 0,
            attackRange: 44, attackCooldown: 0.86, splashRadius: 56, canHitGround: true, canHitAir: false,
            sightRange: 290, costCrystals: 280, costGas: 190, supplyCost: 5, supplyProvided: 0,
            buildTime: 18.0, trainCount: 1, radius: 24, prerequisite: nil,
            trainableUnits: [], abilities: [.swarmFrenzy], hotkey: "U"
        ))

        // ================= AETHER CONCLAVE BUILDINGS =================
        add(UnitSpec(
            kind: .cAetherCore, faction: .conclave,
            nameEn: "Aether Core", nameZh: "星灵核心",
            roleEn: "Main Citadel · Trains Probes · Chrono Surge", roleZh: "主基地 · 折跃探针 · 释放时空加速",
            isBuilding: true, isWorker: false, isBase: true, isRefinery: false, isAir: false, isHealer: false, isDetector: true,
            requiresPower: false, powerRadius: 210, creepRadius: 0,
            maxHP: 800, maxShield: 750, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 340, costCrystals: 380, costGas: 0, supplyCost: 0, supplyProvided: 12,
            buildTime: 24, trainCount: 1, radius: 44, prerequisite: nil,
            trainableUnits: [.cProbe], abilities: [.chronoSurge], hotkey: "N"
        ))
        add(UnitSpec(
            kind: .cPylon, faction: .conclave,
            nameEn: "Energy Pylon", nameZh: "能量水晶塔",
            roleEn: "Provides +10 Supply & Powers Nearby Buildings", roleZh: "提供 +10 人口并产生星灵建筑能量场",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 250, creepRadius: 0,
            maxHP: 220, maxShield: 220, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 95, costGas: 0, supplyCost: 0, supplyProvided: 10,
            buildTime: 8.5, trainCount: 1, radius: 22, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "E"
        ))
        add(UnitSpec(
            kind: .cAssimilator, faction: .conclave,
            nameEn: "Gas Assimilator", nameZh: "瓦斯同化场",
            roleEn: "Warped over Gas Geysers to harvest Plasma Gas", roleZh: "建在气泉上，供相位探针采集瓦斯",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: true, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 300, maxShield: 300, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 210, costCrystals: 75, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 9.5, trainCount: 1, radius: 30, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "A"
        ))
        add(UnitSpec(
            kind: .cGateway, faction: .conclave,
            nameEn: "Warp Gateway", nameZh: "折跃门",
            roleEn: "Warps Blade Templars & Prism Stalkers (Needs Power)", roleZh: "折跃光刃武士与棱镜追猎者（需水晶能量场）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: true, powerRadius: 0, creepRadius: 0,
            maxHP: 520, maxShield: 520, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 145, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 13, trainCount: 1, radius: 36, prerequisite: nil,
            trainableUnits: [.cTemplar, .cStalker], abilities: [], hotkey: "G"
        ))
        add(UnitSpec(
            kind: .cForge, faction: .conclave,
            nameEn: "Forge Sanctum", nameZh: "锻造圣殿",
            roleEn: "Researches Weapons & Shields · Unlocks Photon Spire", roleZh: "升级武器与护盾 · 解锁光子炮台",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: true, powerRadius: 0, creepRadius: 0,
            maxHP: 420, maxShield: 420, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 240, costCrystals: 130, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 12, trainCount: 1, radius: 32, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "F"
        ))
        add(UnitSpec(
            kind: .cRoboticsBay, faction: .conclave,
            nameEn: "Robotics Bay", nameZh: "机械制造厂",
            roleEn: "Constructs Immortals & Solar Colossi (Req. Gateway)", roleZh: "制造不朽者与烈日巨像（需折跃门）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: true, powerRadius: 0, creepRadius: 0,
            maxHP: 520, maxShield: 520, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 250, costCrystals: 165, costGas: 100, supplyCost: 0, supplyProvided: 0,
            buildTime: 15, trainCount: 1, radius: 38, prerequisite: .cGateway,
            trainableUnits: [.cImmortal, .cColossus], abilities: [], hotkey: "R"
        ))
        add(UnitSpec(
            kind: .cStargate, faction: .conclave,
            nameEn: "Aether Stargate", nameZh: "星际之门",
            roleEn: "Warps Void Rayships & Carriers (Req. Gateway)", roleZh: "折跃虚空光舰与星灵航母（需折跃门）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: true, powerRadius: 0, creepRadius: 0,
            maxHP: 580, maxShield: 580, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 0, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 0, attackCooldown: 1, splashRadius: 0, canHitGround: false, canHitAir: false,
            sightRange: 260, costCrystals: 160, costGas: 120, supplyCost: 0, supplyProvided: 0,
            buildTime: 16, trainCount: 1, radius: 38, prerequisite: .cGateway,
            trainableUnits: [.cVoidRay, .cCarrier], abilities: [], hotkey: "S"
        ))
        add(UnitSpec(
            kind: .cPhotonSpire, faction: .conclave,
            nameEn: "Photon Spire", nameZh: "光子炮台",
            roleEn: "Anti-Ground & Anti-Air Plasma Defense (Needs Power)", roleZh: "对地对空光子防塔（需圣殿与能量场）",
            isBuilding: true, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: true,
            requiresPower: true, powerRadius: 0, creepRadius: 0,
            maxHP: 180, maxShield: 200, armor: 1, armorClass: .structure,
            moveSpeed: 0, attackDamage: 21, bonusVsArmored: 4, bonusVsLight: 4,
            attackRange: 235, attackCooldown: 0.85, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 300, costCrystals: 125, costGas: 0, supplyCost: 0, supplyProvided: 0,
            buildTime: 10, trainCount: 1, radius: 24, prerequisite: .cForge,
            trainableUnits: [], abilities: [], hotkey: "C"
        ))

        // ================= AETHER CONCLAVE UNITS =================
        add(UnitSpec(
            kind: .cProbe, faction: .conclave,
            nameEn: "Phase Probe", nameZh: "相位探针",
            roleEn: "Harvests & Warps Buildings Instantly Without Waiting", roleZh: "采集资源 · 放下折跃信标即可离开继续采矿",
            isBuilding: false, isWorker: true, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 25, maxShield: 25, armor: 0, armorClass: .light,
            moveSpeed: 112, attackDamage: 6, bonusVsArmored: 0, bonusVsLight: 0,
            attackRange: 30, attackCooldown: 1.1, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 215, costCrystals: 50, costGas: 0, supplyCost: 1, supplyProvided: 0,
            buildTime: 6.5, trainCount: 1, radius: 13, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "W"
        ))
        add(UnitSpec(
            kind: .cTemplar, faction: .conclave,
            nameEn: "Blade Templar", nameZh: "光刃武士",
            roleEn: "Elite Twin-Blade Melee Warrior · Heavy Shields", roleZh: "高护盾近战精锐 · 双光刃撕裂前排",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 105, maxShield: 65, armor: 1, armorClass: .light,
            moveSpeed: 124, attackDamage: 18, bonusVsArmored: 0, bonusVsLight: 4,
            attackRange: 30, attackCooldown: 0.85, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 250, costCrystals: 100, costGas: 0, supplyCost: 2, supplyProvided: 0,
            buildTime: 8.5, trainCount: 1, radius: 14, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "Z"
        ))
        add(UnitSpec(
            kind: .cStalker, faction: .conclave,
            nameEn: "Prism Stalker", nameZh: "棱镜追猎者",
            roleEn: "Agile Ground & Air Skirmisher · Phase Blink", roleZh: "灵活对地对空射手 · 可释放相位闪烁瞬移",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 85, maxShield: 85, armor: 1, armorClass: .armored,
            moveSpeed: 120, attackDamage: 14, bonusVsArmored: 6, bonusVsLight: 0,
            attackRange: 175, attackCooldown: 0.95, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 275, costCrystals: 120, costGas: 45, supplyCost: 2, supplyProvided: 0,
            buildTime: 9.5, trainCount: 1, radius: 15, prerequisite: nil,
            trainableUnits: [], abilities: [.phaseBlink], hotkey: "S"
        ))
        add(UnitSpec(
            kind: .cImmortal, faction: .conclave,
            nameEn: "Pulse Immortal", nameZh: "脉冲不朽者",
            roleEn: "Heavy Anti-Armor Walker · Barrier Shield Overload", roleZh: "重装反甲步行机甲 · 护盾过载极难击毁",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 200, maxShield: 120, armor: 2, armorClass: .armored,
            moveSpeed: 94, attackDamage: 24, bonusVsArmored: 26, bonusVsLight: 0,
            attackRange: 185, attackCooldown: 1.15, splashRadius: 0, canHitGround: true, canHitAir: false,
            sightRange: 280, costCrystals: 220, costGas: 95, supplyCost: 4, supplyProvided: 0,
            buildTime: 14.0, trainCount: 1, radius: 18, prerequisite: nil,
            trainableUnits: [], abilities: [.barrierOverload], hotkey: "I"
        ))
        add(UnitSpec(
            kind: .cColossus, faction: .conclave,
            nameEn: "Solar Colossus", nameZh: "烈日巨像",
            roleEn: "Towering Strider · Long-Range Thermal Splash", roleZh: "巨型热能射线步行机 · 毁灭性步兵清扫者",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: false, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 220, maxShield: 170, armor: 1, armorClass: .massive,
            moveSpeed: 92, attackDamage: 26, bonusVsArmored: 0, bonusVsLight: 16,
            attackRange: 255, attackCooldown: 1.25, splashRadius: 58, canHitGround: true, canHitAir: false,
            sightRange: 320, costCrystals: 260, costGas: 175, supplyCost: 5, supplyProvided: 0,
            buildTime: 18.0, trainCount: 1, radius: 22, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "C"
        ))
        add(UnitSpec(
            kind: .cVoidRay, faction: .conclave,
            nameEn: "Void Rayship", nameZh: "虚空光舰",
            roleEn: "Prismatic Beam Cruiser · Melts Armored & Air Targets", roleZh: "棱镜激光战舰 · 融化重甲与空中目标",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: true, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 160, maxShield: 110, armor: 1, armorClass: .armored,
            moveSpeed: 132, attackDamage: 15, bonusVsArmored: 10, bonusVsLight: 0,
            attackRange: 195, attackCooldown: 0.62, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 320, costCrystals: 200, costGas: 130, supplyCost: 4, supplyProvided: 0,
            buildTime: 14.0, trainCount: 1, radius: 19, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "V"
        ))
        add(UnitSpec(
            kind: .cCarrier, faction: .conclave,
            nameEn: "Aether Carrier", nameZh: "星灵航母",
            roleEn: "Supreme Capital Vessel · Rapid Drone Volley", roleZh: "终极星灵母舰 · 高频无人机齐射压制",
            isBuilding: false, isWorker: false, isBase: false, isRefinery: false, isAir: true, isHealer: false, isDetector: false,
            requiresPower: false, powerRadius: 0, creepRadius: 0,
            maxHP: 330, maxShield: 240, armor: 3, armorClass: .massive,
            moveSpeed: 88, attackDamage: 15, bonusVsArmored: 3, bonusVsLight: 3,
            attackRange: 245, attackCooldown: 0.36, splashRadius: 0, canHitGround: true, canHitAir: true,
            sightRange: 350, costCrystals: 340, costGas: 240, supplyCost: 6, supplyProvided: 0,
            buildTime: 22.0, trainCount: 1, radius: 26, prerequisite: nil,
            trainableUnits: [], abilities: [], hotkey: "A"
        ))

        return dict
    }()
}

// MARK: - Map & World Types

enum TileKind: UInt8, Codable {
    case lowGround = 0
    case highGround = 1
    case ramp = 2
    case cliff = 3
    case chasm = 4

    var isWalkable: Bool {
        self == .lowGround || self == .highGround || self == .ramp
    }

    var isBuildable: Bool {
        self == .lowGround || self == .highGround
    }

    var elevation: Int {
        switch self {
        case .highGround: return 2
        case .ramp:       return 1
        default:          return 0
        }
    }
}

enum ResourceType: String, Codable {
    case crystals
    case goldCrystals
    case gasGeyser
}

struct ResourceNode: Identifiable {
    let id: Int
    let type: ResourceType
    let position: Vec2
    var remaining: Int
    let maxAmount: Int
    var refineryEntityId: Int? = nil

    var isDepleted: Bool { remaining <= 0 }
}

struct Watchtower: Identifiable {
    let id: Int
    let position: Vec2
    let visionRadius: CGFloat
    var owner: PlayerTeam = .neutral
}

struct OrbitalScanEffect: Identifiable {
    let id: Int
    let team: PlayerTeam
    let position: Vec2
    let radius: CGFloat
    var remaining: TimeInterval
}

// MARK: - Orders, Entities & Projectiles

enum UnitOrder: Equatable {
    case idle
    case move(Vec2)
    case attackMove(Vec2)
    case patrol(Vec2, Vec2)
    case holdPosition
    case attackTarget(Int)
    case harvest(Int)
    case returnCargo(Int)
    case construct(Int)
    case buildAt(UnitKind, Vec2, Int?) // optional geyserId for refinery
}

enum ProductionPayload: Equatable {
    case unit(UnitKind)
    case upgrade(UpgradeKind)

    var title: String {
        switch self {
        case .unit(let k): return k.spec.displayName
        case .upgrade(let u): return u.title
        }
    }
}

struct ProductionItem: Identifiable, Equatable {
    let id: UUID = UUID()
    let payload: ProductionPayload
    var progress: TimeInterval = 0
    let totalTime: TimeInterval
    let costCrystals: Int
    let costGas: Int
}

struct Entity: Identifiable {
    let id: Int
    let kind: UnitKind
    let team: PlayerTeam
    var position: Vec2
    var facing: CGFloat = 0
    var hp: CGFloat
    var shield: CGFloat
    var order: UnitOrder = .idle
    var pathWaypoints: [Vec2] = []

    // Combat & abilities
    var attackTimer: TimeInterval = 0
    var shieldRegenDelay: TimeInterval = 0
    var hitFlash: TimeInterval = 0
    var isSieged: Bool = false
    var stimRemaining: TimeInterval = 0
    var frenzyRemaining: TimeInterval = 0
    var chronoRemaining: TimeInterval = 0
    var abilityCooldown: TimeInterval = 0

    // Worker cargo
    var cargoType: ResourceType? = nil
    var cargoAmount: Int = 0
    var harvestTimer: TimeInterval = 0
    var lastResourceNodeId: Int? = nil

    // Building construction & production
    var isUnderConstruction: Bool = false
    var buildProgress: CGFloat = 1.0
    var productionQueue: [ProductionItem] = []
    var rallyPoint: Vec2? = nil
    var attachedGeyserId: Int? = nil
    var isPowered: Bool = true
    var onCreep: Bool = false

    var spec: UnitSpec { kind.spec }

    var effectiveRange: CGFloat {
        if kind == .vSiegeTank && isSieged { return 330 }
        return spec.attackRange
    }

    var effectiveDamage: CGFloat {
        if kind == .vSiegeTank && isSieged { return 46 }
        return spec.attackDamage
    }

    var effectiveSplash: CGFloat {
        if kind == .vSiegeTank && isSieged { return 58 }
        return spec.splashRadius
    }

    var effectiveCooldown: TimeInterval {
        var cd = (kind == .vSiegeTank && isSieged) ? 2.15 : spec.attackCooldown
        if stimRemaining > 0 { cd /= 1.45 }
        if frenzyRemaining > 0 { cd /= 1.40 }
        return cd
    }

    var effectiveMoveSpeed: CGFloat {
        if spec.isBuilding || isSieged { return 0 }
        var spd = spec.moveSpeed
        if stimRemaining > 0 { spd *= 1.45 }
        if frenzyRemaining > 0 { spd *= 1.40 }
        if spec.faction == .swarm && onCreep && !spec.isAir { spd *= 1.28 }
        return spd
    }
}

enum ProjectileStyle: String {
    case gaussBullet
    case heavyShell
    case siegeArtillery
    case missile
    case plasmaLaser
    case acidSpit
    case corrosiveMortar
    case psionicBolt
    case thermalLance
    case voidBeam
    case carrierDrone
    case healBeam
    case yamatoBeam
}

struct Projectile: Identifiable {
    let id: Int
    let team: PlayerTeam
    let style: ProjectileStyle
    let start: Vec2
    var position: Vec2
    let targetPos: Vec2
    let targetEntityId: Int?
    let speed: CGFloat
    let damage: CGFloat
    let bonusVsArmored: CGFloat
    let bonusVsLight: CGFloat
    let splashRadius: CGFloat
    var age: TimeInterval = 0
    let maxLifetime: TimeInterval
}

enum EffectKind {
    case explosion(radius: CGFloat, colorHex: UInt32)
    case pingMove(colorHex: UInt32)
    case pingAttack
    case scanRing(radius: CGFloat)
    case blinkFlash
    case shieldBurst
    case floatingText(String, UInt32)
}

struct VisualEffect: Identifiable {
    let id: Int
    let kind: EffectKind
    let position: Vec2
    var age: TimeInterval = 0
    let duration: TimeInterval
}

// MARK: - Player State, Command Mode & Match Stats

struct PlayerEconomy {
    var faction: Faction
    var crystals: Int = 150
    var gas: Int = 0
    var supplyUsed: Int = 0
    var supplyCap: Int = 12
    var weaponLevel: Int = 0
    var armorLevel: Int = 0
    var totalCrystalsMined: Int = 0
    var totalGasMined: Int = 0
    var unitsTrained: Int = 0
    var unitsLost: Int = 0
    var enemiesDestroyed: Int = 0
    var buildingsBuilt: Int = 0
}

enum CommandMode: Equatable {
    case normal
    case attackMove
    case patrol
    case buildPlacement(UnitKind)
    case abilityTarget(AbilityKind)
    case rallyPoint
}

enum CommandCardPage: Equatable {
    case main
    case buildBasic
    case buildAdvanced
}

struct TacticalAlert: Identifiable {
    let id: UUID = UUID()
    let message: String
    let worldPosition: Vec2?
    let isDanger: Bool
    let createdAt: TimeInterval
}

struct TelemetryPoint: Identifiable {
    let id: Int
    let time: TimeInterval
    let playerArmyValue: Int
    let enemyArmyValue: Int
    let playerCrystalsRate: Int
    let playerSupply: Int
    let enemySupply: Int
}

struct MatchSummary {
    let didWin: Bool
    let elapsedTime: TimeInterval
    let playerFaction: Faction
    let enemyFaction: Faction
    let mapName: String
    let campaignMissionId: Int?
    let starsEarned: Int
    let apm: Int
    let playerEconomy: PlayerEconomy
    let enemyEconomy: PlayerEconomy
    let telemetry: [TelemetryPoint]
}

// MARK: - Skirmish & Campaign Definitions

enum MapTheme: String, Codable {
    case crimsonMesa
    case calderaVolcanic
    case aetherIce
    case shatteredSteel
}

struct SkirmishMapConfig: Identifiable {
    let id: String
    let nameEn: String
    let nameZh: String
    let descEn: String
    let descZh: String
    let theme: MapTheme
    let cols: Int
    let rows: Int
    let tileSize: CGFloat

    var displayName: String { L10n.t(nameEn, nameZh) }
    var descriptionText: String { L10n.t(descEn, descZh) }
    var worldWidth: CGFloat { CGFloat(cols) * tileSize }
    var worldHeight: CGFloat { CGFloat(rows) * tileSize }
}

struct SkirmishSetup {
    var mapId: String = "crimson_mesa"
    var playerFaction: Faction = .vanguard
    var enemyFaction: Faction = .swarm
    var difficulty: AIDifficulty = .veteran
}

struct CampaignObjective: Identifiable {
    let id: String
    let titleEn: String
    let titleZh: String
    var completed: Bool = false

    var title: String { L10n.t(titleEn, titleZh) }
}

struct CampaignMission: Identifiable {
    let id: Int
    let mapId: String
    let titleEn: String
    let titleZh: String
    let briefingEn: String
    let briefingZh: String
    let playerFaction: Faction
    let enemyFaction: Faction
    let difficulty: AIDifficulty
    let startingCrystals: Int
    let startingGas: Int
    let surviveSeconds: TimeInterval?
    let requireWatchtower: Bool

    var title: String { L10n.t(titleEn, titleZh) }
    var briefing: String { L10n.t(briefingEn, briefingZh) }
}
