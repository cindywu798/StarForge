import SpriteKit
import UIKit

@MainActor
final class BattlefieldScene: SKScene {
    unowned let engine: RTSGameEngine

    // Layers
    private let terrainLayer = SKNode()
    private let auraLayer = SKNode()     // Creep & Pylon Power Fields
    private let resourceLayer = SKNode()
    private let ghostLayer = SKNode()    // Fog-remembered enemy buildings & Rally lines
    private let entityLayer = SKNode()
    private let fxLayer = SKNode()       // Projectiles & visual effects
    private let fogSprite = SKSpriteNode()
    private let overlayLayer = SKNode()  // Selection marquee & Build ghost

    private let cameraNode = SKCameraNode()
    private var lastUpdateTime: TimeInterval = 0
    private var fogRenderTimer: TimeInterval = 0
    private var auraRenderTimer: TimeInterval = 0

    // Cached node pools
    private var resourceNodes: [Int: SKSpriteNode] = [:]
    private var watchtowerNodes: [Int: SKSpriteNode] = [:]
    private var entityNodes: [Int: EntitySpriteBundle] = [:]
    private var rememberedNodes: [Int: SKSpriteNode] = [:]
    private var marqueeNode = SKShapeNode()
    private var buildGhostNode = SKShapeNode()
    private var buildGhostCircle = SKShapeNode()
    private var ghostHoverPos: Vec2? = nil

    // Camera viewport state published for Minimap
    var currentCameraWorldRect: CGRect = .zero
    var cameraScaleValue: CGFloat = 1.0

    private final class EntitySpriteBundle {
        let root = SKNode()
        let shadow = SKShapeNode()
        let selectionRing = SKShapeNode()
        let sprite = SKSpriteNode()
        let hpBg = SKShapeNode()
        let hpFill = SKShapeNode()
        let shieldFill = SKShapeNode()
        let cargoDot = SKShapeNode()
        let statusBadge = SKShapeNode()
        var lastKind: UnitKind?
        var lastSieged: Bool = false
    }

    init(engine: RTSGameEngine, size: CGSize) {
        self.engine = engine
        super.init(size: size)
        self.scaleMode = .resizeFill
        self.backgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        super.didMove(to: view)
        setupSceneGraph()
        setupCamera()
        buildStaticTerrainAndResources()
        refreshFogTexture()
    }

    private func setupSceneGraph() {
        removeAllChildren()

        terrainLayer.zPosition = 0
        auraLayer.zPosition = 5
        resourceLayer.zPosition = 10
        ghostLayer.zPosition = 15
        entityLayer.zPosition = 20
        fxLayer.zPosition = 40
        fogSprite.zPosition = 60
        overlayLayer.zPosition = 80

        addChild(terrainLayer)
        addChild(auraLayer)
        addChild(resourceLayer)
        addChild(ghostLayer)
        addChild(entityLayer)
        addChild(fxLayer)
        addChild(fogSprite)
        addChild(overlayLayer)

        marqueeNode.strokeColor = UIColor(red: 0.25, green: 1.0, blue: 0.58, alpha: 0.95)
        marqueeNode.fillColor = UIColor(red: 0.20, green: 0.95, blue: 0.55, alpha: 0.16)
        marqueeNode.lineWidth = 2.0
        marqueeNode.isHidden = true
        overlayLayer.addChild(marqueeNode)

        buildGhostNode.lineWidth = 2.2
        buildGhostNode.isHidden = true
        overlayLayer.addChild(buildGhostNode)

        buildGhostCircle.lineWidth = 1.4
        buildGhostCircle.isHidden = true
        overlayLayer.addChild(buildGhostCircle)
    }

    private func setupCamera() {
        camera = cameraNode
        addChild(cameraNode)
        // Start focused cleanly on Player Main Base!
        cameraScaleValue = 1.05
        cameraNode.setScale(cameraScaleValue)
        focusCamera(on: engine.map.playerStart)
    }

