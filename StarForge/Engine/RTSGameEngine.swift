import Foundation
import CoreGraphics
import SwiftUI

enum RTSSoundEvent {
    case select
    case orderMove
    case orderAttack
    case laserFire
    case heavyCannon
    case plasmaBeam
    case acidSpit
    case explosionSmall
    case explosionLarge
    case buildComplete
    case unitReady
    case abilityTrigger
    case alertWarning
    case victory
    case defeat
}

enum RTSHapticEvent {
    case light
    case medium
    case heavy
    case warning
    case success
}

struct RememberedBuilding: Identifiable {
    let id: Int
    let kind: UnitKind
    let position: Vec2
}

@MainActor
final class RTSGameEngine: ObservableObject {
    // World & Config
    let map: BuiltMap
    let mission: CampaignMission?
    let difficulty: AIDifficulty
    var playerFaction: Faction
    var enemyFaction: Faction

    // Live simulation collections (read directly at 60/120Hz by SpriteKit scene)
    var entities: [Entity] = []
    var entityIndexById: [Int: Int] = [:]
    var resources: [ResourceNode] = []
    var watchtowers: [Watchtower] = []
    var projectiles: [Projectile] = []
    var effects: [VisualEffect] = []
    var orbitalScans: [OrbitalScanEffect] = []
    var fogGrid: [UInt8] = [] // 0 = unexplored, 1 = explored, 2 = visible
    var rememberedEnemyBuildings: [Int: RememberedBuilding] = [:]

    // Economies
    var playerEcon: PlayerEconomy
    var enemyEcon: PlayerEconomy

    // Selection & Control
    @Published var selectedIds: Set<Int> = []
    @Published var controlGroups: [Int: Set<Int>] = [1: [], 2: [], 3: [], 4: []]
    @Published var commandMode: CommandMode = .normal
    @Published var commandPage: CommandCardPage = .main
    @Published var gameSpeed: GameSpeed = .normal
    @Published var isPaused: Bool = false
    @Published var boxSelectToolActive: Bool = true
    @Published var elapsedTime: TimeInterval = 0
    @Published var hudRevision: Int = 0
    @Published var activeAlerts: [TacticalAlert] = []
    @Published var objectives: [CampaignObjective] = []
    @Published var matchSummary: MatchSummary? = nil
    @Published var lastAlertWorldPos: Vec2? = nil

    // Camera bridge callbacks
    var onRequestCameraFocus: ((Vec2) -> Void)?
    var onSoundEvent: ((RTSSoundEvent) -> Void)?
    var onHapticEvent: ((RTSHapticEvent) -> Void)?

    // Internal simulation counters
    private var nextEntityId: Int = 100
    private var nextProjectileId: Int = 1
    private var nextEffectId: Int = 1
    private var nextScanId: Int = 1
    private var fogTimer: TimeInterval = 0
    private var hudTimer: TimeInterval = 0
    private var telemetryTimer: TimeInterval = 0
    private var aiTimer: TimeInterval = 0
    private var waveTimer: TimeInterval = 0
    private var lastBaseUnderAttackAlert: TimeInterval = -20
    private var lastSupplyAlert: TimeInterval = -10
    private var lastSoundFire: TimeInterval = 0
    private var playerActionCount: Int = 0
    private var telemetryPoints: [TelemetryPoint] = []
    private var lastPlayerCrystalsMined: Int = 0
    private let aiCommander = SkirmishAI()

    // MARK: - Init

    init(skirmish: SkirmishSetup) {
        self.mission = nil
        self.map = MapCatalog.buildMap(id: skirmish.mapId)
        self.difficulty = skirmish.difficulty
        self.playerFaction = skirmish.playerFaction
        self.enemyFaction = skirmish.enemyFaction
        self.playerEcon = PlayerEconomy(faction: skirmish.playerFaction, crystals: 180, gas: 0)
        self.enemyEcon = PlayerEconomy(faction: skirmish.enemyFaction, crystals: 180, gas: 0)
        self.resources = map.resources
        self.watchtowers = map.watchtowers
        self.fogGrid = Array(repeating: 0, count: map.config.cols * map.config.rows)
        self.boxSelectToolActive = ProgressStore.shared.defaultBoxSelectMode
        setupInitialForces()
    }

    init(mission: CampaignMission) {
        self.mission = mission
        self.map = MapCatalog.buildMap(id: mission.mapId)
        self.difficulty = mission.difficulty
        self.playerFaction = mission.playerFaction
        self.enemyFaction = mission.enemyFaction
        self.playerEcon = PlayerEconomy(faction: mission.playerFaction, crystals: mission.startingCrystals, gas: mission.startingGas)
        self.enemyEcon = PlayerEconomy(faction: mission.enemyFaction, crystals: 180, gas: 40)
        self.resources = map.resources
        self.watchtowers = map.watchtowers
        self.fogGrid = Array(repeating: 0, count: map.config.cols * map.config.rows)
        self.boxSelectToolActive = ProgressStore.shared.defaultBoxSelectMode
        setupInitialForces()
        setupMissionObjectives()
    }

    // MARK: - Initial Setup

    private func setupInitialForces() {
        // Player Base + 6 Workers
        let pBase = spawnEntity(kind: playerFaction.baseKind, team: .player, at: map.playerStart, underConstruction: false)
        for i in 0..<6 {
            let ang = CGFloat(i) * (.pi * 2 / 6)
            let wPos = map.playerStart + Vec2(x: cos(ang) * 70, y: sin(ang) * 70)
            let w = spawnEntity(kind: playerFaction.workerKind, team: .player, at: wPos, underConstruction: false)
            assignWorkerToNearestMineral(workerId: w.id)
        }

        // Conclave starts with 1 Pylon near base so player can warp immediately
        if playerFaction == .conclave {
            let pylonPos = map.playerStart + Vec2(x: 110, y: 78)
            _ = spawnEntity(kind: .cPylon, team: .player, at: pylonPos, underConstruction: false)
        }

        // Enemy Base + 6 Workers
        _ = spawnEntity(kind: enemyFaction.baseKind, team: .enemy, at: map.enemyStart, underConstruction: false)
        for i in 0..<6 {
            let ang = CGFloat(i) * (.pi * 2 / 6)
            let wPos = map.enemyStart + Vec2(x: cos(ang) * 70, y: sin(ang) * 70)
            let w = spawnEntity(kind: enemyFaction.workerKind, team: .enemy, at: wPos, underConstruction: false)
            assignWorkerToNearestMineral(workerId: w.id)
        }
        if enemyFaction == .conclave {
            let pylonPos = map.enemyStart + Vec2(x: -110, y: -78)
            _ = spawnEntity(kind: .cPylon, team: .enemy, at: pylonPos, underConstruction: false)
        }

        // Campaign mission custom flavor units & fortifications
        if let m = mission {
            switch m.id {
            case 1:
                // Mission 1: Give player 3 Troopers to start exploring right away
                for i in 0..<3 {
                    _ = spawnEntity(kind: .vTrooper, team: .player, at: map.playerStart + Vec2(x: 120 + CGFloat(i) * 26, y: 110), underConstruction: false)
                }
                // Enemy forward Spawning Den & small guard squad
                _ = spawnEntity(kind: .sSpawningDen, team: .enemy, at: map.enemyStart + Vec2(x: -130, y: -100), underConstruction: false)
                for i in 0..<4 {
                    _ = spawnEntity(kind: .sSkitter, team: .enemy, at: map.enemyStart + Vec2(x: -170 - CGFloat(i) * 18, y: -140), underConstruction: false)
                }

            case 2:
                // Mission 2: Steel Line — Barracks, Factory, Engineering Bay, 2 Siege Tanks, 4 Troopers, 1 Turret near ramp!
                _ = spawnEntity(kind: .vSupplyDepot, team: .player, at: map.playerStart + Vec2(x: 110, y: -60), underConstruction: false)
                _ = spawnEntity(kind: .vBarracks, team: .player, at: map.playerStart + Vec2(x: 145, y: 40), underConstruction: false)
                _ = spawnEntity(kind: .vEngineeringBay, team: .player, at: map.playerStart + Vec2(x: 50, y: 135), underConstruction: false)
                _ = spawnEntity(kind: .vFactory, team: .player, at: map.playerStart + Vec2(x: 140, y: 135), underConstruction: false)
                let rampGuard = map.playerStart + Vec2(x: 240, y: 200)
                _ = spawnEntity(kind: .vMissileTurret, team: .player, at: rampGuard + Vec2(x: -36, y: 20), underConstruction: false)
                for i in 0..<2 {
                    _ = spawnEntity(kind: .vSiegeTank, team: .player, at: rampGuard + Vec2(x: CGFloat(i) * 48 - 10, y: -32), underConstruction: false)
                }
                for i in 0..<5 {
                    _ = spawnEntity(kind: .vTrooper, team: .player, at: rampGuard + Vec2(x: CGFloat(i) * 24 - 40, y: 48), underConstruction: false)
                }
                _ = spawnEntity(kind: .sSpawningDen, team: .enemy, at: map.enemyStart + Vec2(x: -130, y: -90), underConstruction: false)

            case 3:
                // Mission 3: Creep Tide — Spawning Den + 6 Skitters + 2 Spitters
                _ = spawnEntity(kind: .sSpawningDen, team: .player, at: map.playerStart + Vec2(x: 120, y: 90), underConstruction: false)
                for i in 0..<6 {
                    _ = spawnEntity(kind: .sSkitter, team: .player, at: map.playerStart + Vec2(x: 185 + CGFloat(i % 3) * 24, y: 110 + CGFloat(i / 3) * 24), underConstruction: false)
                }
                for i in 0..<2 {
                    _ = spawnEntity(kind: .sSpitter, team: .player, at: map.playerStart + Vec2(x: 165 + CGFloat(i) * 30, y: 165), underConstruction: false)
                }
                _ = spawnEntity(kind: .vBarracks, team: .enemy, at: map.enemyStart + Vec2(x: -135, y: -85), underConstruction: false)

            case 4:
                // Mission 4: Blades of Aether — Gateway + 3 Templars + 3 Stalkers
                _ = spawnEntity(kind: .cGateway, team: .player, at: map.playerStart + Vec2(x: 155, y: 15), underConstruction: false)
                for i in 0..<3 {
                    _ = spawnEntity(kind: .cTemplar, team: .player, at: map.playerStart + Vec2(x: 205 + CGFloat(i) * 26, y: 115), underConstruction: false)
                    _ = spawnEntity(kind: .cStalker, team: .player, at: map.playerStart + Vec2(x: 180 + CGFloat(i) * 28, y: 155), underConstruction: false)
                }
                _ = spawnEntity(kind: .vBarracks, team: .enemy, at: map.enemyStart + Vec2(x: -135, y: -85), underConstruction: false)
                _ = spawnEntity(kind: .vFactory, team: .enemy, at: map.enemyStart + Vec2(x: -140, y: 20), underConstruction: false)

            case 5:
                // Mission 5: Battle of StarForge — Full Tier 1-2 launchpad
                _ = spawnEntity(kind: .vSupplyDepot, team: .player, at: map.playerStart + Vec2(x: 105, y: -60), underConstruction: false)
                _ = spawnEntity(kind: .vBarracks, team: .player, at: map.playerStart + Vec2(x: 155, y: 40), underConstruction: false)
                _ = spawnEntity(kind: .vFactory, team: .player, at: map.playerStart + Vec2(x: 155, y: 135), underConstruction: false)
                for i in 0..<4 {
                    _ = spawnEntity(kind: .vTrooper, team: .player, at: map.playerStart + Vec2(x: 215 + CGFloat(i) * 22, y: 110), underConstruction: false)
                }
                _ = spawnEntity(kind: .vSiegeTank, team: .player, at: map.playerStart + Vec2(x: 225, y: 165), underConstruction: false)
                _ = spawnEntity(kind: .cGateway, team: .enemy, at: map.enemyStart + Vec2(x: -140, y: -50), underConstruction: false)
                _ = spawnEntity(kind: .cRoboticsBay, team: .enemy, at: map.enemyStart + Vec2(x: -140, y: -145), underConstruction: false)
            default:
                break
            }
        }

        // Select player main base initially for easy start
        selectedIds = [pBase.id]
        recalculateSuppliesAndAuras()
        updateFogOfWar()
        recordTelemetrySnapshot()
    }

