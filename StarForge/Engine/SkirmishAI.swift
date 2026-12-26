import Foundation
import CoreGraphics

@MainActor
final class SkirmishAI {
    private var underAttackPos: Vec2? = nil
    private var underAttackExpire: TimeInterval = 0
    private var lastWaveTime: TimeInterval = 0

    func notifyUnderAttack(at pos: Vec2) {
        underAttackPos = pos
        underAttackExpire = 14.0
    }

    func think(engine: RTSGameEngine) {
        let econ = engine.enemyEcon
        let faction = econ.faction
        let diff = engine.difficulty

        if underAttackExpire > 0 {
            underAttackExpire = max(0, underAttackExpire - diff.thinkInterval)
            if underAttackExpire == 0 { underAttackPos = nil }
        }

        let myEntities = engine.entities.filter { $0.team == .enemy && $0.hp > 0 }
        let bases = myEntities.filter { $0.spec.isBase && !$0.isUnderConstruction }
        guard let mainBase = bases.first else { return }

        let workers = myEntities.filter { $0.spec.isWorker }
        let buildings = myEntities.filter { $0.spec.isBuilding }
        let army = myEntities.filter { !$0.spec.isBuilding && !$0.spec.isWorker }

        // 1. Keep idle workers harvesting
        for w in workers where w.order == .idle {
            engine.assignWorkerToNearestMineral(workerId: w.id)
        }

        // 2. Assign up to 3 workers to completed Gas Refineries
        let refineries = buildings.filter { $0.spec.isRefinery && !$0.isUnderConstruction }
        for ref in refineries {
            if let gId = ref.attachedGeyserId {
                let assignedCount = workers.filter {
                    if case .harvest(let rid) = $0.order, rid == gId { return true }
                    return false
                }.count
                if assignedCount < 2 {
                    if let freeWorker = workers.first(where: {
                        if case .harvest(let rid) = $0.order, rid != gId { return true }
                        return $0.order == .idle
                    }), let wIdx = engine.entityIndexById[freeWorker.id] {
                        engine.entities[wIdx].order = .harvest(gId)
                        engine.entities[wIdx].lastResourceNodeId = gId
                    }
                }
            }
        }

        // 3. Train Workers up to saturation
        let desiredWorkers = min(20, bases.count * (diff == .recruit ? 7 : 10))
        if workers.count < desiredWorkers && econ.crystals >= 50 {
            _ = engine.enqueueUnit(faction.workerKind, team: .enemy)
        }

        // 4. Proactively build Supply building (and Pylon power for Conclave!)
        let supplyInProgress = buildings.contains { $0.kind == faction.supplyKind && $0.isUnderConstruction } ||
            workers.contains {
                if case .buildAt(let k, _, _) = $0.order, k == faction.supplyKind { return true }
                return false
            }
        let needPowerPylon = faction == .conclave && !buildings.contains { $0.kind == .cPylon }
        if ((econ.supplyUsed + 4 >= econ.supplyCap && econ.supplyCap < 140) || needPowerPylon) && !supplyInProgress && econ.crystals >= faction.supplyKind.spec.costCrystals {
            if let spot = findBuildSpot(near: mainBase.position, kind: faction.supplyKind, engine: engine) {
                _ = engine.tryPlaceBuilding(kind: faction.supplyKind, at: spot, team: .enemy, preferredWorkerId: nil)
            }
        }

        // 5. Build Gas Refinery after 22s
        if engine.elapsedTime > 22 && refineries.count < bases.count && econ.crystals >= faction.refineryKind.spec.costCrystals {
            let buildingRef = workers.contains {
                if case .buildAt(let k, _, _) = $0.order, k == faction.refineryKind { return true }
                return false
            }
            if !buildingRef {
                if let geyser = engine.resources
                    .filter({ $0.type == .gasGeyser && $0.refineryEntityId == nil && !$0.isDepleted })
                    .min(by: { $0.position.distanceSquared(to: mainBase.position) < $1.position.distanceSquared(to: mainBase.position) }),
                   geyser.position.distance(to: mainBase.position) < 420 {
                    _ = engine.tryPlaceBuilding(kind: faction.refineryKind, at: geyser.position, team: .enemy, preferredWorkerId: nil)
                }
            }
        }

        // 6. Tech Progression & Production Buildings
        let t1Count = countBuildingOrPending(faction.tier1ProdKind, buildings: buildings, workers: workers)
        let desiredT1 = diff == .recruit ? 1 : 2
        if t1Count < desiredT1 && econ.crystals >= faction.tier1ProdKind.spec.costCrystals {
            if let spot = findBuildSpot(near: mainBase.position, kind: faction.tier1ProdKind, engine: engine) {
                _ = engine.tryPlaceBuilding(kind: faction.tier1ProdKind, at: spot, team: .enemy, preferredWorkerId: nil)
            }
        }

        // Upgrade Building & Defense Turret
        let upgCount = countBuildingOrPending(faction.upgradeBuildingKind, buildings: buildings, workers: workers)
        if engine.elapsedTime > 55 && upgCount == 0 && econ.crystals >= faction.upgradeBuildingKind.spec.costCrystals {
            if let spot = findBuildSpot(near: mainBase.position, kind: faction.upgradeBuildingKind, engine: engine) {
                _ = engine.tryPlaceBuilding(kind: faction.upgradeBuildingKind, at: spot, team: .enemy, preferredWorkerId: nil)
            }
        }

        if engine.hasCompletedBuilding(faction.upgradeBuildingKind, team: .enemy) {
            if econ.weaponLevel <= econ.armorLevel {
                _ = engine.enqueueUpgrade(.weapons, team: .enemy)
            } else {
                _ = engine.enqueueUpgrade(.armor, team: .enemy)
            }

            let turrets = countBuildingOrPending(faction.turretKind, buildings: buildings, workers: workers)
            let wantTurrets = diff == .recruit ? 1 : 2
            if turrets < wantTurrets && econ.crystals >= faction.turretKind.spec.costCrystals {
                let rampGuard = mainBase.position + Vec2(x: -165, y: -135)
                if let spot = findBuildSpot(near: rampGuard, kind: faction.turretKind, engine: engine) {
                    _ = engine.tryPlaceBuilding(kind: faction.turretKind, at: spot, team: .enemy, preferredWorkerId: nil)
                }
            }
        }

        // Tier 2 & Tier 3 Buildings
        if engine.elapsedTime > 75 && engine.hasCompletedBuilding(faction.tier1ProdKind, team: .enemy) {
            let t2Count = countBuildingOrPending(faction.tier2ProdKind, buildings: buildings, workers: workers)
            if t2Count == 0 && econ.crystals >= faction.tier2ProdKind.spec.costCrystals && econ.gas >= faction.tier2ProdKind.spec.costGas {
                if let spot = findBuildSpot(near: mainBase.position, kind: faction.tier2ProdKind, engine: engine) {
                    _ = engine.tryPlaceBuilding(kind: faction.tier2ProdKind, at: spot, team: .enemy, preferredWorkerId: nil)
                }
            }
        }

        if engine.elapsedTime > 125 && faction.tier3ProdKind != faction.tier2ProdKind && diff != .recruit {
            let t3Count = countBuildingOrPending(faction.tier3ProdKind, buildings: buildings, workers: workers)
            if t3Count == 0 && engine.canBuild(faction.tier3ProdKind, team: .enemy).ok {
                if let spot = findBuildSpot(near: mainBase.position, kind: faction.tier3ProdKind, engine: engine) {
                    _ = engine.tryPlaceBuilding(kind: faction.tier3ProdKind, at: spot, team: .enemy, preferredWorkerId: nil)
                }
            }
        }

        // Natural Expansion (二矿) on Veteran+
        if diff != .recruit && engine.elapsedTime > 105 && bases.count < 2 && econ.crystals >= faction.baseKind.spec.costCrystals + 80 {
            let buildingBase = workers.contains {
                if case .buildAt(let k, _, _) = $0.order, k == faction.baseKind { return true }
                return false
            }
            if !buildingBase {
                if let spot = findBuildSpot(near: engine.map.enemyNatural, kind: faction.baseKind, engine: engine) {
                    _ = engine.tryPlaceBuilding(kind: faction.baseKind, at: spot, team: .enemy, preferredWorkerId: nil)
                }
            }
        }

        // 7. Train Balanced Army Composition
        trainArmy(faction: faction, econ: econ, engine: engine)

        // 8. Tactical Ability Usage on Commander & Grandmaster
        if diff == .commander || diff == .grandmaster {
            useTacticalAbilities(army: army, buildings: buildings, engine: engine)
        }

        // 9. Tactical Defense & Attack Wave Coordination
        let armyIds = Set(army.map(\.id))
        let armySupply = army.reduce(0) { $0 + $1.spec.supplyCost }

        if let threatPos = underAttackPos, !armyIds.isEmpty {
            engine.issueAttackMove(to: threatPos, unitIds: armyIds)
            return
        }

        // Send a scouting/watchtower squad or main attack wave when supply reaches threshold
        let cooldownBetweenWaves: TimeInterval = diff == .grandmaster ? 28 : 42
        if armySupply >= diff.attackThresholdSupply && (engine.elapsedTime - lastWaveTime > cooldownBetweenWaves) {
            lastWaveTime = engine.elapsedTime
            let targetPos: Vec2
            if let playerBase = engine.entities.first(where: { $0.team == .player && $0.spec.isBuilding && $0.hp > 0 }) {
                targetPos = playerBase.position
            } else {
                targetPos = engine.map.playerStart
            }
            engine.issueAttackMove(to: targetPos, unitIds: armyIds)
        }
    }