    private func buildStaticTerrainAndResources() {
        let map = engine.map
        let tex = RTSTextureFactory.shared.buildTerrainTexture(for: map)
        let terrainSprite = SKSpriteNode(texture: tex, size: CGSize(width: map.config.worldWidth, height: map.config.worldHeight))
        terrainSprite.anchorPoint = .zero
        terrainSprite.position = .zero
        terrainLayer.addChild(terrainSprite)

        // Setup Fog sprite spanning world
        fogSprite.anchorPoint = .zero
        fogSprite.position = .zero
        fogSprite.size = CGSize(width: map.config.worldWidth, height: map.config.worldHeight)
        fogSprite.blendMode = .alpha

        // Resources
        for r in engine.resources {
            let s = SKSpriteNode(texture: RTSTextureFactory.shared.resourceTexture(r.type))
            s.position = r.position.cgPoint
            let dim: CGFloat = r.type == .gasGeyser ? 68 : 50
            s.size = CGSize(width: dim, height: dim)
            resourceLayer.addChild(s)
            resourceNodes[r.id] = s
        }

        // Watchtowers
        for wt in engine.watchtowers {
            let s = SKSpriteNode(texture: RTSTextureFactory.shared.watchtowerTexture(owner: wt.owner))
            s.position = wt.position.cgPoint
            s.size = CGSize(width: 66, height: 66)
            resourceLayer.addChild(s)
            watchtowerNodes[wt.id] = s
        }
    }

    // MARK: - Camera Control

    func focusCamera(on worldPos: Vec2) {
        cameraNode.position = clampCameraPosition(worldPos.cgPoint)
        updateCameraWorldRect()
    }

    func panCamera(screenDelta: CGPoint) {
        let next = CGPoint(
            x: cameraNode.position.x - screenDelta.x * cameraScaleValue,
            y: cameraNode.position.y + screenDelta.y * cameraScaleValue
        )
        cameraNode.position = clampCameraPosition(next)
        updateCameraWorldRect()
    }

    func zoomCamera(scaleFactor: CGFloat) {
        let clamped = max(0.58, min(1.75, cameraScaleValue / scaleFactor))
        cameraScaleValue = clamped
        cameraNode.setScale(clamped)
        cameraNode.position = clampCameraPosition(cameraNode.position)
        updateCameraWorldRect()
    }

    private func clampCameraPosition(_ pt: CGPoint) -> CGPoint {
        let mapW = engine.map.config.worldWidth
        let mapH = engine.map.config.worldHeight
        let halfW = min(mapW * 0.45, size.width * 0.5 * cameraScaleValue)
        let halfH = min(mapH * 0.45, size.height * 0.5 * cameraScaleValue)
        return CGPoint(
            x: max(halfW - 60, min(mapW - halfW + 60, pt.x)),
            y: max(halfH - 120, min(mapH - halfH + 80, pt.y))
        )
    }

    private func updateCameraWorldRect() {
        let w = size.width * cameraScaleValue
        let h = size.height * cameraScaleValue
        currentCameraWorldRect = CGRect(
            x: cameraNode.position.x - w * 0.5,
            y: cameraNode.position.y - h * 0.5,
            width: w,
            height: h
        )
    }

    func worldPoint(fromViewPoint viewPt: CGPoint) -> Vec2 {
        let scenePt = convertPoint(fromView: viewPt)
        return Vec2(scenePt)
    }

    // MARK: - Gesture Handlers (Invoked by BattlefieldContainerView)

    func handleSingleTap(atViewPoint pt: CGPoint) {
        let worldPos = worldPoint(fromViewPoint: pt)

        // If in explicit targeted command mode (Build / Attack-Move / Ability / Patrol / Rally), execute directly!
        if engine.commandMode != .normal {
            let hitEnt = hitTestEntity(at: worldPos, includeEnemies: true)
            let hitRes = hitTestResource(at: worldPos)
            engine.issueSmartCommand(at: worldPos, tappedEntityId: hitEnt?.id, tappedResourceId: hitRes?.id)
            ghostHoverPos = nil
            return
        }

        // Check if user tapped a friendly entity -> Select it!
        if let friendly = hitTestEntity(at: worldPos, includeEnemies: false) {
            engine.selectEntities([friendly.id])
            return
        }

        // Otherwise, if friendly units/buildings are selected, treat tap as Smart Command (Move / Attack / Harvest / Rally)!
        if !engine.selectedIds.isEmpty {
            let enemy = hitTestEntity(at: worldPos, includeEnemies: true)
            let res = hitTestResource(at: worldPos)
            engine.issueSmartCommand(at: worldPos, tappedEntityId: enemy?.id, tappedResourceId: res?.id)
        }
    }