    private func setupMissionObjectives() {
        guard let m = mission else { return }
        var list: [CampaignObjective] = []
        if let survive = m.surviveSeconds {
            list.append(CampaignObjective(
                id: "survive",
                titleEn: "Hold the Line (\(Int(survive))s)",
                titleZh: "坚守高地防线（\(Int(survive))秒）",
                completed: false
            ))
        }
        if m.requireWatchtower {
            list.append(CampaignObjective(
                id: "watchtower",
                titleEn: "Capture a Central Watchtower",
                titleZh: "占领中央瞭望塔",
                completed: false
            ))
        }
        list.append(CampaignObjective(
            id: "destroy_hq",
            titleEn: "Destroy all Enemy Structures",
            titleZh: "摧毁所有敌方建筑",
            completed: false
        ))
        objectives = list
    }

    // MARK: - Main Simulation Tick

    func step(rawDeltaTime: TimeInterval) {
        guard !isPaused, matchSummary == nil else { return }
        let clamped = min(rawDeltaTime, 0.05)
        let dt = clamped * gameSpeed.rawValue
        elapsedTime += dt

        // 1. Update Orbital Scans & Effects
        updateScansAndEffects(dt: dt)

        // 2. Rebuild Entity Index Map
        rebuildEntityIndex()

        // 3. Update Buildings (Construction, Production Queues, Passive Regen, Defense Turrets)
        updateBuildings(dt: dt)

        // 4. Update Units (Movement, Boids Separation, Harvesting, Healing, Combat, Abilities)
        updateUnits(dt: dt)

        // 5. Update Projectiles & Impact Damage
        updateProjectiles(dt: dt)

        // 6. Remove Dead Entities, Update Supply/Power/Creep/Watchtowers
        cleanupDeadEntities()
        recalculateSuppliesAndAuras()
        updateWatchtowers()

        // 7. Periodic Fog of War (every 0.14s)
        fogTimer += dt
        if fogTimer >= 0.14 {
            fogTimer = 0
            updateFogOfWar()
        }

        // 8. AI Commander Tick
        aiTimer += dt
        if aiTimer >= difficulty.thinkInterval {
            aiTimer = 0
            aiCommander.think(engine: self)
        }

        // 9. Mission 2 Scripted Survival Waves
        if let m = mission, m.id == 2, let survive = m.surviveSeconds, elapsedTime < survive {
            waveTimer += dt
            if waveTimer >= 36.0 {
                waveTimer = 0
                spawnMission2Wave()
            }
        }

        // 10. Check Mission Objectives & Victory/Defeat
        evaluateObjectivesAndWinCondition()

        // 11. Telemetry Snapshot every 10s
        telemetryTimer += dt
        if telemetryTimer >= 10.0 {
            telemetryTimer = 0
            recordTelemetrySnapshot()
        }

        // 12. Prune expired alerts & bump HUD revision at ~10Hz
        hudTimer += clamped
        if hudTimer >= 0.10 {
            hudTimer = 0
            activeAlerts.removeAll { elapsedTime - $0.createdAt > 5.5 }
            hudRevision &+= 1
        }
    }

    // MARK: - Spawning & Index Helpers

    @discardableResult
    func spawnEntity(kind: UnitKind, team: PlayerTeam, at pos: Vec2, underConstruction: Bool) -> Entity {
        let spec = kind.spec
        let id = nextEntityId
        nextEntityId += 1
        let safePos = clampToWorld(pos, margin: spec.radius + 8)
        let startHP = underConstruction ? max(20, spec.maxHP * 0.12) : spec.maxHP
        let startShield = underConstruction ? 0 : spec.maxShield
        var e = Entity(
            id: id,
            kind: kind,
            team: team,
            position: safePos,
            facing: team == .player ? 0.6 : -.pi * 0.75,
            hp: startHP,
            shield: startShield,
            isUnderConstruction: underConstruction,
            buildProgress: underConstruction ? 0.05 : 1.0
        )
        if spec.isBuilding && !spec.trainableUnits.isEmpty {
            let offset = team == .player ? Vec2(x: spec.radius + 54, y: spec.radius + 36) : Vec2(x: -(spec.radius + 54), y: -(spec.radius + 36))
            e.rallyPoint = clampToWorld(safePos + offset, margin: 40)
        }
        entities.append(e)
        entityIndexById[id] = entities.count - 1
        return e
    }

    private func rebuildEntityIndex() {
        entityIndexById.removeAll(keepingCapacity: true)
        for i in entities.indices {
            entityIndexById[entities[i].id] = i
        }
    }

    func entity(id: Int) -> Entity? {
        guard let idx = entityIndexById[id], idx < entities.count else { return nil }
        return entities[idx]
    }

    func resourceIndex(id: Int) -> Int? {
        resources.firstIndex(where: { $0.id == id })
    }

    func clampToWorld(_ p: Vec2, margin: CGFloat = 24) -> Vec2 {
        Vec2(
            x: max(margin, min(map.config.worldWidth - margin, p.x)),
            y: max(margin, min(map.config.worldHeight - margin, p.y))
        )
    }

    // MARK: - Economy Helpers

    func economy(for team: PlayerTeam) -> PlayerEconomy {
        team == .player ? playerEcon : enemyEcon
    }

    func hasCompletedBuilding(_ kind: UnitKind, team: PlayerTeam) -> Bool {
        entities.contains { $0.team == team && $0.kind == kind && !$0.isUnderConstruction && $0.hp > 0 }
    }

    func canBuild(_ kind: UnitKind, team: PlayerTeam) -> (ok: Bool, reason: String?) {
        let spec = kind.spec
        let econ = economy(for: team)
        if let prereq = spec.prerequisite, !hasCompletedBuilding(prereq, team: team) {
            return (false, L10n.t("Requires \(prereq.spec.nameEn)", "需要前置建筑：\(prereq.spec.nameZh)"))
        }
        if econ.crystals < spec.costCrystals {
            return (false, L10n.t("Not enough Crystals", "晶体矿不足"))
        }
        if econ.gas < spec.costGas {
            return (false, L10n.t("Not enough Plasma Gas", "高能瓦斯不足"))
        }
        return (true, nil)
    }

    func isValidBuildLocation(_ kind: UnitKind, at worldPos: Vec2, team: PlayerTeam) -> (valid: Bool, snappedPos: Vec2, geyserId: Int?) {
        let spec = kind.spec

        // Refineries MUST snap onto an unoccupied Gas Geyser
        if spec.isRefinery {
            var bestGeyser: ResourceNode?
            var bestDist: CGFloat = 140
            for res in resources where res.type == .gasGeyser && res.refineryEntityId == nil && !res.isDepleted {
                let d = res.position.distance(to: worldPos)
                if d < bestDist {
                    bestDist = d
                    bestGeyser = res
                }
            }
            if let g = bestGeyser {
                return (true, g.position, g.id)
            }
            return (false, worldPos, nil)
        }

        // Check tile buildability across footprint
        let ts = map.config.tileSize
        let col = Int(worldPos.x / ts)
        let row = Int(worldPos.y / ts)
        let span = spec.radius > 34 ? 1 : 0
        for dr in -span...span {
            for dc in -span...span {
                if !map.tile(col: col + dc, row: row + dr).isBuildable {
                    return (false, worldPos, nil)
                }
            }
        }

        // Conclave buildings requiring power must be inside a friendly Pylon / Core power field
        if spec.requiresPower && !isPointPowered(worldPos, team: team) {
            return (false, worldPos, nil)
        }

        // Must not overlap existing buildings or resources
        for e in entities where e.spec.isBuilding && e.hp > 0 {
            if e.position.distance(to: worldPos) < (e.spec.radius + spec.radius + 10) {
                return (false, worldPos, nil)
            }
        }
        for r in resources where !r.isDepleted {
            let minGap: CGFloat = spec.isBase ? 92 : (spec.radius + 26)
            if r.position.distance(to: worldPos) < minGap {
                return (false, worldPos, nil)
            }
        }

        return (true, worldPos, nil)
    }

    func isPointPowered(_ pos: Vec2, team: PlayerTeam) -> Bool {
        for e in entities where e.team == team && e.spec.powerRadius > 0 && !e.isUnderConstruction && e.hp > 0 {
            if e.position.distance(to: pos) <= e.spec.powerRadius {
                return true
            }
        }
        return false
    }

    func isPointOnCreep(_ pos: Vec2, team: PlayerTeam) -> Bool {
        for e in entities where e.team == team && e.spec.creepRadius > 0 && !e.isUnderConstruction && e.hp > 0 {
            if e.position.distance(to: pos) <= e.spec.creepRadius {
                return true
            }
        }
        return false
    }

    // MARK: - Player Commands (from Scene, HUD, or Keyboard)

    func recordPlayerAction() {
        playerActionCount += 1
    }

    func selectEntities(_ ids: Set<Int>) {
        selectedIds = ids
        commandPage = .main
        if !ids.isEmpty {
            onSoundEvent?(.select)
            onHapticEvent?(.light)
        }
        hudRevision &+= 1
    }

    func selectAllArmy() {
        recordPlayerAction()
        let armyIds = Set(entities.filter { $0.team == .player && !$0.spec.isBuilding && !$0.spec.isWorker && $0.hp > 0 }.map(\.id))
        if armyIds.isEmpty {
            pushAlert(L10n.t("No combat units trained yet", "尚未训练作战部队"), at: nil, danger: false)
        } else {
            selectEntities(armyIds)
        }
    }

    func selectIdleWorker() {
        recordPlayerAction()
        let workers = entities.filter { $0.team == .player && $0.spec.isWorker && $0.hp > 0 }
        if let idle = workers.first(where: { $0.order == .idle }) ?? workers.first {
            selectEntities([idle.id])
            onRequestCameraFocus?(idle.position)
        }
    }

    func focusHomeBase() {
        recordPlayerAction()
        if let base = entities.first(where: { $0.team == .player && $0.spec.isBase && $0.hp > 0 }) {
            selectEntities([base.id])
            onRequestCameraFocus?(base.position)
        } else {
            onRequestCameraFocus?(map.playerStart)
        }
    }

    func focusLastAlert() {
        if let pos = lastAlertWorldPos {
            onRequestCameraFocus?(pos)
        }
    }

    func bindControlGroup(_ group: Int) {
        guard !selectedIds.isEmpty else { return }
        recordPlayerAction()
        controlGroups[group] = selectedIds
        onHapticEvent?(.medium)
        pushAlert(L10n.t("Squad \(group) assigned (\(selectedIds.count))", "编队 \(group) 已绑定（\(selectedIds.count) 单位）"), at: nil, danger: false)
        hudRevision &+= 1
    }

    func recallControlGroup(_ group: Int, focusCamera: Bool) {
        let valid = (controlGroups[group] ?? []).filter { id in
            entity(id: id)?.hp ?? 0 > 0
        }
        controlGroups[group] = valid
        guard !valid.isEmpty else { return }
        recordPlayerAction()
        selectEntities(valid)
        if focusCamera, let firstId = valid.first, let ent = entity(id: firstId) {
            onRequestCameraFocus?(ent.position)
        }
    }