    private func trainArmy(faction: Faction, econ: PlayerEconomy, engine: RTSGameEngine) {
        switch faction {
        case .vanguard:
            if econ.gas >= 240 && econ.crystals >= 340 { _ = engine.enqueueUnit(.vDreadnought, team: .enemy) }
            if econ.gas >= 110 && econ.crystals >= 150 { _ = engine.enqueueUnit(.vSiegeTank, team: .enemy) }
            if econ.gas >= 85 && econ.crystals >= 135 { _ = engine.enqueueUnit(.vValkyrie, team: .enemy) }
            if econ.gas >= 60 && econ.crystals >= 100 && Int.random(in: 0..<4) == 0 { _ = engine.enqueueUnit(.vMedic, team: .enemy) }
            if econ.gas >= 25 && econ.crystals >= 95 && Int.random(in: 0..<2) == 0 { _ = engine.enqueueUnit(.vMarauder, team: .enemy) }
            if econ.crystals >= 50 { _ = engine.enqueueUnit(.vTrooper, team: .enemy) }

        case .swarm:
            if econ.gas >= 190 && econ.crystals >= 280 { _ = engine.enqueueUnit(.sBehemoth, team: .enemy) }
            if econ.gas >= 90 && econ.crystals >= 110 { _ = engine.enqueueUnit(.sScreecher, team: .enemy) }
            if econ.gas >= 45 && econ.crystals >= 100 {
                let pick: UnitKind = Bool.random() ? .sSpitter : .sRavager
                _ = engine.enqueueUnit(pick, team: .enemy)
            }
            if econ.crystals >= 50 { _ = engine.enqueueUnit(.sSkitter, team: .enemy) }

        case .conclave:
            if econ.gas >= 240 && econ.crystals >= 340 { _ = engine.enqueueUnit(.cCarrier, team: .enemy) }
            if econ.gas >= 175 && econ.crystals >= 260 { _ = engine.enqueueUnit(.cColossus, team: .enemy) }
            if econ.gas >= 130 && econ.crystals >= 200 { _ = engine.enqueueUnit(.cVoidRay, team: .enemy) }
            if econ.gas >= 95 && econ.crystals >= 220 { _ = engine.enqueueUnit(.cImmortal, team: .enemy) }
            if econ.gas >= 45 && econ.crystals >= 120 { _ = engine.enqueueUnit(.cStalker, team: .enemy) }
            if econ.crystals >= 100 { _ = engine.enqueueUnit(.cTemplar, team: .enemy) }
        }
    }