    func handleDoubleTap(atViewPoint pt: CGPoint) {
        let worldPos = worldPoint(fromViewPoint: pt)
        guard let tapped = hitTestEntity(at: worldPos, includeEnemies: false), !tapped.spec.isBuilding else { return }
        // Select all visible friendly units of the same type inside current viewport!
        updateCameraWorldRect()
        let matching = engine.entities.filter {
            $0.team == .player && $0.kind == tapped.kind && $0.hp > 0 && currentCameraWorldRect.contains($0.position.cgPoint)
        }
        engine.selectEntities(Set(matching.map(\.id)))
    }

    func updateSelectionMarquee(startViewPt: CGPoint, currentViewPt: CGPoint) {
        let p0 = worldPoint(fromViewPoint: startViewPt)
        let p1 = worldPoint(fromViewPoint: currentViewPt)
        let rect = CGRect(
            x: min(p0.x, p1.x),
            y: min(p0.y, p1.y),
            width: abs(p1.x - p0.x),
            height: abs(p1.y - p0.y)
        )
        marqueeNode.path = CGPath(rect: rect, transform: nil)
        marqueeNode.isHidden = false
    }

    func finishSelectionMarquee(startViewPt: CGPoint, endViewPt: CGPoint) {
        marqueeNode.isHidden = true
        let p0 = worldPoint(fromViewPoint: startViewPt)
        let p1 = worldPoint(fromViewPoint: endViewPt)
        let rect = CGRect(
            x: min(p0.x, p1.x),
            y: min(p0.y, p1.y),
            width: max(8, abs(p1.x - p0.x)),
            height: max(8, abs(p1.y - p0.y))
        )

        let inside = engine.entities.filter {
            $0.team == .player && !$0.spec.isBuilding && $0.hp > 0 && rect.contains($0.position.cgPoint)
        }
        if inside.isEmpty {
            // Check buildings if no mobile units inside
            let bldgs = engine.entities.filter {
                $0.team == .player && $0.spec.isBuilding && $0.hp > 0 && rect.contains($0.position.cgPoint)
            }
            if !bldgs.isEmpty {
                engine.selectEntities(Set(bldgs.map(\.id)))
            }
            return
        }

        // Smart SC2 priority: if marquee captures combat units AND workers, select combat units only!
        let combat = inside.filter { !$0.spec.isWorker }
        if !combat.isEmpty {
            engine.selectEntities(Set(combat.map(\.id)))
        } else {
            engine.selectEntities(Set(inside.map(\.id)))
        }
    }

    func updateBuildGhostHover(atViewPoint pt: CGPoint?) {
        if let p = pt {
            ghostHoverPos = worldPoint(fromViewPoint: p)
        } else {
            ghostHoverPos = nil
        }
    }

    private func hitTestEntity(at worldPos: Vec2, includeEnemies: Bool) -> Entity? {
        var best: Entity?
        var bestDist: CGFloat = 46
        for e in engine.entities where e.hp > 0 {
            if !includeEnemies && e.team != .player { continue }
            if e.team == .enemy && !engine.isVisibleToPlayer(worldPos: e.position) { continue }
            let hitR = max(22, e.spec.radius + 10)
            let d = e.position.distance(to: worldPos)
            if d <= hitR && d < bestDist {
                bestDist = d
                best = e
            }
        }
        return best
    }

    private func hitTestResource(at worldPos: Vec2) -> ResourceNode? {
        for r in engine.resources where !r.isDepleted {
            if r.position.distance(to: worldPos) <= 38 {
                return r
            }
        }
        return nil
    }

    // MARK: - 60/120fps Frame Loop

    override func update(_ currentTime: TimeInterval) {
        if lastUpdateTime == 0 { lastUpdateTime = currentTime }
        let dt = min(0.05, max(0.0, currentTime - lastUpdateTime))
        lastUpdateTime = currentTime

        // Step RTS Simulation
        engine.step(rawDeltaTime: dt)

        // Sync Render Layers
        updateCameraWorldRect()
        syncResourcesAndWatchtowers()
        syncEntities()
        syncRememberedEnemyBuildingsAndRallyLines()
        syncProjectilesAndEffects()
        syncBuildGhostOverlay()

        auraRenderTimer += dt
        if auraRenderTimer >= 0.25 {
            auraRenderTimer = 0
            syncAuras()
        }

        fogRenderTimer += dt
        if fogRenderTimer >= 0.14 {
            fogRenderTimer = 0
            refreshFogTexture()
        }
    }