    func issueSmartCommand(at worldPos: Vec2, tappedEntityId: Int?, tappedResourceId: Int?) {
        recordPlayerAction()
        let selected = entities.filter { selectedIds.contains($0.id) && $0.team == .player && $0.hp > 0 }
        guard !selected.isEmpty else { return }

        // Handle Build Placement mode
        if case .buildPlacement(let buildingKind) = commandMode {
            tryPlaceBuilding(kind: buildingKind, at: worldPos, team: .player, preferredWorkerId: selected.first(where: { $0.spec.isWorker })?.id)
            commandMode = .normal
            commandPage = .main
            hudRevision &+= 1
            return
        }

        // Handle Ability Target mode
        if case .abilityTarget(let ability) = commandMode {
            executeTargetedAbility(ability, at: worldPos, targetEntityId: tappedEntityId)
            commandMode = .normal
            hudRevision &+= 1
            return
        }

        // Handle Rally Point mode for buildings
        if case .rallyPoint = commandMode {
            for e in selected where e.spec.isBuilding && !e.spec.trainableUnits.isEmpty {
                if let idx = entityIndexById[e.id] {
                    entities[idx].rallyPoint = worldPos
                }
            }
            spawnEffect(.pingMove(colorHex: 0x38D9FF), at: worldPos, duration: 0.65)
            onSoundEvent?(.orderMove)
            commandMode = .normal
            hudRevision &+= 1
            return
        }

        // Handle explicit Attack-Move or Patrol modes
        if commandMode == .attackMove {
            issueAttackMove(to: worldPos, unitIds: selectedIds)
            commandMode = .normal
            hudRevision &+= 1
            return
        }

        if commandMode == .patrol {
            for e in selected where !e.spec.isBuilding {
                if let idx = entityIndexById[e.id] {
                    entities[idx].order = .patrol(e.position, worldPos)
                    entities[idx].pathWaypoints = computePath(from: e.position, to: worldPos, isAir: e.spec.isAir)
                }
            }
            spawnEffect(.pingMove(colorHex: 0x54FF9F), at: worldPos, duration: 0.7)
            onSoundEvent?(.orderMove)
            commandMode = .normal
            hudRevision &+= 1
            return
        }

        // If only buildings are selected, smart-tap sets rally point!
        let hasMobileUnit = selected.contains { !$0.spec.isBuilding }
        if !hasMobileUnit {
            for e in selected where !e.spec.trainableUnits.isEmpty {
                if let idx = entityIndexById[e.id] {
                    entities[idx].rallyPoint = worldPos
                }
            }
            spawnEffect(.pingMove(colorHex: 0x38D9FF), at: worldPos, duration: 0.6)
            onSoundEvent?(.orderMove)
            return
        }

        // Check tapped enemy -> Focus-Fire Attack!
        if let targetId = tappedEntityId, let target = entity(id: targetId), target.team == .enemy {
            for e in selected where !e.spec.isBuilding && !e.spec.isHealer {
                if let idx = entityIndexById[e.id] {
                    entities[idx].order = .attackTarget(targetId)
                    entities[idx].pathWaypoints = computePath(from: e.position, to: target.position, isAir: e.spec.isAir)
                }
            }
            spawnEffect(.pingAttack, at: target.position, duration: 0.7)
            onSoundEvent?(.orderAttack)
            onHapticEvent?(.medium)
            return
        }

        // Check tapped friendly Refinery or Resource Node with workers selected -> Harvest!
        if let targetId = tappedEntityId, let target = entity(id: targetId), target.team == .player, target.spec.isRefinery, let geyserId = target.attachedGeyserId {
            var assignedAny = false
            for e in selected where e.spec.isWorker {
                if let idx = entityIndexById[e.id] {
                    entities[idx].order = .harvest(geyserId)
                    entities[idx].lastResourceNodeId = geyserId
                    entities[idx].pathWaypoints = computePath(from: e.position, to: target.position, isAir: false)
                    assignedAny = true
                }
            }
            if assignedAny {
                spawnEffect(.pingMove(colorHex: 0x45FF8A), at: target.position, duration: 0.65)
                onSoundEvent?(.orderMove)
                return
            }
        }

        if let resId = tappedResourceId, let resIdx = resourceIndex(id: resId) {
            let res = resources[resIdx]
            var assignedAny = false
            for e in selected where e.spec.isWorker {
                if res.type == .gasGeyser && res.refineryEntityId == nil {
                    continue
                }
                if let idx = entityIndexById[e.id] {
                    entities[idx].order = .harvest(res.id)
                    entities[idx].lastResourceNodeId = res.id
                    entities[idx].pathWaypoints = computePath(from: e.position, to: res.position, isAir: false)
                    assignedAny = true
                }
            }
            if assignedAny {
                spawnEffect(.pingMove(colorHex: 0x3CE0FF), at: res.position, duration: 0.65)
                onSoundEvent?(.orderMove)
                return
            }
        }

        // Check tapped friendly unfinished building with worker -> Assist Construct
        if let targetId = tappedEntityId, let target = entity(id: targetId), target.team == .player, target.isUnderConstruction {
            var assigned = false
            for e in selected where e.spec.isWorker {
                if let idx = entityIndexById[e.id] {
                    entities[idx].order = .construct(target.id)
                    entities[idx].pathWaypoints = computePath(from: e.position, to: target.position, isAir: false)
                    assigned = true
                }
            }
            if assigned {
                spawnEffect(.pingMove(colorHex: 0xFFD166), at: target.position, duration: 0.65)
                onSoundEvent?(.orderMove)
                return
            }
        }

        // Default: Move formation to worldPos
        let mobile = selected.filter { !$0.spec.isBuilding }
        let offsets = formationOffsets(count: mobile.count, spacing: 28)
        for (i, u) in mobile.enumerated() {
            if let idx = entityIndexById[u.id] {
                let dest = clampToWorld(worldPos + offsets[i], margin: u.spec.radius + 10)
                entities[idx].order = .move(dest)
                entities[idx].pathWaypoints = computePath(from: u.position, to: dest, isAir: u.spec.isAir)
            }
        }
        spawnEffect(.pingMove(colorHex: 0x4CE89F), at: worldPos, duration: 0.65)
        onSoundEvent?(.orderMove)
        onHapticEvent?(.light)
    }

    func issueAttackMove(to worldPos: Vec2, unitIds: Set<Int>) {
        let mobile = entities.filter { unitIds.contains($0.id) && !$0.spec.isBuilding && $0.hp > 0 }
        let offsets = formationOffsets(count: mobile.count, spacing: 30)
        for (i, u) in mobile.enumerated() {
            if let idx = entityIndexById[u.id] {
                let dest = clampToWorld(worldPos + offsets[i], margin: u.spec.radius + 10)
                entities[idx].order = .attackMove(dest)
                entities[idx].pathWaypoints = computePath(from: u.position, to: dest, isAir: u.spec.isAir)
            }
        }
        if let first = mobile.first, first.team == .player {
            spawnEffect(.pingAttack, at: worldPos, duration: 0.75)
            onSoundEvent?(.orderAttack)
            onHapticEvent?(.medium)
        }
    }

    func issueStopSelected() {
        recordPlayerAction()
        for id in selectedIds {
            if let idx = entityIndexById[id], !entities[idx].spec.isBuilding {
                entities[idx].order = .idle
                entities[idx].pathWaypoints.removeAll()
            }
        }
        onHapticEvent?(.light)
    }

    func issueHoldPositionSelected() {
        recordPlayerAction()
        for id in selectedIds {
            if let idx = entityIndexById[id], !entities[idx].spec.isBuilding {
                entities[idx].order = .holdPosition
                entities[idx].pathWaypoints.removeAll()
            }
        }
        onHapticEvent?(.light)
    }

    // MARK: - Building Placement, Training & Upgrades

    @discardableResult
    func tryPlaceBuilding(kind: UnitKind, at worldPos: Vec2, team: PlayerTeam, preferredWorkerId: Int?) -> Bool {
        let check = canBuild(kind, team: team)
        guard check.ok else {
            if team == .player, let reason = check.reason {
                pushAlert(reason, at: nil, danger: true)
                onSoundEvent?(.alertWarning)
                onHapticEvent?(.warning)
            }
            return false
        }

        let placement = isValidBuildLocation(kind, at: worldPos, team: team)
        guard placement.valid else {
            if team == .player {
                let msg = kind.spec.isRefinery
                    ? L10n.t("Must place on an open Gas Geyser", "必须建造在未占用的高能气泉上")
                    : (kind.spec.requiresPower && !isPointPowered(worldPos, team: team)
                       ? L10n.t("Requires Pylon Power Field", "需要建在能量水晶塔力场范围内")
                       : L10n.t("Cannot build on blocked terrain", "此位置无法建造"))
                pushAlert(msg, at: nil, danger: true)
                onSoundEvent?(.alertWarning)
                onHapticEvent?(.warning)
            }
            return false
        }

        // Find nearest worker to send
        let workers = entities.filter { $0.team == team && $0.spec.isWorker && $0.hp > 0 }
        let chosenWorker: Entity?
        if let pid = preferredWorkerId, let w = workers.first(where: { $0.id == pid }) {
            chosenWorker = w
        } else {
            chosenWorker = workers.min(by: { $0.position.distanceSquared(to: placement.snappedPos) < $1.position.distanceSquared(to: placement.snappedPos) })
        }
        guard let worker = chosenWorker, let wIdx = entityIndexById[worker.id] else { return false }

        // Deduct resources immediately
        if team == .player {
            playerEcon.crystals -= kind.spec.costCrystals
            playerEcon.gas -= kind.spec.costGas
        } else {
            enemyEcon.crystals -= kind.spec.costCrystals
            enemyEcon.gas -= kind.spec.costGas
        }

        entities[wIdx].order = .buildAt(kind, placement.snappedPos, placement.geyserId)
        entities[wIdx].pathWaypoints = computePath(from: worker.position, to: placement.snappedPos, isAir: false)
        if team == .player {
            spawnEffect(.pingMove(colorHex: 0xFFD166), at: placement.snappedPos, duration: 0.7)
            onSoundEvent?(.orderMove)
            onHapticEvent?(.medium)
        }
        return true
    }

    @discardableResult
    func enqueueUnit(_ unitKind: UnitKind, team: PlayerTeam, preferredBuildingId: Int? = nil) -> Bool {
        let spec = unitKind.spec
        let econ = economy(for: team)

        // Find matching powered completed production building with shortest queue
        let candidates = entities.filter { e in
            e.team == team &&
            e.spec.isBuilding &&
            !e.isUnderConstruction &&
            e.isPowered &&
            e.hp > 0 &&
            e.spec.trainableUnits.contains(unitKind) &&
            e.productionQueue.count < 5
        }

        let targetBuilding: Entity?
        if let bid = preferredBuildingId, let b = candidates.first(where: { $0.id == bid }) {
            targetBuilding = b
        } else if team == .player {
            let selectedCandidates = candidates.filter { selectedIds.contains($0.id) }
            targetBuilding = (selectedCandidates.isEmpty ? candidates : selectedCandidates).min(by: { $0.productionQueue.count < $1.productionQueue.count })
        } else {
            targetBuilding = candidates.min(by: { $0.productionQueue.count < $1.productionQueue.count })
        }

        guard let bldg = targetBuilding, let bIdx = entityIndexById[bldg.id] else { return false }

        // Check supply
        let neededSupply = spec.supplyCost * spec.trainCount
        if econ.supplyUsed + neededSupply > econ.supplyCap {
            if team == .player && elapsedTime - lastSupplyAlert > 3.5 {
                lastSupplyAlert = elapsedTime
                let supName = playerFaction.supplyKind.spec.displayName
                pushAlert(L10n.t("Supply Capped! Build more \(supName)", "人口已满！请建造更多\(supName)"), at: nil, danger: true)
                onSoundEvent?(.alertWarning)
                onHapticEvent?(.warning)
            }
            return false
        }

        if econ.crystals < spec.costCrystals || econ.gas < spec.costGas {
            if team == .player {
                let msg = econ.crystals < spec.costCrystals
                    ? L10n.t("Insufficient Crystals (\(spec.costCrystals))", "晶体矿不足（需要 \(spec.costCrystals)）")
                    : L10n.t("Insufficient Plasma Gas (\(spec.costGas))", "高能瓦斯不足（需要 \(spec.costGas)）")
                pushAlert(msg, at: nil, danger: true)
                onSoundEvent?(.alertWarning)
            }
            return false
        }

        if team == .player {
            recordPlayerAction()
            playerEcon.crystals -= spec.costCrystals
            playerEcon.gas -= spec.costGas
            onHapticEvent?(.light)
        } else {
            enemyEcon.crystals -= spec.costCrystals
            enemyEcon.gas -= spec.costGas
        }

        let item = ProductionItem(
            payload: .unit(unitKind),
            progress: 0,
            totalTime: spec.buildTime,
            costCrystals: spec.costCrystals,
            costGas: spec.costGas
        )
        entities[bIdx].productionQueue.append(item)
        recalculateSuppliesAndAuras()
        hudRevision &+= 1
        return true
    }