    private func useTacticalAbilities(army: [Entity], buildings: [Entity], engine: RTSGameEngine) {
        // Chrono Surge on Conclave Core
        for b in buildings where b.kind == .cAetherCore && b.abilityCooldown <= 0 {
            if let idx = engine.entityIndexById[b.id] {
                engine.entities[idx].abilityCooldown = AbilityKind.chronoSurge.cooldown
                for j in engine.entities.indices where engine.entities[j].team == .enemy && engine.entities[j].spec.isBuilding {
                    engine.entities[j].chronoRemaining = 15.0
                }
            }
        }
        // Combat Stim / Frenzy / Barrier when enemies are in range
        for u in army where u.abilityCooldown <= 0 {
            guard let idx = engine.entityIndexById[u.id] else { continue }
            let nearPlayer = engine.entities.contains { $0.team == .player && $0.hp > 0 && $0.position.distanceSquared(to: u.position) < 220 * 220 }
            guard nearPlayer else { continue }

            if u.spec.abilities.contains(.stimOverdrive) && u.hp > 32 {
                engine.entities[idx].hp -= 10
                engine.entities[idx].stimRemaining = 10.0
                engine.entities[idx].abilityCooldown = AbilityKind.stimOverdrive.cooldown
            } else if u.spec.abilities.contains(.swarmFrenzy) {
                engine.entities[idx].frenzyRemaining = 8.0
                engine.entities[idx].abilityCooldown = AbilityKind.swarmFrenzy.cooldown
            } else if u.spec.abilities.contains(.barrierOverload) && u.shield < u.spec.maxShield * 0.4 {
                engine.entities[idx].shield = min(u.spec.maxShield, u.shield + 80)
                engine.entities[idx].abilityCooldown = AbilityKind.barrierOverload.cooldown
            }
        }
    }

    private func countBuildingOrPending(_ kind: UnitKind, buildings: [Entity], workers: [Entity]) -> Int {
        let existing = buildings.filter { $0.kind == kind }.count
        let pending = workers.filter {
            if case .buildAt(let k, _, _) = $0.order, k == kind { return true }
            return false
        }.count
        return existing + pending
    }

    private func findBuildSpot(near center: Vec2, kind: UnitKind, engine: RTSGameEngine) -> Vec2? {
        let radii: [CGFloat] = [95, 135, 175, 220, 270]
        for rad in radii {
            for step in 0..<12 {
                let ang = CGFloat(step) * (.pi * 2 / 12) + 0.3
                let candidate = engine.clampToWorld(center + Vec2(x: cos(ang) * rad, y: sin(ang) * rad), margin: 70)
                let check = engine.isValidBuildLocation(kind, at: candidate, team: .enemy)
                if check.valid {
                    return check.snappedPos
                }
            }
        }
        return nil
    }
}