    private func syncResourcesAndWatchtowers() {
        for r in engine.resources {
            if let node = resourceNodes[r.id] {
                if r.isDepleted {
                    node.isHidden = true
                } else {
                    node.isHidden = false
                    let pct = CGFloat(r.remaining) / CGFloat(max(1, r.maxAmount))
                    node.alpha = r.type == .gasGeyser ? 1.0 : (0.45 + 0.55 * pct)
                }
            }
        }
        for wt in engine.watchtowers {
            if let node = watchtowerNodes[wt.id] {
                node.texture = RTSTextureFactory.shared.watchtowerTexture(owner: wt.owner)
            }
        }
    }

    private func syncAuras() {
        auraLayer.removeAllChildren()
        let showPower = {
            if case .buildPlacement(let k) = engine.commandMode, k.spec.faction == .conclave { return true }
            return engine.selectedIds.contains { id in
                guard let e = engine.entity(id: id) else { return false }
                return e.spec.powerRadius > 0
            }
        }()

        for e in engine.entities where !e.isUnderConstruction && e.hp > 0 {
            // Bio-Creep mats for Swarm buildings
            if e.spec.creepRadius > 0 {
                if e.team == .enemy && !engine.isVisibleToPlayer(worldPos: e.position) { continue }
                let creep = SKShapeNode(circleOfRadius: e.spec.creepRadius)
                creep.position = e.position.cgPoint
                creep.fillColor = UIColor(red: 0.42, green: 0.12, blue: 0.48, alpha: 0.22)
                creep.strokeColor = UIColor(red: 0.72, green: 0.24, blue: 0.84, alpha: 0.32)
                creep.lineWidth = 2.0
                auraLayer.addChild(creep)
            }

            // Conclave Pylon Power Field rings
            if showPower && e.team == .player && e.spec.powerRadius > 0 {
                let field = SKShapeNode(circleOfRadius: e.spec.powerRadius)
                field.position = e.position.cgPoint
                field.fillColor = UIColor(red: 0.16, green: 0.80, blue: 1.0, alpha: 0.11)
                field.strokeColor = UIColor(red: 0.30, green: 0.90, blue: 1.0, alpha: 0.55)
                field.lineWidth = 1.8
                auraLayer.addChild(field)
            }
        }
    }