    @discardableResult
    func enqueueUpgrade(_ upgrade: UpgradeKind, team: PlayerTeam) -> Bool {
        let econ = economy(for: team)
        let currentLevel = upgrade == .weapons ? econ.weaponLevel : econ.armorLevel
        guard currentLevel < 3 else { return false }
        let nextLevel = currentLevel + 1
        let costC = upgrade.costCrystals(nextLevel: nextLevel)
        let costG = upgrade.costGas(nextLevel: nextLevel)

        let upgBuildingKind = econ.faction.upgradeBuildingKind
        guard let bldg = entities.first(where: {
            $0.team == team && $0.kind == upgBuildingKind && !$0.isUnderConstruction && $0.isPowered && $0.hp > 0 && $0.productionQueue.isEmpty
        }), let bIdx = entityIndexById[bldg.id] else { return false }

        if econ.crystals < costC || econ.gas < costG {
            if team == .player {
                pushAlert(L10n.t("Need \(costC) Crystals & \(costG) Gas", "需要 \(costC) 晶体与 \(costG) 瓦斯"), at: nil, danger: true)
                onSoundEvent?(.alertWarning)
            }
            return false
        }

        if team == .player {
            recordPlayerAction()
            playerEcon.crystals -= costC
            playerEcon.gas -= costG
            onHapticEvent?(.medium)
        } else {
            enemyEcon.crystals -= costC
            enemyEcon.gas -= costG
        }

        entities[bIdx].productionQueue.append(ProductionItem(
            payload: .upgrade(upgrade),
            progress: 0,
            totalTime: upgrade.researchTime(nextLevel: nextLevel),
            costCrystals: costC,
            costGas: costG
        ))
        hudRevision &+= 1
        return true
    }

    func cancelProduction(buildingId: Int, itemIndex: Int) {
        guard let bIdx = entityIndexById[buildingId],
              entities[bIdx].team == .player,
              itemIndex >= 0, itemIndex < entities[bIdx].productionQueue.count else { return }
        recordPlayerAction()
        let removed = entities[bIdx].productionQueue.remove(at: itemIndex)
        playerEcon.crystals += removed.costCrystals
        playerEcon.gas += removed.costGas
        recalculateSuppliesAndAuras()
        onHapticEvent?(.light)
        hudRevision &+= 1
    }

    // MARK: - Active Abilities

    func triggerAbility(_ ability: AbilityKind) {
        recordPlayerAction()
        if ability.requiresTarget {
            commandMode = .abilityTarget(ability)
            hudRevision &+= 1
            return
        }

        var triggered = false
        for id in selectedIds {
            guard let idx = entityIndexById[id], entities[idx].team == .player, entities[idx].hp > 0 else { continue }
            guard entities[idx].spec.abilities.contains(ability), entities[idx].abilityCooldown <= 0 else { continue }

            switch ability {
            case .stimOverdrive:
                if entities[idx].hp > 14 {
                    entities[idx].hp -= 10
                    entities[idx].stimRemaining = 10.0
                    entities[idx].abilityCooldown = ability.cooldown
                    spawnEffect(.floatingText("STIM!", 0xFF6B6B), at: entities[idx].position + Vec2(x: 0, y: 18), duration: 0.9)
                    triggered = true
                }
            case .toggleSiegeMode:
                entities[idx].isSieged.toggle()
                entities[idx].abilityCooldown = ability.cooldown
                entities[idx].order = .idle
                entities[idx].pathWaypoints.removeAll()
                let label = entities[idx].isSieged ? L10n.t("SIEGE!", "攻城架设!") : L10n.t("MOBILE", "机动模式")
                spawnEffect(.floatingText(label, 0xFFD166), at: entities[idx].position + Vec2(x: 0, y: 22), duration: 1.0)
                triggered = true
            case .swarmFrenzy:
                entities[idx].frenzyRemaining = 8.0
                entities[idx].abilityCooldown = ability.cooldown
                spawnEffect(.floatingText("FRENZY!", 0xF15BB5), at: entities[idx].position + Vec2(x: 0, y: 18), duration: 0.9)
                triggered = true
            case .chronoSurge:
                entities[idx].abilityCooldown = ability.cooldown
                for j in entities.indices where entities[j].team == .player && entities[j].spec.isBuilding && !entities[j].isUnderConstruction {
                    entities[j].chronoRemaining = 15.0
                }
                spawnEffect(.scanRing(radius: 170), at: entities[idx].position, duration: 1.2)
                spawnEffect(.floatingText(L10n.t("CHRONO +75%!", "时空加速 +75%!"), 0x38D9FF), at: entities[idx].position + Vec2(x: 0, y: 30), duration: 1.3)
                triggered = true
            case .barrierOverload:
                entities[idx].shield = min(entities[idx].spec.maxShield, entities[idx].shield + 80)
                entities[idx].abilityCooldown = ability.cooldown
                spawnEffect(.shieldBurst, at: entities[idx].position, duration: 0.7)
                triggered = true
            default:
                break
            }
        }

        if triggered {
            onSoundEvent?(.abilityTrigger)
            onHapticEvent?(.heavy)
            hudRevision &+= 1
        }
    }

    private func executeTargetedAbility(_ ability: AbilityKind, at worldPos: Vec2, targetEntityId: Int?) {
        var triggered = false
        for id in selectedIds {
            guard let idx = entityIndexById[id], entities[idx].team == .player, entities[idx].hp > 0 else { continue }
            guard entities[idx].spec.abilities.contains(ability), entities[idx].abilityCooldown <= 0 else { continue }

            switch ability {
            case .orbitalScan:
                entities[idx].abilityCooldown = ability.cooldown
                orbitalScans.append(OrbitalScanEffect(id: nextScanId, team: .player, position: worldPos, radius: 340, remaining: 12.0))
                nextScanId += 1
                spawnEffect(.scanRing(radius: 340), at: worldPos, duration: 1.4)
                updateFogOfWar()
                triggered = true
                break // One scan per command

            case .phaseBlink:
                let origin = entities[idx].position
                let delta = worldPos - origin
                let dist = min(delta.length, 240)
                let dest = clampToWorld(origin + delta.normalized() * dist, margin: 24)
                if map.tileAt(worldPos: dest).isWalkable {
                    spawnEffect(.blinkFlash, at: origin, duration: 0.45)
                    entities[idx].position = dest
                    entities[idx].pathWaypoints.removeAll()
                    entities[idx].abilityCooldown = ability.cooldown
                    spawnEffect(.blinkFlash, at: dest, duration: 0.45)
                    triggered = true
                }

            case .corrosiveBile:
                if entities[idx].position.distance(to: worldPos) <= 320 {
                    entities[idx].abilityCooldown = ability.cooldown
                    spawnProjectile(
                        team: .player, style: .corrosiveMortar,
                        start: entities[idx].position, targetPos: worldPos, targetId: nil,
                        speed: 260, damage: 65, bonusArmored: 20, bonusLight: 0, splash: 68
                    )
                    triggered = true
                }

            case .yamatoPlasma:
                let resolvedTargetPos: Vec2
                let resolvedId: Int?
                if let tid = targetEntityId, let t = entity(id: tid), t.team == .enemy {
                    resolvedTargetPos = t.position
                    resolvedId = tid
                } else {
                    resolvedTargetPos = worldPos
                    resolvedId = nil
                }
                if entities[idx].position.distance(to: resolvedTargetPos) <= 360 {
                    entities[idx].abilityCooldown = ability.cooldown
                    spawnProjectile(
                        team: .player, style: .yamatoBeam,
                        start: entities[idx].position, targetPos: resolvedTargetPos, targetId: resolvedId,
                        speed: 560, damage: 185, bonusArmored: 35, bonusLight: 0, splash: 42
                    )
                    triggered = true
                }

            default:
                break
            }
            if ability == .orbitalScan && triggered { break }
        }

        if triggered {
            onSoundEvent?(.abilityTrigger)
            onHapticEvent?(.heavy)
        }
    }

    // MARK: - Simulation Sub-Steps

    private func updateScansAndEffects(dt: TimeInterval) {
        for i in orbitalScans.indices.reversed() {
            orbitalScans[i].remaining -= dt
            if orbitalScans[i].remaining <= 0 {
                orbitalScans.remove(at: i)
            }
        }
        for i in effects.indices.reversed() {
            effects[i].age += dt
            if effects[i].age >= effects[i].duration {
                effects.remove(at: i)
            }
        }
    }

    private func updateBuildings(dt: TimeInterval) {
        var newlySpawned: [(UnitKind, PlayerTeam, Vec2, Vec2?)] = []

        for i in entities.indices {
            guard entities[i].spec.isBuilding, entities[i].hp > 0 else { continue }
            if entities[i].hitFlash > 0 { entities[i].hitFlash = max(0, entities[i].hitFlash - dt) }
            if entities[i].abilityCooldown > 0 { entities[i].abilityCooldown = max(0, entities[i].abilityCooldown - dt) }
            if entities[i].chronoRemaining > 0 { entities[i].chronoRemaining = max(0, entities[i].chronoRemaining - dt) }

            // Shield regen (Conclave)
            if entities[i].spec.maxShield > 0 && !entities[i].isUnderConstruction {
                if entities[i].shieldRegenDelay > 0 {
                    entities[i].shieldRegenDelay = max(0, entities[i].shieldRegenDelay - dt)
                } else if entities[i].shield < entities[i].spec.maxShield {
                    entities[i].shield = min(entities[i].spec.maxShield, entities[i].shield + 12.0 * CGFloat(dt))
                }
            }

            // Conclave buildings self-warp once placed!
            if entities[i].isUnderConstruction && entities[i].spec.faction == .conclave {
                advanceConstruction(index: i, dt: dt)
            }

            guard !entities[i].isUnderConstruction else { continue }

            // Swarm buildings regenerate slowly
            if entities[i].spec.faction == .swarm && entities[i].hp < entities[i].spec.maxHP {
                entities[i].hp = min(entities[i].spec.maxHP, entities[i].hp + 2.2 * CGFloat(dt))
            }

            // Production Queue
            if !entities[i].productionQueue.isEmpty && entities[i].isPowered {
                let speedBoost: TimeInterval = entities[i].chronoRemaining > 0 ? 1.75 : 1.0
                entities[i].productionQueue[0].progress += dt * speedBoost
                if entities[i].productionQueue[0].progress >= entities[i].productionQueue[0].totalTime {
                    let completed = entities[i].productionQueue.removeFirst()
                    switch completed.payload {
                    case .unit(let uKind):
                        let count = uKind.spec.trainCount
                        for n in 0..<count {
                            let angle = CGFloat(n) * 0.8 + 0.5
                            let spawnPos = entities[i].position + Vec2(x: cos(angle) * (entities[i].spec.radius + uKind.spec.radius + 8), y: sin(angle) * (entities[i].spec.radius + uKind.spec.radius + 8))
                            newlySpawned.append((uKind, entities[i].team, spawnPos, entities[i].rallyPoint))
                        }
                        if entities[i].team == .player {
                            playerEcon.unitsTrained += count
                            onSoundEvent?(.unitReady)
                        } else {
                            enemyEcon.unitsTrained += count
                        }
                    case .upgrade(let upg):
                        if entities[i].team == .player {
                            if upg == .weapons { playerEcon.weaponLevel = min(3, playerEcon.weaponLevel + 1) }
                            else { playerEcon.armorLevel = min(3, playerEcon.armorLevel + 1) }
                            let lvl = upg == .weapons ? playerEcon.weaponLevel : playerEcon.armorLevel
                            pushAlert(L10n.t("\(upg.title) Lv.\(lvl) Complete!", "\(upg.title) Lv.\(lvl) 研发完成！"), at: entities[i].position, danger: false)
                            onSoundEvent?(.buildComplete)
                            onHapticEvent?(.success)
                        } else {
                            if upg == .weapons { enemyEcon.weaponLevel = min(3, enemyEcon.weaponLevel + 1) }
                            else { enemyEcon.armorLevel = min(3, enemyEcon.armorLevel + 1) }
                        }
                    }
                }
            }

            // Automated Defense Turrets
            if entities[i].spec.attackDamage > 0 && entities[i].isPowered {
                entities[i].attackTimer = max(0, entities[i].attackTimer - dt)
                if entities[i].attackTimer <= 0 {
                    if let target = findBestEnemyTarget(for: entities[i], searchRadius: entities[i].effectiveRange) {
                        entities[i].facing = (target.position - entities[i].position).angle
                        fireWeapon(attacker: entities[i], target: target)
                        entities[i].attackTimer = entities[i].effectiveCooldown
                    }
                }
            }
        }

        // Materialize newly trained units & auto-dispatch workers or rally combat units
        for (uKind, team, pos, rally) in newlySpawned {
            let u = spawnEntity(kind: uKind, team: team, at: pos, underConstruction: false)
            if uKind.spec.isWorker {
                assignWorkerToNearestMineral(workerId: u.id)
            } else if let rPos = rally, let uIdx = entityIndexById[u.id] {
                entities[uIdx].order = .attackMove(rPos)
                entities[uIdx].pathWaypoints = computePath(from: pos, to: rPos, isAir: uKind.spec.isAir)
            }
        }
    }

    private func advanceConstruction(index: Int, dt: TimeInterval) {
        let total = max(1.0, entities[index].spec.buildTime)
        let deltaProgress = CGFloat(dt / total)
        entities[index].buildProgress = min(1.0, entities[index].buildProgress + deltaProgress)
        entities[index].hp = min(entities[index].spec.maxHP, entities[index].hp + entities[index].spec.maxHP * deltaProgress)
        if entities[index].buildProgress >= 1.0 {
            entities[index].isUnderConstruction = false
            entities[index].shield = entities[index].spec.maxShield
            if entities[index].team == .player {
                playerEcon.buildingsBuilt += 1
                pushAlert(L10n.t("\(entities[index].spec.nameEn) Online", "\(entities[index].spec.nameZh) 建造完成"), at: entities[index].position, danger: false)
                onSoundEvent?(.buildComplete)
            } else {
                enemyEcon.buildingsBuilt += 1
            }
            // If Refinery finished, auto-assign 1 nearby worker to harvest gas!
            if entities[index].spec.isRefinery, let geyserId = entities[index].attachedGeyserId {
                let team = entities[index].team
                let bPos = entities[index].position
                if let workerIdx = entities.indices.first(where: {
                    entities[$0].team == team && entities[$0].spec.isWorker && entities[$0].hp > 0 &&
                    entities[$0].position.distance(to: bPos) < 260
                }) {
                    entities[workerIdx].order = .harvest(geyserId)
                    entities[workerIdx].lastResourceNodeId = geyserId
                }
            }
        }
    }

    private func updateUnits(dt: TimeInterval) {
        for i in entities.indices {
            guard !entities[i].spec.isBuilding, entities[i].hp > 0 else { continue }

            // Cooldowns & buffs
            if entities[i].hitFlash > 0 { entities[i].hitFlash = max(0, entities[i].hitFlash - dt) }
            if entities[i].attackTimer > 0 { entities[i].attackTimer = max(0, entities[i].attackTimer - dt) }
            if entities[i].stimRemaining > 0 { entities[i].stimRemaining = max(0, entities[i].stimRemaining - dt) }
            if entities[i].frenzyRemaining > 0 { entities[i].frenzyRemaining = max(0, entities[i].frenzyRemaining - dt) }
            if entities[i].abilityCooldown > 0 { entities[i].abilityCooldown = max(0, entities[i].abilityCooldown - dt) }

            // Conclave Shield Regeneration (out of combat for 4s)
            if entities[i].spec.maxShield > 0 {
                if entities[i].shieldRegenDelay > 0 {
                    entities[i].shieldRegenDelay = max(0, entities[i].shieldRegenDelay - dt)
                } else if entities[i].shield < entities[i].spec.maxShield {
                    entities[i].shield = min(entities[i].spec.maxShield, entities[i].shield + 10.0 * CGFloat(dt))
                }
            }

            // Swarm Bio Regeneration (stronger on Creep!)
            if entities[i].spec.faction == .swarm && entities[i].hp < entities[i].spec.maxHP {
                let regenRate: CGFloat = entities[i].onCreep ? 3.2 : 1.0
                entities[i].hp = min(entities[i].spec.maxHP, entities[i].hp + regenRate * CGFloat(dt))
            }

            // Medic Auto-Healing
            if entities[i].spec.isHealer {
                updateMedicUnit(index: i, dt: dt)
                continue
            }

            // Process Current Order
            switch entities[i].order {
            case .idle:
                // Idle combat units auto-engage nearby threats!
                if !entities[i].spec.isWorker {
                    let scanR = max(entities[i].effectiveRange + 75, 195)
                    if let target = findBestEnemyTarget(for: entities[i], searchRadius: scanR) {
                        engageTarget(unitIndex: i, target: target, dt: dt, allowChase: !entities[i].isSieged)
                    }
                } else {
                    // Idle worker defends self only if enemy is right next to it
                    if let threat = findBestEnemyTarget(for: entities[i], searchRadius: 55) {
                        engageTarget(unitIndex: i, target: threat, dt: dt, allowChase: false)
                    }
                }

            case .holdPosition:
                if let target = findBestEnemyTarget(for: entities[i], searchRadius: entities[i].effectiveRange) {
                    engageTarget(unitIndex: i, target: target, dt: dt, allowChase: false)
                }

            case .move(let dest):
                if moveUnitAlongPath(index: i, finalDest: dest, dt: dt, stopDist: 14) {
                    entities[i].order = .idle
                }

            case .attackMove(let dest):
                let aggroRange = max(entities[i].effectiveRange + 85, 220)
                if let target = findBestEnemyTarget(for: entities[i], searchRadius: aggroRange) {
                    engageTarget(unitIndex: i, target: target, dt: dt, allowChase: !entities[i].isSieged)
                } else if moveUnitAlongPath(index: i, finalDest: dest, dt: dt, stopDist: 18) {
                    entities[i].order = .idle
                }

            case .patrol(let pA, let pB):
                let aggroRange = max(entities[i].effectiveRange + 85, 210)
                if let target = findBestEnemyTarget(for: entities[i], searchRadius: aggroRange) {
                    engageTarget(unitIndex: i, target: target, dt: dt, allowChase: !entities[i].isSieged)
                } else if moveUnitAlongPath(index: i, finalDest: pB, dt: dt, stopDist: 18) {
                    entities[i].order = .patrol(pB, pA)
                    entities[i].pathWaypoints = computePath(from: entities[i].position, to: pA, isAir: entities[i].spec.isAir)
                }

            case .attackTarget(let targetId):
                if let target = entity(id: targetId), target.hp > 0 {
                    engageTarget(unitIndex: i, target: target, dt: dt, allowChase: !entities[i].isSieged)
                } else {
                    entities[i].order = .idle
                }

            case .harvest(let resId):
                updateWorkerHarvest(index: i, resourceId: resId, dt: dt)

            case .returnCargo(let baseId):
                updateWorkerReturn(index: i, baseId: baseId, dt: dt)

            case .buildAt(let bKind, let pos, let geyserId):
                if entities[i].position.distance(to: pos) <= bKind.spec.radius + 32 {
                    // Instantiate building!
                    var b = spawnEntity(kind: bKind, team: entities[i].team, at: pos, underConstruction: true)
                    b.attachedGeyserId = geyserId
                    if let bIdx = entityIndexById[b.id] {
                        entities[bIdx].attachedGeyserId = geyserId
                    }
                    if let gId = geyserId, let rIdx = resourceIndex(id: gId) {
                        resources[rIdx].refineryEntityId = b.id
                    }
                    if entities[i].spec.faction == .conclave {
                        // Protoss Probe warps in and immediately returns to mining!!
                        spawnEffect(.blinkFlash, at: pos, duration: 0.6)
                        assignWorkerToNearestMineral(workerId: entities[i].id)
                    } else {
                        entities[i].order = .construct(b.id)
                        entities[i].pathWaypoints.removeAll()
                    }
                } else {
                    _ = moveUnitAlongPath(index: i, finalDest: pos, dt: dt, stopDist: bKind.spec.radius + 20)
                }

            case .construct(let buildingId):
                if let bIdx = entityIndexById[buildingId], entities[bIdx].hp > 0, entities[bIdx].isUnderConstruction {
                    let bPos = entities[bIdx].position
                    if entities[i].position.distance(to: bPos) <= entities[bIdx].spec.radius + 34 {
                        entities[i].facing = (bPos - entities[i].position).angle
                        advanceConstruction(index: bIdx, dt: dt)
                    } else {
                        _ = moveUnitAlongPath(index: i, finalDest: bPos, dt: dt, stopDist: entities[bIdx].spec.radius + 22)
                    }
                } else {
                    // Done constructing -> resume harvesting!
                    assignWorkerToNearestMineral(workerId: entities[i].id)
                }
            }
        }
    }

    private func updateMedicUnit(index i: Int, dt: TimeInterval) {
        let team = entities[i].team
        // Find injured friendly unit nearby
        let myPos = entities[i].position
        let injured = entities
            .filter { $0.team == team && !$0.spec.isBuilding && $0.id != entities[i].id && $0.hp > 0 && $0.hp < $0.spec.maxHP }
            .min(by: { $0.position.distanceSquared(to: myPos) < $1.position.distanceSquared(to: myPos) })

        if let patient = injured, patient.position.distance(to: myPos) <= 280 {
            if patient.position.distance(to: myPos) <= entities[i].effectiveRange {
                entities[i].facing = (patient.position - myPos).angle
                if entities[i].attackTimer <= 0, let pIdx = entityIndexById[patient.id] {
                    entities[pIdx].hp = min(entities[pIdx].spec.maxHP, entities[pIdx].hp + 8.5)
                    entities[i].attackTimer = entities[i].effectiveCooldown
                    spawnProjectile(team: team, style: .healBeam, start: myPos, targetPos: patient.position, targetId: patient.id, speed: 600, damage: 0, bonusArmored: 0, bonusLight: 0, splash: 0)
                }
            } else {
                _ = moveUnitAlongPath(index: i, finalDest: patient.position, dt: dt, stopDist: entities[i].effectiveRange * 0.75)
            }
            return
        }

        // Otherwise follow explicit move/attackMove order
        switch entities[i].order {
        case .move(let dest), .attackMove(let dest):
            if moveUnitAlongPath(index: i, finalDest: dest, dt: dt, stopDist: 18) {
                entities[i].order = .idle
            }
        case .patrol(let a, let b):
            if moveUnitAlongPath(index: i, finalDest: b, dt: dt, stopDist: 18) {
                entities[i].order = .patrol(b, a)
            }
        default:
            break
        }
    }