    private func syncEntities() {
        var liveIds = Set<Int>()

        for e in engine.entities where e.hp > 0 {
            if e.team == .enemy && !engine.isVisibleToPlayer(worldPos: e.position) {
                continue
            }
            liveIds.insert(e.id)

            let bundle: EntitySpriteBundle
            if let existing = entityNodes[e.id] {
                bundle = existing
            } else {
                bundle = createEntityBundle(for: e)
                entityLayer.addChild(bundle.root)
                entityNodes[e.id] = bundle
            }

            // Refresh texture if sieged state changed
            if bundle.lastKind != e.kind || bundle.lastSieged != e.isSieged {
                bundle.sprite.texture = RTSTextureFactory.shared.texture(for: e.kind, team: e.team, sieged: e.isSieged)
                let dim = max(36, e.spec.radius * 2.55)
                bundle.sprite.size = CGSize(width: dim, height: dim)
                bundle.lastKind = e.kind
                bundle.lastSieged = e.isSieged
            }

            bundle.root.position = e.position.cgPoint
            bundle.root.zPosition = e.spec.isAir ? 35 : (e.spec.isBuilding ? 18 : 24)

            // Air units float above their shadow!
            let lift: CGFloat = e.spec.isAir ? 18 : 0
            bundle.sprite.position = CGPoint(x: 0, y: lift)
            bundle.shadow.position = CGPoint(x: 4, y: e.spec.isAir ? -16 : -5)

            if !e.spec.isBuilding {
                bundle.sprite.zRotation = e.facing
            } else {
                bundle.sprite.zRotation = 0
            }

            // Construction holographic tint & hit flash
            if e.isUnderConstruction {
                bundle.sprite.alpha = 0.45 + 0.55 * e.buildProgress
                bundle.sprite.color = UIColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 1)
                bundle.sprite.colorBlendFactor = 0.45
            } else if e.hitFlash > 0 {
                bundle.sprite.alpha = 1.0
                bundle.sprite.color = .white
                bundle.sprite.colorBlendFactor = 0.65
            } else if e.stimRemaining > 0 || e.frenzyRemaining > 0 {
                bundle.sprite.alpha = 1.0
                bundle.sprite.color = UIColor(red: 1.0, green: 0.35, blue: 0.35, alpha: 1)
                bundle.sprite.colorBlendFactor = 0.35
            } else if e.chronoRemaining > 0 {
                bundle.sprite.alpha = 1.0
                bundle.sprite.color = UIColor(red: 0.25, green: 0.90, blue: 1.0, alpha: 1)
                bundle.sprite.colorBlendFactor = 0.30
            } else {
                bundle.sprite.alpha = 1.0
                bundle.sprite.colorBlendFactor = 0.0
            }

            // Selection ring
            let isSelected = engine.selectedIds.contains(e.id)
            bundle.selectionRing.isHidden = !isSelected

            // HP & Shield Bars (show when selected, damaged, or constructing)
            let showBar = isSelected || e.hp < e.spec.maxHP || e.shield < e.spec.maxShield || e.isUnderConstruction
            bundle.hpBg.isHidden = !showBar
            bundle.hpFill.isHidden = !showBar
            bundle.shieldFill.isHidden = !(showBar && e.spec.maxShield > 0)

            if showBar {
                let barW = max(24, e.spec.radius * 1.9)
                let barY = e.spec.radius + lift + 7
                bundle.hpBg.position = CGPoint(x: -barW * 0.5, y: barY)

                let hpPct = max(0, min(1, e.hp / max(1, e.spec.maxHP)))
                bundle.hpFill.xScale = max(0.001, hpPct)
                bundle.hpFill.position = CGPoint(x: -barW * 0.5, y: barY)
                if e.team == .enemy {
                    bundle.hpFill.fillColor = UIColor(red: 1.0, green: 0.28, blue: 0.32, alpha: 1)
                } else {
                    bundle.hpFill.fillColor = hpPct > 0.55
                        ? UIColor(red: 0.22, green: 0.94, blue: 0.48, alpha: 1)
                        : (hpPct > 0.28 ? UIColor(red: 1.0, green: 0.80, blue: 0.20, alpha: 1) : UIColor(red: 1.0, green: 0.30, blue: 0.28, alpha: 1))
                }

                if e.spec.maxShield > 0 {
                    let shPct = max(0, min(1, e.shield / max(1, e.spec.maxShield)))
                    bundle.shieldFill.xScale = max(0.001, shPct)
                    bundle.shieldFill.position = CGPoint(x: -barW * 0.5, y: barY + 4.5)
                }
            }

            // Worker carrying glowing crystal/gas chunk
            if let cargo = e.cargoType, e.cargoAmount > 0 {
                bundle.cargoDot.isHidden = false
                bundle.cargoDot.position = CGPoint(x: cos(e.facing) * (e.spec.radius + 4), y: sin(e.facing) * (e.spec.radius + 4))
                bundle.cargoDot.fillColor = cargo == .gasGeyser
                    ? UIColor(red: 0.25, green: 0.98, blue: 0.50, alpha: 1)
                    : (cargo == .goldCrystals ? UIColor(red: 1.0, green: 0.84, blue: 0.22, alpha: 1) : UIColor(red: 0.24, green: 0.88, blue: 1.0, alpha: 1))
            } else {
                bundle.cargoDot.isHidden = true
            }

            // Unpowered warning indicator on Conclave buildings
            bundle.statusBadge.isHidden = e.isPowered || e.isUnderConstruction
        }