    private func updateWorkerHarvest(index i: Int, resourceId: Int, dt: TimeInterval) {
        guard let rIdx = resourceIndex(id: resourceId), !resources[rIdx].isDepleted else {
            assignWorkerToNearestMineral(workerId: entities[i].id)
            return
        }
        let res = resources[rIdx]
        if res.type == .gasGeyser && res.refineryEntityId == nil {
            entities[i].order = .idle
            return
        }

        let dist = entities[i].position.distance(to: res.position)
        if dist <= 42 {
            entities[i].facing = (res.position - entities[i].position).angle
            entities[i].harvestTimer += dt
            if entities[i].harvestTimer >= 1.75 {
                entities[i].harvestTimer = 0
                let yield: Int
                switch res.type {
                case .crystals:     yield = 10
                case .goldCrystals: yield = 15
                case .gasGeyser:    yield = 8
                }
                let taken = min(yield, resources[rIdx].remaining)
                resources[rIdx].remaining -= taken
                entities[i].cargoType = res.type
                entities[i].cargoAmount = taken
                entities[i].lastResourceNodeId = res.id

                // Find nearest completed friendly base
                let team = entities[i].team
                if let base = entities
                    .filter({ $0.team == team && $0.spec.isBase && !$0.isUnderConstruction && $0.hp > 0 })
                    .min(by: { $0.position.distanceSquared(to: entities[i].position) < $1.position.distanceSquared(to: entities[i].position) }) {
                    entities[i].order = .returnCargo(base.id)
                    entities[i].pathWaypoints = computePath(from: entities[i].position, to: base.position, isAir: false)
                } else {
                    entities[i].order = .idle
                }
            }
        } else {
            _ = moveUnitAlongPath(index: i, finalDest: res.position, dt: dt, stopDist: 34)
        }
    }

    private func updateWorkerReturn(index i: Int, baseId: Int, dt: TimeInterval) {
        guard let bIdx = entityIndexById[baseId], entities[bIdx].hp > 0 else {
            entities[i].order = .idle
            return
        }
        let basePos = entities[bIdx].position
        if entities[i].position.distance(to: basePos) <= entities[bIdx].spec.radius + 26 {
            let rawAmount = entities[i].cargoAmount
            let mult: CGFloat = entities[i].team == .enemy ? difficulty.incomeMultiplier : 1.0
            let credited = max(1, Int(CGFloat(rawAmount) * mult))
            if let cType = entities[i].cargoType {
                if cType == .gasGeyser {
                    if entities[i].team == .player {
                        playerEcon.gas += credited
                        playerEcon.totalGasMined += credited
                        spawnEffect(.floatingText("+\(credited) Gas", 0x45FF8A), at: basePos + Vec2(x: 16, y: 36), duration: 0.9)
                    } else {
                        enemyEcon.gas += credited
                        enemyEcon.totalGasMined += credited
                    }
                } else {
                    if entities[i].team == .player {
                        playerEcon.crystals += credited
                        playerEcon.totalCrystalsMined += credited
                        spawnEffect(.floatingText("+\(credited)", 0x4CE4FF), at: basePos + Vec2(x: -10, y: 36), duration: 0.9)
                    } else {
                        enemyEcon.crystals += credited
                        enemyEcon.totalCrystalsMined += credited
                    }
                }
            }
            entities[i].cargoAmount = 0
            entities[i].cargoType = nil

            if let lastRes = entities[i].lastResourceNodeId, let rIdx = resourceIndex(id: lastRes), !resources[rIdx].isDepleted {
                entities[i].order = .harvest(lastRes)
                entities[i].pathWaypoints = computePath(from: entities[i].position, to: resources[rIdx].position, isAir: false)
            } else {
                assignWorkerToNearestMineral(workerId: entities[i].id)
            }
        } else {
            _ = moveUnitAlongPath(index: i, finalDest: basePos, dt: dt, stopDist: entities[bIdx].spec.radius + 18)
        }
    }

    func assignWorkerToNearestMineral(workerId: Int) {
        guard let idx = entityIndexById[workerId] else { return }
        let pos = entities[idx].position
        if let nearest = resources
            .filter({ ($0.type == .crystals || $0.type == .goldCrystals) && !$0.isDepleted })
            .min(by: { $0.position.distanceSquared(to: pos) < $1.position.distanceSquared(to: pos) }) {
            entities[idx].order = .harvest(nearest.id)
            entities[idx].lastResourceNodeId = nearest.id
            entities[idx].pathWaypoints = computePath(from: pos, to: nearest.position, isAir: false)
        }
    }

    // MARK: - Movement, Separation & A* Pathfinding

    private func moveUnitAlongPath(index i: Int, finalDest: Vec2, dt: TimeInterval, stopDist: CGFloat) -> Bool {
        let speed = entities[i].effectiveMoveSpeed
        guard speed > 0 else { return false }

        let pos = entities[i].position
        if pos.distance(to: finalDest) <= stopDist {
            entities[i].pathWaypoints.removeAll()
            return true
        }

        // Advance along waypoints if available
        var steerTarget = finalDest
        while let first = entities[i].pathWaypoints.first {
            if pos.distance(to: first) <= 22 {
                entities[i].pathWaypoints.removeFirst()
            } else {
                steerTarget = first
                break
            }
        }

        var dir = (steerTarget - pos).normalized()

        // Smooth Boids local separation from nearby same-layer units
        var sep = Vec2.zero
        let myAir = entities[i].spec.isAir
        let myR = entities[i].spec.radius
        for j in entities.indices where j != i {
            let other = entities[j]
            guard other.hp > 0 else { continue }
            if other.spec.isAir != myAir && !other.spec.isBuilding { continue }
            if myAir && other.spec.isBuilding { continue }
            let minDist = myR + other.spec.radius + (other.spec.isBuilding ? 6 : 3)
            let dSq = pos.distanceSquared(to: other.position)
            if dSq < minDist * minDist && dSq > 0.001 {
                let d = sqrt(dSq)
                let push = (pos - other.position) / d
                let weight: CGFloat = other.spec.isBuilding ? 1.8 : 0.9
                sep = sep + push * ((minDist - d) / minDist) * weight
            }
        }

        dir = (dir + sep).normalized()
        let stepVec = dir * (speed * CGFloat(dt))
        let candidate = clampToWorld(pos + stepVec, margin: myR + 4)

        if myAir || map.tileAt(worldPos: candidate).isWalkable {
            entities[i].position = candidate
        } else {
            // Slide along X or Y axis if brushing cliff edge
            let candX = clampToWorld(Vec2(x: pos.x + stepVec.x, y: pos.y), margin: myR + 4)
            let candY = clampToWorld(Vec2(x: pos.x, y: pos.y + stepVec.y), margin: myR + 4)
            if map.tileAt(worldPos: candX).isWalkable {
                entities[i].position = candX
            } else if map.tileAt(worldPos: candY).isWalkable {
                entities[i].position = candY
            } else {
                // Recompute A* path around obstacle
                entities[i].pathWaypoints = computePath(from: pos, to: finalDest, isAir: false)
            }
        }

        if dir.lengthSquared > 0.01 {
            entities[i].facing = dir.angle
        }
        return false
    }

    func computePath(from start: Vec2, to goal: Vec2, isAir: Bool) -> [Vec2] {
        if isAir { return [goal] }
        let cols = map.config.cols
        let rows = map.config.rows
        let ts = map.config.tileSize

        let sCol = max(1, min(cols - 2, Int(start.x / ts)))
        let sRow = max(1, min(rows - 2, Int(start.y / ts)))
        var gCol = max(1, min(cols - 2, Int(goal.x / ts)))
        var gRow = max(1, min(rows - 2, Int(goal.y / ts)))

        // Snap unwalkable goal to nearest walkable tile
        if !map.tile(col: gCol, row: gRow).isWalkable {
            outer: for radius in 1...4 {
                for dr in -radius...radius {
                    for dc in -radius...radius {
                        if map.tile(col: gCol + dc, row: gRow + dr).isWalkable {
                            gCol += dc; gRow += dr
                            break outer
                        }
                    }
                }
            }
        }

        if sCol == gCol && sRow == gRow { return [goal] }

        // Fast line-of-sight shortcut before full A*
        if hasWalkableLine(from: start, to: goal) {
            return [goal]
        }

        let total = cols * rows
        let startIdx = sRow * cols + sCol
        let goalIdx = gRow * cols + gCol

        var gScore = Array(repeating: Float.greatestFiniteMagnitude, count: total)
        var cameFrom = Array(repeating: -1, count: total)
        var closed = Array(repeating: false, count: total)
        gScore[startIdx] = 0

        // Compact binary min-heap of (fScore, tileIndex)
        var heap: [(Float, Int)] = [(0, startIdx)]

        func heapPush(_ item: (Float, Int)) {
            heap.append(item)
            var idx = heap.count - 1
            while idx > 0 {
                let p = (idx - 1) >> 1
                if heap[p].0 <= heap[idx].0 { break }
                heap.swapAt(p, idx)
                idx = p
            }
        }

        func heapPop() -> (Float, Int) {
            let top = heap[0]
            let last = heap.removeLast()
            if !heap.isEmpty {
                heap[0] = last
                var idx = 0
                let count = heap.count
                while true {
                    let l = idx * 2 + 1
                    let r = l + 1
                    var smallest = idx
                    if l < count && heap[l].0 < heap[smallest].0 { smallest = l }
                    if r < count && heap[r].0 < heap[smallest].0 { smallest = r }
                    if smallest == idx { break }
                    heap.swapAt(idx, smallest)
                    idx = smallest
                }
            }
            return top
        }

        let dirs: [(Int, Int, Float)] = [
            (1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0),
            (1, 1, 1.414), (-1, 1, 1.414), (1, -1, 1.414), (-1, -1, 1.414)
        ]

        var iterations = 0
        var found = false
        while !heap.isEmpty && iterations < 1200 {
            iterations += 1
            let (_, cur) = heapPop()
            if closed[cur] { continue }
            closed[cur] = true
            if cur == goalIdx {
                found = true
                break
            }
            let c = cur % cols
            let r = cur / cols
            let curG = gScore[cur]

            for (dc, dr, cost) in dirs {
                let nc = c + dc
                let nr = r + dr
                guard nc >= 0, nc < cols, nr >= 0, nr < rows else { continue }
                let nIdx = nr * cols + nc
                if closed[nIdx] { continue }
                guard map.tile(col: nc, row: nr).isWalkable else { continue }
                // Prevent diagonal corner clipping across cliffs
                if dc != 0 && dr != 0 {
                    if !map.tile(col: c + dc, row: r).isWalkable || !map.tile(col: c, row: r + dr).isWalkable {
                        continue
                    }
                }
                let tentG = curG + cost
                if tentG < gScore[nIdx] {
                    gScore[nIdx] = tentG
                    cameFrom[nIdx] = cur
                    let h = Float(abs(gCol - nc) + abs(gRow - nr))
                    heapPush((tentG + h, nIdx))
                }
            }
        }

        guard found else { return [goal] }

        var rawPath: [Vec2] = []
        var trace = goalIdx
        while trace != -1 && trace != startIdx {
            let tc = trace % cols
            let tr = trace / cols
            rawPath.append(map.tileCenter(col: tc, row: tr))
            trace = cameFrom[trace]
        }
        rawPath.reverse()
        // Downsample every 2nd waypoint for natural smooth curves
        var simplified: [Vec2] = []
        for (i, pt) in rawPath.enumerated() {
            if i % 2 == 1 || i == rawPath.count - 1 {
                simplified.append(pt)
            }
        }
        simplified.append(goal)
        return simplified
    }

    private func hasWalkableLine(from a: Vec2, to b: Vec2) -> Bool {
        let dist = a.distance(to: b)
        let steps = max(2, Int(dist / 22))
        for s in 1..<steps {
            let t = CGFloat(s) / CGFloat(steps)
            let p = Vec2(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            if !map.tileAt(worldPos: p).isWalkable { return false }
        }
        return true
    }

    private func formationOffsets(count: Int, spacing: CGFloat) -> [Vec2] {
        guard count > 1 else { return [.zero] }
        let cols = Int(ceil(sqrt(Double(count))))
        var result: [Vec2] = []
        for i in 0..<count {
            let r = i / cols
            let c = i % cols
            let ox = (CGFloat(c) - CGFloat(cols - 1) * 0.5) * spacing
            let oy = (CGFloat(r) - CGFloat((count - 1) / cols) * 0.5) * spacing
            result.append(Vec2(x: ox, y: oy))
        }
        return result
    }

    // MARK: - Combat & Projectiles

    private func findBestEnemyTarget(for attacker: Entity, searchRadius: CGFloat) -> Entity? {
        guard attacker.spec.attackDamage > 0 else { return nil }
        let enemyTeam: PlayerTeam = attacker.team == .player ? .enemy : .player
        let rSq = searchRadius * searchRadius
        var bestCombat: Entity?
        var bestCombatDistSq = CGFloat.greatestFiniteMagnitude
        var bestBldg: Entity?
        var bestBldgDistSq = CGFloat.greatestFiniteMagnitude

        for candidate in entities where candidate.team == enemyTeam && candidate.hp > 0 {
            if candidate.spec.isAir && !attacker.spec.canHitAir { continue }
            if !candidate.spec.isAir && !attacker.spec.canHitGround { continue }
            // Respect Fog of War for player units
            if attacker.team == .player && !isVisibleToPlayer(worldPos: candidate.position) { continue }
            let dSq = attacker.position.distanceSquared(to: candidate.position)
            if dSq > rSq { continue }

            // Prioritize combat units & turrets over non-combat buildings!
            if !candidate.spec.isBuilding || candidate.spec.attackDamage > 0 {
                if dSq < bestCombatDistSq {
                    bestCombatDistSq = dSq
                    bestCombat = candidate
                }
            } else {
                if dSq < bestBldgDistSq {
                    bestBldgDistSq = dSq
                    bestBldg = candidate
                }
            }
        }
        return bestCombat ?? bestBldg
    }

    private func engageTarget(unitIndex i: Int, target: Entity, dt: TimeInterval, allowChase: Bool) {
        let dist = entities[i].position.distance(to: target.position)
        let engageDist = entities[i].effectiveRange + target.spec.radius
        if dist <= engageDist {
            entities[i].facing = (target.position - entities[i].position).angle
            if entities[i].attackTimer <= 0 {
                fireWeapon(attacker: entities[i], target: target)
                entities[i].attackTimer = entities[i].effectiveCooldown
            }
        } else if allowChase {
            _ = moveUnitAlongPath(index: i, finalDest: target.position, dt: dt, stopDist: max(18, engageDist * 0.85))
        }
    }

    private func fireWeapon(attacker: Entity, target: Entity) {
        let econ = economy(for: attacker.team)
        let weaponBonus = CGFloat(econ.weaponLevel) * (attacker.effectiveDamage >= 22 ? 3.0 : 1.5)
        let dmg = attacker.effectiveDamage + weaponBonus
        let splash = attacker.effectiveSplash

        let style: ProjectileStyle
        let speed: CGFloat
        switch attacker.kind {
        case .vTrooper, .vWorker:
            style = .gaussBullet; speed = 640
        case .vMarauder:
            style = .heavyShell; speed = 420
        case .vSiegeTank:
            style = attacker.isSieged ? .siegeArtillery : .heavyShell
            speed = attacker.isSieged ? 520 : 480
        case .vValkyrie, .vMissileTurret:
            style = .missile; speed = 440
        case .vDreadnought:
            style = .plasmaLaser; speed = 580
        case .sSkitter, .sHarvester, .sBehemoth, .cTemplar, .cProbe:
            // Melee strike — instant hit!
            applyDamage(targetId: target.id, rawDamage: dmg, bonusArmored: attacker.spec.bonusVsArmored, bonusLight: attacker.spec.bonusVsLight, splashRadius: splash, impactPos: target.position, attackerTeam: attacker.team)
            if splash > 0 {
                spawnEffect(.explosion(radius: splash, colorHex: 0xD946EF), at: target.position, duration: 0.32)
            }
            return
        case .sSpitter, .sRavager, .sScreecher, .sSpineCrawler:
            style = .acidSpit; speed = 470
        case .cStalker, .cImmortal, .cPhotonSpire:
            style = .psionicBolt; speed = 520
        case .cColossus:
            style = .thermalLance; speed = 780
        case .cVoidRay:
            style = .voidBeam; speed = 760
        case .cCarrier:
            style = .carrierDrone; speed = 500
        default:
            style = .gaussBullet; speed = 500
        }

        spawnProjectile(
            team: attacker.team,
            style: style,
            start: attacker.position,
            targetPos: target.position,
            targetId: target.id,
            speed: speed,
            damage: dmg,
            bonusArmored: attacker.spec.bonusVsArmored,
            bonusLight: attacker.spec.bonusVsLight,
            splash: splash
        )

        // Rate-limited combat audio (only when visible to player)
        if elapsedTime - lastSoundFire > 0.14 && isVisibleToPlayer(worldPos: attacker.position) {
            lastSoundFire = elapsedTime
            switch style {
            case .siegeArtillery, .heavyShell, .corrosiveMortar:
                onSoundEvent?(.heavyCannon)
            case .thermalLance, .voidBeam, .psionicBolt, .yamatoBeam:
                onSoundEvent?(.plasmaBeam)
            case .acidSpit:
                onSoundEvent?(.acidSpit)
            default:
                onSoundEvent?(.laserFire)
            }
        }
    }

    private func spawnProjectile(team: PlayerTeam, style: ProjectileStyle, start: Vec2, targetPos: Vec2, targetId: Int?, speed: CGFloat, damage: CGFloat, bonusArmored: CGFloat, bonusLight: CGFloat, splash: CGFloat) {
        let p = Projectile(
            id: nextProjectileId,
            team: team,
            style: style,
            start: start,
            position: start,
            targetPos: targetPos,
            targetEntityId: targetId,
            speed: speed,
            damage: damage,
            bonusVsArmored: bonusArmored,
            bonusVsLight: bonusLight,
            splashRadius: splash,
            age: 0,
            maxLifetime: 1.6
        )
        nextProjectileId += 1
        projectiles.append(p)
    }

    private func updateProjectiles(dt: TimeInterval) {
        for i in projectiles.indices.reversed() {
            projectiles[i].age += dt
            let p = projectiles[i]

            // Instant-beam styles stay briefly as visible laser streaks, deal damage on frame 1
            if p.style == .thermalLance || p.style == .voidBeam || p.style == .healBeam {
                if p.age <= dt * 1.1 && p.damage > 0 {
                    applyDamage(targetId: p.targetEntityId, rawDamage: p.damage, bonusArmored: p.bonusVsArmored, bonusLight: p.bonusVsLight, splashRadius: p.splashRadius, impactPos: p.targetPos, attackerTeam: p.team)
                }
                if p.age >= 0.22 {
                    projectiles.remove(at: i)
                }
                continue
            }

            let liveDest: Vec2
            if let tid = p.targetEntityId, let t = entity(id: tid), t.hp > 0 {
                liveDest = t.position
            } else {
                liveDest = p.targetPos
            }

            let delta = liveDest - p.position
            let dist = delta.length
            let stepDist = p.speed * CGFloat(dt)
            if dist <= stepDist + 8 || p.age >= p.maxLifetime {
                applyDamage(targetId: p.targetEntityId, rawDamage: p.damage, bonusArmored: p.bonusVsArmored, bonusLight: p.bonusVsLight, splashRadius: p.splashRadius, impactPos: liveDest, attackerTeam: p.team)
                if p.splashRadius > 0 {
                    let hex: UInt32 = (p.style == .corrosiveMortar) ? 0x84FF4E : ((p.style == .yamatoBeam) ? 0x38D9FF : 0xFF8C38)
                    spawnEffect(.explosion(radius: p.splashRadius, colorHex: hex), at: liveDest, duration: 0.45)
                }
                projectiles.remove(at: i)
            } else {
                projectiles[i].position = p.position + delta.normalized() * stepDist
            }
        }
    }

    private func applyDamage(targetId: Int?, rawDamage: CGFloat, bonusArmored: CGFloat, bonusLight: CGFloat, splashRadius: CGFloat, impactPos: Vec2, attackerTeam: PlayerTeam) {
        let defenderTeam: PlayerTeam = attackerTeam == .player ? .enemy : .player

        func damageSingle(index idx: Int, scale: CGFloat) {
            let defSpec = entities[idx].spec
            let defEcon = economy(for: entities[idx].team)
            var totalDmg = rawDamage
            if defSpec.armorClass == .armored || defSpec.armorClass == .structure {
                totalDmg += bonusArmored
            } else if defSpec.armorClass == .light {
                totalDmg += bonusLight
            }
            let effectiveArmor = defSpec.armor + CGFloat(defEcon.armorLevel)
            var finalDmg = max(2.0, (totalDmg - effectiveArmor) * scale)

            // Absorb with Conclave Plasma Shields first
            if entities[idx].shield > 0 {
                let absorbed = min(entities[idx].shield, finalDmg)
                entities[idx].shield -= absorbed
                finalDmg -= absorbed
                entities[idx].shieldRegenDelay = 4.2
            }
            if finalDmg > 0 {
                entities[idx].hp -= finalDmg
            }
            entities[idx].hitFlash = 0.14

            // Notify player if base/worker is under attack!
            if entities[idx].team == .player && (defSpec.isBuilding || defSpec.isWorker) && elapsedTime - lastBaseUnderAttackAlert > 9.0 {
                lastBaseUnderAttackAlert = elapsedTime
                pushAlert(L10n.t("Base Under Attack!", "基地正遭受攻击！"), at: entities[idx].position, danger: true)
                onSoundEvent?(.alertWarning)
                onHapticEvent?(.warning)
            }

            // Notify AI if its base is attacked
            if entities[idx].team == .enemy && (defSpec.isBuilding || defSpec.isWorker) {
                aiCommander.notifyUnderAttack(at: entities[idx].position)
            }
        }

        if splashRadius > 0 {
            for idx in entities.indices where entities[idx].team == defenderTeam && entities[idx].hp > 0 {
                let d = entities[idx].position.distance(to: impactPos)
                if d <= splashRadius + entities[idx].spec.radius {
                    let falloff: CGFloat = d <= splashRadius * 0.45 ? 1.0 : 0.62
                    damageSingle(index: idx, scale: falloff)
                }
            }
        } else if let tid = targetId, let idx = entityIndexById[tid], entities[idx].hp > 0 {
            damageSingle(index: idx, scale: 1.0)
        }
    }

    private func cleanupDeadEntities() {
        var anyDied = false
        for i in entities.indices.reversed() {
            if entities[i].hp <= 0 {
                let dead = entities.remove(at: i)
                anyDied = true
                selectedIds.remove(dead.id)
                rememberedEnemyBuildings.removeValue(forKey: dead.id)
                for g in 1...4 { controlGroups[g]?.remove(dead.id) }

                if let gId = dead.attachedGeyserId, let rIdx = resourceIndex(id: gId) {
                    resources[rIdx].refineryEntityId = nil
                }

                if dead.team == .player {
                    playerEcon.unitsLost += 1
                    enemyEcon.enemiesDestroyed += 1
                } else if dead.team == .enemy {
                    enemyEcon.unitsLost += 1
                    playerEcon.enemiesDestroyed += 1
                }

                let radius: CGFloat = dead.spec.isBuilding ? 54 : (dead.spec.radius * 1.9)
                let color: UInt32 = dead.spec.faction == .swarm ? 0xD946EF : (dead.spec.faction == .conclave ? 0x38D9FF : 0xFF9F43)
                spawnEffect(.explosion(radius: radius, colorHex: color), at: dead.position, duration: dead.spec.isBuilding ? 0.7 : 0.42)
                if isVisibleToPlayer(worldPos: dead.position) {
                    onSoundEvent?(dead.spec.isBuilding ? .explosionLarge : .explosionSmall)
                    if dead.spec.isBuilding { onHapticEvent?(.heavy) }
                }
            }
        }
        if anyDied {
            rebuildEntityIndex()
        }
    }

    // MARK: - Supply, Power, Creep, Watchtowers & Fog of War

    private func recalculateSuppliesAndAuras() {
        var pUsed = 0, pCap = 0, eUsed = 0, eCap = 0
        for e in entities where e.hp > 0 {
            if e.team == .player {
                pUsed += e.spec.supplyCost
                if !e.isUnderConstruction { pCap += e.spec.supplyProvided }
                for q in e.productionQueue {
                    if case .unit(let uk) = q.payload { pUsed += uk.spec.supplyCost * uk.spec.trainCount }
                }
            } else if e.team == .enemy {
                eUsed += e.spec.supplyCost
                if !e.isUnderConstruction { eCap += e.spec.supplyProvided }
                for q in e.productionQueue {
                    if case .unit(let uk) = q.payload { eUsed += uk.spec.supplyCost * uk.spec.trainCount }
                }
            }
        }
        playerEcon.supplyUsed = pUsed
        playerEcon.supplyCap = min(200, max(10, pCap))
        enemyEcon.supplyUsed = eUsed
        enemyEcon.supplyCap = min(200, max(10, eCap))

        // Update Power & Creep states
        for i in entities.indices {
            if entities[i].spec.requiresPower {
                entities[i].isPowered = isPointPowered(entities[i].position, team: entities[i].team)
            } else {
                entities[i].isPowered = true
            }
            if entities[i].spec.faction == .swarm && !entities[i].spec.isAir {
                entities[i].onCreep = isPointOnCreep(entities[i].position, team: entities[i].team)
            } else {
                entities[i].onCreep = false
            }
        }
    }

    private func updateWatchtowers() {
        for i in watchtowers.indices {
            let wtPos = watchtowers[i].position
            var playerNear = false
            var enemyNear = false
            for e in entities where !e.spec.isBuilding && e.hp > 0 {
                if e.position.distanceSquared(to: wtPos) <= 130 * 130 {
                    if e.team == .player { playerNear = true }
                    else if e.team == .enemy { enemyNear = true }
                }
            }
            let prev = watchtowers[i].owner
            if playerNear && !enemyNear {
                watchtowers[i].owner = .player
                if prev != .player {
                    pushAlert(L10n.t("Watchtower Captured! Wide Radar Active", "已占领瞭望塔！广域侦测激活"), at: wtPos, danger: false)
                    onSoundEvent?(.abilityTrigger)
                    onHapticEvent?(.success)
                }
            } else if enemyNear && !playerNear {
                watchtowers[i].owner = .enemy
            } else if !playerNear && !enemyNear {
                watchtowers[i].owner = .neutral
            }
        }
    }

    func updateFogOfWar() {
        let cols = map.config.cols
        let rows = map.config.rows
        let ts = map.config.tileSize

        // Downgrade visible (2) -> explored (1)
        for idx in fogGrid.indices {
            if fogGrid[idx] == 2 { fogGrid[idx] = 1 }
        }

        func revealCircle(center: Vec2, radius: CGFloat, canSeeHighGround: Bool) {
            let minC = max(0, Int((center.x - radius) / ts))
            let maxC = min(cols - 1, Int((center.x + radius) / ts))
            let minR = max(0, Int((center.y - radius) / ts))
            let maxR = min(rows - 1, Int((center.y + radius) / ts))
            let rSq = radius * radius

            for r in minR...maxR {
                let wy = (CGFloat(r) + 0.5) * ts
                let dy = wy - center.y
                let dySq = dy * dy
                let rowBase = r * cols
                for c in minC...maxC {
                    let wx = (CGFloat(c) + 0.5) * ts
                    let dx = wx - center.x
                    if dx * dx + dySq <= rSq {
                        if !canSeeHighGround && map.tiles[rowBase + c] == .highGround {
                            continue
                        }
                        fogGrid[rowBase + c] = 2
                    }
                }
            }
        }

        for e in entities where e.team == .player && e.hp > 0 {
            let tileElev = map.tileAt(worldPos: e.position).elevation
            let canSeeHigh = e.spec.isAir || tileElev >= 1 || e.spec.isBase
            revealCircle(center: e.position, radius: e.spec.sightRange, canSeeHighGround: canSeeHigh)
        }

        for wt in watchtowers where wt.owner == .player {
            revealCircle(center: wt.position, radius: wt.visionRadius, canSeeHighGround: true)
        }

        for scan in orbitalScans where scan.team == .player {
            revealCircle(center: scan.position, radius: scan.radius, canSeeHighGround: true)
        }

        // Remember spotted enemy buildings in fog shroud
        for e in entities where e.team == .enemy && e.spec.isBuilding && e.hp > 0 {
            if isVisibleToPlayer(worldPos: e.position) {
                rememberedEnemyBuildings[e.id] = RememberedBuilding(id: e.id, kind: e.kind, position: e.position)
            }
        }
    }

    func isVisibleToPlayer(worldPos: Vec2) -> Bool {
        let cols = map.config.cols
        let rows = map.config.rows
        let c = max(0, min(cols - 1, Int(worldPos.x / map.config.tileSize)))
        let r = max(0, min(rows - 1, Int(worldPos.y / map.config.tileSize)))
        return fogGrid[r * cols + c] == 2
    }

    func fogStateAt(col: Int, row: Int) -> UInt8 {
        guard col >= 0, col < map.config.cols, row >= 0, row < map.config.rows else { return 0 }
        return fogGrid[row * map.config.cols + col]
    }

    // MARK: - Alerts, VFX, Waves & End Conditions

    func spawnEffect(_ kind: EffectKind, at pos: Vec2, duration: TimeInterval) {
        effects.append(VisualEffect(id: nextEffectId, kind: kind, position: pos, age: 0, duration: duration))
        nextEffectId += 1
    }

    func pushAlert(_ msg: String, at pos: Vec2?, danger: Bool) {
        activeAlerts.insert(TacticalAlert(message: msg, worldPosition: pos, isDanger: danger, createdAt: elapsedTime), at: 0)
        if activeAlerts.count > 4 { activeAlerts.removeLast() }
        if let p = pos { lastAlertWorldPos = p }
    }

    private func spawnMission2Wave() {
        let spawnOrigin = map.enemyNatural
        var waveIds: Set<Int> = []
        for i in 0..<6 {
            let u = spawnEntity(kind: .sSkitter, team: .enemy, at: spawnOrigin + Vec2(x: CGFloat(i) * 18 - 45, y: 0), underConstruction: false)
            waveIds.insert(u.id)
        }
        for i in 0..<2 {
            let u = spawnEntity(kind: .sRavager, team: .enemy, at: spawnOrigin + Vec2(x: CGFloat(i) * 28 - 14, y: -26), underConstruction: false)
            waveIds.insert(u.id)
        }
        issueAttackMove(to: map.playerStart, unitIds: waveIds)
        pushAlert(L10n.t("Swarm Assault Wave Incoming!", "虫群进攻波次来袭！"), at: spawnOrigin, danger: true)
        onSoundEvent?(.alertWarning)
    }

    private func evaluateObjectivesAndWinCondition() {
        let playerBuildings = entities.filter { $0.team == .player && $0.spec.isBuilding && $0.hp > 0 }
        let enemyBuildings = entities.filter { $0.team == .enemy && $0.spec.isBuilding && $0.hp > 0 }

        if !objectives.isEmpty {
            for i in objectives.indices {
                switch objectives[i].id {
                case "survive":
                    if let s = mission?.surviveSeconds, elapsedTime >= s {
                        if !objectives[i].completed {
                            objectives[i].completed = true
                            pushAlert(L10n.t("Defense Held! Counterattack & Destroy the Hive!", "防线守住了！全线反击摧毁敌方主巢！"), at: nil, danger: false)
                            onSoundEvent?(.buildComplete)
                        }
                    }
                case "watchtower":
                    if watchtowers.contains(where: { $0.owner == .player }) {
                        objectives[i].completed = true
                    }
                case "destroy_hq":
                    if enemyBuildings.isEmpty {
                        objectives[i].completed = true
                    }
                default:
                    break
                }
            }
        }

        if playerBuildings.isEmpty {
            finishMatch(didWin: false)
        } else if enemyBuildings.isEmpty {
            finishMatch(didWin: true)
        }
    }

    private func finishMatch(didWin: Bool) {
        recordTelemetrySnapshot()
        let minutes = max(0.25, elapsedTime / 60.0)
        let apm = Int(Double(playerActionCount) / minutes)

        var stars = 0
        if didWin {
            stars = 1
            if elapsedTime < 600 { stars += 1 }
            if playerEcon.unitsLost < max(8, playerEcon.enemiesDestroyed) { stars += 1 }
        }

        if let m = mission {
            if didWin { ProgressStore.shared.recordCampaignWin(missionId: m.id, stars: stars) }
        } else {
            ProgressStore.shared.recordSkirmishResult(didWin: didWin)
        }

        matchSummary = MatchSummary(
            didWin: didWin,
            elapsedTime: elapsedTime,
            playerFaction: playerFaction,
            enemyFaction: enemyFaction,
            mapName: mission?.title ?? map.config.displayName,
            campaignMissionId: mission?.id,
            starsEarned: stars,
            apm: apm,
            playerEconomy: playerEcon,
            enemyEconomy: enemyEcon,
            telemetry: telemetryPoints
        )
        onSoundEvent?(didWin ? .victory : .defeat)
        onHapticEvent?(didWin ? .success : .warning)
        hudRevision &+= 1
    }

    private func recordTelemetrySnapshot() {
        var pArmy = 0
        var eArmy = 0
        for e in entities where !e.spec.isBuilding && !e.spec.isWorker && e.hp > 0 {
            let val = e.spec.costCrystals + e.spec.costGas * 2
            if e.team == .player { pArmy += val } else if e.team == .enemy { eArmy += val }
        }
        let deltaCrystals = playerEcon.totalCrystalsMined - lastPlayerCrystalsMined
        lastPlayerCrystalsMined = playerEcon.totalCrystalsMined
        telemetryPoints.append(TelemetryPoint(
            id: telemetryPoints.count,
            time: elapsedTime,
            playerArmyValue: pArmy,
            enemyArmyValue: eArmy,
            playerCrystalsRate: deltaCrystals * 6,
            playerSupply: playerEcon.supplyUsed,
            enemySupply: enemyEcon.supplyUsed
        ))
    }
}