        // Remove sprites for hidden/dead entities
        for (id, bundle) in entityNodes where !liveIds.contains(id) {
            bundle.root.removeFromParent()
            entityNodes.removeValue(forKey: id)
        }
    }

    private func createEntityBundle(for e: Entity) -> EntitySpriteBundle {
        let b = EntitySpriteBundle()
        let r = e.spec.radius

        // Ground shadow ellipse
        b.shadow.path = CGPath(ellipseIn: CGRect(x: -r * 0.95, y: -r * 0.65, width: r * 1.9, height: r * 1.3), transform: nil)
        b.shadow.fillColor = UIColor(white: 0, alpha: e.spec.isAir ? 0.30 : 0.42)
        b.shadow.strokeColor = .clear
        b.root.addChild(b.shadow)

        // Selection ring
        b.selectionRing.path = CGPath(ellipseIn: CGRect(x: -(r + 5), y: -(r * 0.82 + 4), width: (r + 5) * 2, height: (r * 0.82 + 4) * 2), transform: nil)
        b.selectionRing.strokeColor = UIColor(red: 0.24, green: 1.0, blue: 0.58, alpha: 0.95)
        b.selectionRing.fillColor = UIColor(red: 0.20, green: 1.0, blue: 0.55, alpha: 0.14)
        b.selectionRing.lineWidth = 2.0
        b.selectionRing.isHidden = true
        b.root.addChild(b.selectionRing)

        b.root.addChild(b.sprite)

        // HP & Shield bar templates
        let barW = max(24, r * 1.9)
        b.hpBg.path = CGPath(rect: CGRect(x: 0, y: 0, width: barW, height: 3.8), transform: nil)
        b.hpBg.fillColor = UIColor(white: 0.05, alpha: 0.85)
        b.hpBg.strokeColor = UIColor(white: 1.0, alpha: 0.22)
        b.hpBg.lineWidth = 0.6
        b.root.addChild(b.hpBg)

        b.hpFill.path = CGPath(rect: CGRect(x: 0, y: 0, width: barW, height: 3.8), transform: nil)
        b.hpFill.strokeColor = .clear
        b.root.addChild(b.hpFill)

        b.shieldFill.path = CGPath(rect: CGRect(x: 0, y: 0, width: barW, height: 3.0), transform: nil)
        b.shieldFill.fillColor = UIColor(red: 0.24, green: 0.86, blue: 1.0, alpha: 1)
        b.shieldFill.strokeColor = .clear
        b.shieldFill.isHidden = true
        b.root.addChild(b.shieldFill)

        // Cargo indicator
        b.cargoDot.path = CGPath(ellipseIn: CGRect(x: -4.5, y: -4.5, width: 9, height: 9), transform: nil)
        b.cargoDot.strokeColor = .white
        b.cargoDot.lineWidth = 1.0
        b.cargoDot.isHidden = true
        b.root.addChild(b.cargoDot)

        // Unpowered warning circle
        b.statusBadge.path = CGPath(ellipseIn: CGRect(x: -8, y: -8, width: 16, height: 16), transform: nil)
        b.statusBadge.fillColor = UIColor(red: 1.0, green: 0.22, blue: 0.24, alpha: 0.9)
        b.statusBadge.strokeColor = .white
        b.statusBadge.lineWidth = 1.5
        b.statusBadge.position = CGPoint(x: 0, y: r + 18)
        b.statusBadge.isHidden = true
        b.root.addChild(b.statusBadge)

        return b
    }

    private func syncRememberedEnemyBuildingsAndRallyLines() {
        ghostLayer.removeAllChildren()

        // Fog-shroud ghost buildings
        for (_, mem) in engine.rememberedEnemyBuildings {
            if engine.isVisibleToPlayer(worldPos: mem.position) { continue }
            let s = SKSpriteNode(texture: RTSTextureFactory.shared.texture(for: mem.kind, team: .enemy))
            s.position = mem.position.cgPoint
            let dim = max(44, mem.kind.spec.radius * 2.55)
            s.size = CGSize(width: dim, height: dim)
            s.alpha = 0.42
            s.color = UIColor(red: 0.4, green: 0.5, blue: 0.7, alpha: 1)
            s.colorBlendFactor = 0.55
            ghostLayer.addChild(s)
        }

        // Rally lines for selected production buildings
        for id in engine.selectedIds {
            guard let e = engine.entity(id: id), e.team == .player, e.spec.isBuilding, let rally = e.rallyPoint else { continue }
            let path = CGMutablePath()
            path.move(to: e.position.cgPoint)
            path.addLine(to: rally.cgPoint)
            let line = SKShapeNode(path: path)
            line.strokeColor = UIColor(red: 0.28, green: 0.92, blue: 1.0, alpha: 0.65)
            line.lineWidth = 1.8
            ghostLayer.addChild(line)

            let flag = SKShapeNode(circleOfRadius: 6)
            flag.position = rally.cgPoint
            flag.fillColor = UIColor(red: 0.28, green: 0.92, blue: 1.0, alpha: 0.85)
            flag.strokeColor = .white
            flag.lineWidth = 1.2
            ghostLayer.addChild(flag)
        }
    }

    private func syncProjectilesAndEffects() {
        fxLayer.removeAllChildren()

        // Projectiles & Laser Beams
        for p in engine.projectiles {
            if !engine.isVisibleToPlayer(worldPos: p.position) && !engine.isVisibleToPlayer(worldPos: p.start) {
                continue
            }
            switch p.style {
            case .thermalLance, .voidBeam, .healBeam:
                let path = CGMutablePath()
                path.move(to: p.start.cgPoint)
                path.addLine(to: p.targetPos.cgPoint)
                let beam = SKShapeNode(path: path)
                if p.style == .thermalLance {
                    beam.strokeColor = UIColor(red: 1.0, green: 0.62, blue: 0.14, alpha: 0.95)
                    beam.lineWidth = 5.0
                } else if p.style == .voidBeam {
                    beam.strokeColor = UIColor(red: 0.30, green: 0.92, blue: 1.0, alpha: 0.95)
                    beam.lineWidth = 4.2
                } else {
                    beam.strokeColor = UIColor(red: 0.24, green: 1.0, blue: 0.56, alpha: 0.85)
                    beam.lineWidth = 3.2
                }
                beam.glowWidth = 3.5
                fxLayer.addChild(beam)

            default:
                let (color, rad): (UIColor, CGFloat)
                switch p.style {
                case .gaussBullet:     color = UIColor(red: 1.0, green: 0.90, blue: 0.45, alpha: 1); rad = 3.2
                case .heavyShell:      color = UIColor(red: 1.0, green: 0.62, blue: 0.20, alpha: 1); rad = 4.8
                case .siegeArtillery:  color = UIColor(red: 1.0, green: 0.45, blue: 0.12, alpha: 1); rad = 7.0
                case .missile:         color = UIColor(red: 1.0, green: 0.78, blue: 0.35, alpha: 1); rad = 4.4
                case .plasmaLaser:     color = UIColor(red: 0.26, green: 0.88, blue: 1.0, alpha: 1);  rad = 4.8
                case .acidSpit:        color = UIColor(red: 0.54, green: 1.0, blue: 0.28, alpha: 1);  rad = 4.2
                case .corrosiveMortar: color = UIColor(red: 0.65, green: 1.0, blue: 0.22, alpha: 1);  rad = 8.0
                case .psionicBolt:     color = UIColor(red: 0.32, green: 0.85, blue: 1.0, alpha: 1);  rad = 4.6
                case .carrierDrone:    color = UIColor(red: 1.0, green: 0.84, blue: 0.24, alpha: 1);  rad = 4.4
                case .yamatoBeam:      color = UIColor(red: 0.45, green: 0.95, blue: 1.0, alpha: 1);  rad = 10.5
                default:               color = .white; rad = 3.5
                }
                let orb = SKShapeNode(circleOfRadius: rad)
                orb.position = p.position.cgPoint
                orb.fillColor = color
                orb.strokeColor = .white
                orb.lineWidth = 1.0
                orb.glowWidth = rad * 0.6
                fxLayer.addChild(orb)
            }
        }

        // Visual Effects
        for fx in engine.effects {
            let t = CGFloat(min(1.0, fx.age / max(0.01, fx.duration)))
            switch fx.kind {
            case .explosion(let maxR, let hex):
                let curR = max(6, maxR * (0.28 + 0.75 * t))
                let ring = SKShapeNode(circleOfRadius: curR)
                ring.position = fx.position.cgPoint
                let col = uiColorFromHex(hex)
                ring.fillColor = col.withAlphaComponent((1.0 - t) * 0.42)
                ring.strokeColor = col.withAlphaComponent(1.0 - t)
                ring.lineWidth = 3.0 * (1.0 - t) + 1.0
                fxLayer.addChild(ring)

            case .pingMove(let hex):
                let r = 8 + 26 * t
                let ring = SKShapeNode(circleOfRadius: r)
                ring.position = fx.position.cgPoint
                ring.strokeColor = uiColorFromHex(hex).withAlphaComponent(1.0 - t)
                ring.fillColor = .clear
                ring.lineWidth = 2.4
                fxLayer.addChild(ring)

            case .pingAttack:
                let r = 28 * (1.0 - t * 0.55)
                let ring = SKShapeNode(circleOfRadius: r)
                ring.position = fx.position.cgPoint
                ring.strokeColor = UIColor(red: 1.0, green: 0.26, blue: 0.30, alpha: 1.0 - t)
                ring.fillColor = .clear
                ring.lineWidth = 2.6
                fxLayer.addChild(ring)

            case .scanRing(let maxR):
                let ring = SKShapeNode(circleOfRadius: maxR * (0.2 + 0.8 * t))
                ring.position = fx.position.cgPoint
                ring.strokeColor = UIColor(red: 0.26, green: 0.92, blue: 1.0, alpha: (1.0 - t) * 0.9)
                ring.fillColor = UIColor(red: 0.20, green: 0.86, blue: 1.0, alpha: (1.0 - t) * 0.14)
                ring.lineWidth = 3.0
                fxLayer.addChild(ring)

            case .blinkFlash:
                let ring = SKShapeNode(circleOfRadius: 10 + 28 * t)
                ring.position = fx.position.cgPoint
                ring.fillColor = UIColor(red: 0.35, green: 0.92, blue: 1.0, alpha: (1.0 - t) * 0.55)
                ring.strokeColor = .white.withAlphaComponent(1.0 - t)
                ring.lineWidth = 2.0
                fxLayer.addChild(ring)

            case .shieldBurst:
                let ring = SKShapeNode(circleOfRadius: 16 + 22 * t)
                ring.position = fx.position.cgPoint
                ring.fillColor = UIColor(red: 0.24, green: 0.85, blue: 1.0, alpha: (1.0 - t) * 0.35)
                ring.strokeColor = UIColor(red: 0.55, green: 0.96, blue: 1.0, alpha: 1.0 - t)
                ring.lineWidth = 2.5
                fxLayer.addChild(ring)

            case .floatingText(let text, let hex):
                let lbl = SKLabelNode(text: text)
                lbl.fontName = "Menlo-Bold"
                lbl.fontSize = 14
                lbl.fontColor = uiColorFromHex(hex).withAlphaComponent(1.0 - t * 0.85)
                lbl.position = CGPoint(x: fx.position.x, y: fx.position.y + t * 28)
                fxLayer.addChild(lbl)
            }
        }
    }

    private func syncBuildGhostOverlay() {
        guard case .buildPlacement(let kind) = engine.commandMode else {
            buildGhostNode.isHidden = true
            buildGhostCircle.isHidden = true
            return
        }
        let targetPos = ghostHoverPos ?? Vec2(cameraNode.position)
        let check = engine.isValidBuildLocation(kind, at: targetPos, team: .player)
        let r = kind.spec.radius

        buildGhostNode.isHidden = false
        buildGhostNode.position = check.snappedPos.cgPoint
        buildGhostNode.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2), transform: nil)
        let col = check.valid ? UIColor(red: 0.24, green: 1.0, blue: 0.56, alpha: 1) : UIColor(red: 1.0, green: 0.28, blue: 0.30, alpha: 1)
        buildGhostNode.fillColor = col.withAlphaComponent(0.28)
        buildGhostNode.strokeColor = col

        let auraR = max(kind.spec.powerRadius, kind.spec.creepRadius, kind.spec.attackRange)
        if auraR > 0 {
            buildGhostCircle.isHidden = false
            buildGhostCircle.position = check.snappedPos.cgPoint
            buildGhostCircle.path = CGPath(ellipseIn: CGRect(x: -auraR, y: -auraR, width: auraR * 2, height: auraR * 2), transform: nil)
            buildGhostCircle.strokeColor = col.withAlphaComponent(0.55)
            buildGhostCircle.fillColor = col.withAlphaComponent(0.06)
        } else {
            buildGhostCircle.isHidden = true
        }
    }

    // MARK: - Smooth Bilinear Fog of War Texture

    private func refreshFogTexture() {
        let cols = engine.map.config.cols
        let rows = engine.map.config.rows
        var rgba = [UInt8](repeating: 0, count: cols * rows * 4)

        // SpriteKit SKTexture(data:size:) reads bottom-to-top rows directly matching row 0 at y = 0!
        for r in 0..<rows {
            let rowBase = r * cols
            for c in 0..<cols {
                let state = engine.fogGrid[rowBase + c]
                let pIdx = (rowBase + c) * 4
                rgba[pIdx] = 5
                rgba[pIdx + 1] = 8
                rgba[pIdx + 2] = 15
                switch state {
                case 0:  rgba[pIdx + 3] = 232 // Unexplored dark cosmic shroud
                case 1:  rgba[pIdx + 3] = 132 // Explored terrain memory shroud
                default: rgba[pIdx + 3] = 0   // Active live vision
                }
            }
        }

        let data = Data(rgba)
        let tex = SKTexture(data: data, size: CGSize(width: cols, height: rows), flipped: false)
        tex.filteringMode = .linear
        fogSprite.texture = tex
    }

    private func uiColorFromHex(_ hex: UInt32) -> UIColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }
}
