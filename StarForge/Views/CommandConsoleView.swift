import SwiftUI

struct CommandConsoleView: View {
    @ObservedObject var engine: RTSGameEngine
    let scene: BattlefieldScene
    let isCompact: Bool

    private var selectedEntities: [Entity] {
        engine.entities.filter { engine.selectedIds.contains($0.id) && $0.team == .player && $0.hp > 0 }
    }

    var body: some View {
        let _ = engine.hudRevision
        let consoleHeight: CGFloat = isCompact ? 132 : 168

        HStack(spacing: isCompact ? 6 : 10) {
            // LEFT WING: Interactive Minimap + Quick Tactical Pills
            HStack(spacing: 6) {
                MinimapView(
                    engine: engine,
                    scene: scene,
                    width: isCompact ? 132 : 186,
                    height: isCompact ? 116 : 148
                )

                VStack(spacing: 4) {
                    quickPill(
                        icon: engine.boxSelectToolActive ? "rectangle.dashed" : "hand.draw.fill",
                        label: engine.boxSelectToolActive ? L10n.t("BOX", "框选") : L10n.t("PAN", "拖屏"),
                        accent: engine.boxSelectToolActive ? SFTheme.gasGreen : SFTheme.supplyGold,
                        active: true
                    ) {
                        engine.boxSelectToolActive.toggle()
                        HapticsManager.shared.play(.light)
                    }
                    quickPill(icon: "shield.lefthalf.filled", label: L10n.t("ARMY", "全军"), accent: SFTheme.crystalBlue, active: false) {
                        engine.selectAllArmy()
                    }
                    quickPill(icon: "wrench.fill", label: L10n.t("WORK", "农民"), accent: SFTheme.supplyGold, active: false) {
                        engine.selectIdleWorker()
                    }
                    quickPill(icon: "house.fill", label: L10n.t("BASE", "基地"), accent: engine.playerFaction.accentColor, active: false) {
                        engine.focusHomeBase()
                    }
                }
                .frame(width: isCompact ? 50 : 58)
            }
            .padding(isCompact ? 6 : 8)
            .scifiPanel()

            // CENTER BRIDGE: Control Groups + Selection Inspector / Production Queue
            VStack(spacing: 5) {
                controlGroupBar
                selectionInspector
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(isCompact ? 6 : 8)
            .scifiPanel()
            .frame(maxWidth: .infinity)

            // RIGHT WING: Classic 3x3 Command Card
            commandCardGrid
                .padding(isCompact ? 6 : 8)
                .scifiPanel(border: engine.commandMode != .normal ? SFTheme.supplyGold.opacity(0.85) : SFTheme.borderCyan.opacity(0.45))
                .frame(width: isCompact ? 206 : 262)
        }
        .frame(height: consoleHeight)
        .padding(.horizontal, isCompact ? 8 : 14)
        .padding(.bottom, isCompact ? 4 : 8)
    }

    // MARK: - Quick Side Pill

    private func quickPill(icon: String, label: String, accent: Color, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Image(systemName: icon)
                    .font(.system(size: isCompact ? 11 : 13, weight: .bold))
                Text(label)
                    .font(.system(size: isCompact ? 8 : 9, weight: .bold, design: .monospaced))
            }
            .foregroundColor(active ? .black : accent)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(active ? accent : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(accent.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Control Groups (1..4)

    private var controlGroupBar: some View {
        HStack(spacing: 5) {
            Text(L10n.t("SQUADS", "编队"))
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundColor(SFTheme.textMuted)

            ForEach(1...4, id: \.self) { group in
                let count = (engine.controlGroups[group] ?? []).filter { engine.entity(id: $0)?.hp ?? 0 > 0 }.count
                HStack(spacing: 3) {
                    Text("\(group)")
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(count > 0 ? SFTheme.crystalBlue : SFTheme.textMuted)
                    if count > 0 {
                        Text("(\(count))")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                    }
                }
                .padding(.horizontal, isCompact ? 6 : 9)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(count > 0 ? SFTheme.crystalBlue.opacity(0.18) : Color.white.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(count > 0 ? SFTheme.crystalBlue.opacity(0.65) : Color.white.opacity(0.12), lineWidth: 1)
                )
                .onTapGesture(count: 2) {
                    engine.recallControlGroup(group, focusCamera: true)
                }
                .onTapGesture(count: 1) {
                    if count > 0 {
                        engine.recallControlGroup(group, focusCamera: false)
                    } else if !engine.selectedIds.isEmpty {
                        engine.bindControlGroup(group)
                    }
                }
                .onLongPressGesture(minimumDuration: 0.35) {
                    engine.bindControlGroup(group)
                }
            }

            Spacer()

            if !isCompact {
                Text(L10n.t("Hold # to bind", "长按编队绑定"))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(SFTheme.textMuted.opacity(0.8))
            }
        }
    }

    // MARK: - Selection Inspector

    @ViewBuilder
    private var selectionInspector: some View {
        let sel = selectedEntities
        if sel.isEmpty {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: engine.playerFaction.iconName)
                        .foregroundColor(engine.playerFaction.accentColor)
                    Text(engine.playerFaction.displayName)
                        .font(.system(size: isCompact ? 12 : 14, weight: .bold))
                        .foregroundColor(SFTheme.textPrimary)
                }
                Text(L10n.t("Tap a unit/building or drag a green box to select forces. Pinch to zoom, 2-finger drag to pan.",
                            "点击单位或拖动绿色选框来框选部队；双指缩放与平移视野，点击小地图快速切屏。"))
                    .font(.system(size: isCompact ? 10 : 11))
                    .foregroundColor(SFTheme.textMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.horizontal, 8)
        } else if sel.count == 1, let ent = sel.first {
            singleEntityInspector(ent)
        } else {
            multiSelectionGrid(sel)
        }
    }

    private func singleEntityInspector(_ ent: Entity) -> some View {
        let spec = ent.spec
        let econ = engine.playerEcon
        return HStack(spacing: 10) {
            // Emblem & HP/Shield Bars
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(engine.playerFaction.accentColor.opacity(0.16))
                        .frame(width: isCompact ? 46 : 58, height: isCompact ? 46 : 58)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(engine.playerFaction.accentColor.opacity(0.75), lineWidth: 1.5)
                        )
                    Image(systemName: SFTheme.iconName(for: ent.kind))
                        .font(.system(size: isCompact ? 20 : 25, weight: .bold))
                        .foregroundColor(engine.playerFaction.accentColor)
                }

                // HP bar
                VStack(spacing: 2) {
                    if spec.maxShield > 0 {
                        progressBar(value: ent.shield / max(1, spec.maxShield), color: SFTheme.crystalBlue)
                    }
                    progressBar(value: ent.hp / max(1, spec.maxHP), color: SFTheme.gasGreen)
                }
                .frame(width: isCompact ? 48 : 60)
            }

            // Stats & Production Queue
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(spec.displayName)
                        .font(.system(size: isCompact ? 12 : 14, weight: .bold))
                        .foregroundColor(SFTheme.textPrimary)
                        .lineLimit(1)

                    if ent.isSieged {
                        badge(L10n.t("SIEGED", "攻城中"), color: SFTheme.supplyGold)
                    }
                    if !ent.isPowered && !ent.isUnderConstruction {
                        badge(L10n.t("NO POWER", "断电"), color: SFTheme.dangerRed)
                    }
                    if ent.chronoRemaining > 0 {
                        badge("CHRONO", color: SFTheme.crystalBlue)
                    }
                }

                HStack(spacing: 10) {
                    Text("HP \(Int(ceil(ent.hp)))/\(Int(spec.maxHP))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(SFTheme.gasGreen)
                    if spec.maxShield > 0 {
                        Text("SH \(Int(ceil(ent.shield)))/\(Int(spec.maxShield))")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(SFTheme.crystalBlue)
                    }
                    if ent.effectiveDamage > 0 {
                        Text("ATK \(Int(ent.effectiveDamage))+\(econ.weaponLevel)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(SFTheme.supplyGold)
                    }
                    Text("ARM \(Int(spec.armor))+\(econ.armorLevel)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(SFTheme.textMuted)
                }

                if ent.isUnderConstruction {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Constructing \(Int(ent.buildProgress * 100))%", "建造中 \(Int(ent.buildProgress * 100))%"))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(SFTheme.crystalBlue)
                        progressBar(value: ent.buildProgress, color: SFTheme.crystalBlue, height: 6)
                    }
                } else if !ent.productionQueue.isEmpty {
                    let first = ent.productionQueue[0]
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(L10n.t("Training: \(first.payload.title)", "正在生产：\(first.payload.title)"))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(SFTheme.crystalBlue)
                                .lineLimit(1)
                            Spacer()
                            Text("\(Int(min(1, first.progress / max(0.1, first.totalTime)) * 100))%")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        progressBar(value: CGFloat(first.progress / max(0.1, first.totalTime)), color: SFTheme.crystalBlue, height: 5)
                        HStack(spacing: 4) {
                            ForEach(Array(ent.productionQueue.enumerated()), id: \.element.id) { idx, item in
                                Button {
                                    engine.cancelProduction(buildingId: ent.id, itemIndex: idx)
                                } label: {
                                    HStack(spacing: 2) {
                                        Text("\(idx + 1)")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.14)))
                                }
                                .buttonStyle(.plain)
                            }
                            Text(L10n.t("Tap to cancel", "点此取消"))
                                .font(.system(size: 9))
                                .foregroundColor(SFTheme.textMuted)
                        }
                    }
                } else {
                    Text(spec.roleText)
                        .font(.system(size: isCompact ? 9 : 11))
                        .foregroundColor(SFTheme.textMuted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func multiSelectionGrid(_ sel: [Entity]) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: isCompact ? 5 : 7)
        return ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(sel.prefix(14)) { ent in
                    Button {
                        engine.selectEntities([ent.id])
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: SFTheme.iconName(for: ent.kind))
                                .font(.system(size: isCompact ? 12 : 14, weight: .bold))
                                .foregroundColor(engine.playerFaction.accentColor)
                            progressBar(value: ent.hp / max(1, ent.spec.maxHP), color: SFTheme.gasGreen, height: 3)
                        }
                        .padding(4)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.07)))
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(SFTheme.gasGreen.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func progressBar(value: CGFloat, color: Color, height: CGFloat = 4) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.12))
                RoundedRectangle(cornerRadius: 2)
                    .fill(color)
                    .frame(width: geo.size.width * max(0, min(1, value)))
            }
        }
        .frame(height: height)
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .heavy, design: .monospaced))
            .foregroundColor(.black)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(color))
    }

    // MARK: - Classic 3x3 Command Card

    private struct CardSlot: Identifiable {
        let id: Int
        let title: String
        let icon: String
        let hotkey: String
        let costCrystals: Int
        let costGas: Int
        let accent: Color
        let isActive: Bool
        let isDisabled: Bool
        let badgeText: String?
        let action: () -> Void
    }

    private var commandCardGrid: some View {
        let slots = buildCommandSlots()
        let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 3)
        return LazyVGrid(columns: cols, spacing: 5) {
            ForEach(0..<9, id: \.self) { i in
                if i < slots.count {
                    let s = slots[i]
                    Button(action: s.action) {
                        ZStack(alignment: .topTrailing) {
                            VStack(spacing: 1.5) {
                                Image(systemName: s.icon)
                                    .font(.system(size: isCompact ? 13 : 16, weight: .bold))
                                    .foregroundColor(s.isDisabled ? SFTheme.textMuted.opacity(0.45) : (s.isActive ? .black : s.accent))
                                Text(s.title)
                                    .font(.system(size: isCompact ? 8 : 9.5, weight: .bold))
                                    .foregroundColor(s.isDisabled ? SFTheme.textMuted.opacity(0.5) : (s.isActive ? .black : .white))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)

                                if s.costCrystals > 0 || s.costGas > 0 {
                                    HStack(spacing: 3) {
                                        if s.costCrystals > 0 {
                                            Text("\(s.costCrystals)")
                                                .foregroundColor(SFTheme.crystalBlue)
                                        }
                                        if s.costGas > 0 {
                                            Text("\(s.costGas)")
                                                .foregroundColor(SFTheme.gasGreen)
                                        }
                                    }
                                    .font(.system(size: isCompact ? 7.5 : 8.5, weight: .bold, design: .monospaced))
                                } else if let b = s.badgeText {
                                    Text(b)
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .foregroundColor(s.isActive ? .black : SFTheme.supplyGold)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: isCompact ? 36 : 46)
                            .padding(.horizontal, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(s.isActive ? s.accent : Color.white.opacity(s.isDisabled ? 0.03 : 0.08))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(s.isActive ? .white : s.accent.opacity(s.isDisabled ? 0.15 : 0.50), lineWidth: 1.1)
                            )

                            if !s.hotkey.isEmpty {
                                Text(s.hotkey)
                                    .font(.system(size: 7.5, weight: .heavy, design: .monospaced))
                                    .foregroundColor(s.isActive ? .black.opacity(0.7) : SFTheme.textMuted)
                                    .padding(.trailing, 3)
                                    .padding(.top, 2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(s.isDisabled)
                } else {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.white.opacity(0.02))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.05), lineWidth: 1))
                        .frame(height: isCompact ? 36 : 46)
                }
            }
        }
    }

    private func buildCommandSlots() -> [CardSlot] {
        let sel = selectedEntities
        let faction = engine.playerFaction
        var slots: [CardSlot] = []
        var nextId = 0

        func addSlot(title: String, icon: String, hotkey: String = "", c: Int = 0, g: Int = 0, accent: Color = SFTheme.crystalBlue, active: Bool = false, disabled: Bool = false, badge: String? = nil, action: @escaping () -> Void) {
            slots.append(CardSlot(id: nextId, title: title, icon: icon, hotkey: hotkey, costCrystals: c, costGas: g, accent: accent, isActive: active, isDisabled: disabled, badgeText: badge, action: action))
            nextId += 1
        }

        // Sub-pages for Worker Building Construction
        if engine.commandPage == .buildBasic {
            let basicKinds: [UnitKind] = [faction.supplyKind, faction.refineryKind, faction.tier1ProdKind, faction.upgradeBuildingKind, faction.baseKind]
            for bk in basicKinds {
                let sp = bk.spec
                let check = engine.canBuild(bk, team: .player)
                addSlot(
                    title: sp.displayName,
                    icon: SFTheme.iconName(for: bk),
                    hotkey: sp.hotkey,
                    c: sp.costCrystals, g: sp.costGas,
                    accent: faction.accentColor,
                    active: engine.commandMode == .buildPlacement(bk),
                    disabled: !check.ok
                ) {
                    engine.commandMode = .buildPlacement(bk)
                }
            }
            addSlot(title: L10n.t("Back", "返回"), icon: "arrow.uturn.backward", hotkey: "ESC", accent: SFTheme.textMuted) {
                engine.commandPage = .main
                engine.commandMode = .normal
            }
            return slots
        }

        if engine.commandPage == .buildAdvanced {
            var advKinds: [UnitKind] = [faction.tier2ProdKind]
            if faction.tier3ProdKind != faction.tier2ProdKind { advKinds.append(faction.tier3ProdKind) }
            advKinds.append(faction.turretKind)
            for bk in advKinds {
                let sp = bk.spec
                let check = engine.canBuild(bk, team: .player)
                addSlot(
                    title: sp.displayName,
                    icon: SFTheme.iconName(for: bk),
                    hotkey: sp.hotkey,
                    c: sp.costCrystals, g: sp.costGas,
                    accent: SFTheme.supplyGold,
                    active: engine.commandMode == .buildPlacement(bk),
                    disabled: !check.ok
                ) {
                    engine.commandMode = .buildPlacement(bk)
                }
            }
            addSlot(title: L10n.t("Back", "返回"), icon: "arrow.uturn.backward", hotkey: "ESC", accent: SFTheme.textMuted) {
                engine.commandPage = .main
                engine.commandMode = .normal
            }
            return slots
        }

        guard let primary = sel.first else { return [] }

        // Selected Building Commands
        if primary.spec.isBuilding {
            if primary.isUnderConstruction {
                return slots
            }
            // Trainable Units
            for uk in primary.spec.trainableUnits {
                let sp = uk.spec
                let econ = engine.playerEcon
                let canAfford = econ.crystals >= sp.costCrystals && econ.gas >= sp.costGas && primary.isPowered
                addSlot(
                    title: sp.displayName,
                    icon: SFTheme.iconName(for: uk),
                    hotkey: sp.hotkey,
                    c: sp.costCrystals, g: sp.costGas,
                    accent: faction.accentColor,
                    disabled: !canAfford
                ) {
                    _ = engine.enqueueUnit(uk, team: .player, preferredBuildingId: primary.id)
                }
            }

            // Upgrade Lab Research
            if primary.kind == faction.upgradeBuildingKind {
                let wLvl = engine.playerEcon.weaponLevel
                if wLvl < 3 {
                    let next = wLvl + 1
                    let cc = UpgradeKind.weapons.costCrystals(nextLevel: next)
                    let cg = UpgradeKind.weapons.costGas(nextLevel: next)
                    let ok = engine.playerEcon.crystals >= cc && engine.playerEcon.gas >= cg && primary.productionQueue.isEmpty && primary.isPowered
                    addSlot(title: L10n.t("Weapons +\(next)", "武器 +\(next)"), icon: "burst.fill", hotkey: "W", c: cc, g: cg, accent: SFTheme.supplyGold, disabled: !ok) {
                        _ = engine.enqueueUpgrade(.weapons, team: .player)
                    }
                }
                let aLvl = engine.playerEcon.armorLevel
                if aLvl < 3 {
                    let next = aLvl + 1
                    let cc = UpgradeKind.armor.costCrystals(nextLevel: next)
                    let cg = UpgradeKind.armor.costGas(nextLevel: next)
                    let ok = engine.playerEcon.crystals >= cc && engine.playerEcon.gas >= cg && primary.productionQueue.isEmpty && primary.isPowered
                    addSlot(title: L10n.t("Armor +\(next)", "护甲 +\(next)"), icon: "shield.fill", hotkey: "A", c: cc, g: cg, accent: SFTheme.crystalBlue, disabled: !ok) {
                        _ = engine.enqueueUpgrade(.armor, team: .player)
                    }
                }
            }

            // Building Special Abilities (Orbital Scan / Chrono Surge)
            for ab in primary.spec.abilities {
                let cd = primary.abilityCooldown
                addSlot(
                    title: ab.title,
                    icon: ab.iconName,
                    hotkey: ab.hotkey,
                    accent: SFTheme.supplyGold,
                    active: engine.commandMode == .abilityTarget(ab),
                    disabled: cd > 0,
                    badge: cd > 0 ? "\(Int(ceil(cd)))s" : nil
                ) {
                    engine.triggerAbility(ab)
                }
            }

            // Rally point for production buildings
            if !primary.spec.trainableUnits.isEmpty {
                addSlot(title: L10n.t("Rally", "集结点"), icon: "flag.fill", hotkey: "R", accent: SFTheme.gasGreen, active: engine.commandMode == .rallyPoint) {
                    engine.commandMode = (engine.commandMode == .rallyPoint) ? .normal : .rallyPoint
                }
            }
            return slots
        }

        // Selected Mobile Units Commands
        addSlot(title: L10n.t("A-Move", "攻击移动"), icon: "scope", hotkey: "A", accent: SFTheme.dangerRed, active: engine.commandMode == .attackMove) {
            engine.commandMode = (engine.commandMode == .attackMove) ? .normal : .attackMove
        }
        addSlot(title: L10n.t("Hold", "原地防守"), icon: "hand.raised.fill", hotkey: "H", accent: SFTheme.supplyGold) {
            engine.issueHoldPositionSelected()
        }
        addSlot(title: L10n.t("Stop", "停止"), icon: "stop.fill", hotkey: "S", accent: SFTheme.textMuted) {
            engine.issueStopSelected()
        }
        addSlot(title: L10n.t("Patrol", "巡逻"), icon: "arrow.triangle.2.circlepath", hotkey: "P", accent: SFTheme.gasGreen, active: engine.commandMode == .patrol) {
            engine.commandMode = (engine.commandMode == .patrol) ? .normal : .patrol
        }

        // If any worker is selected, show Build Basic & Build Tech!
        if sel.contains(where: { $0.spec.isWorker }) {
            addSlot(title: L10n.t("Build Base", "基础建筑"), icon: "hammer.fill", hotkey: "B", accent: faction.accentColor) {
                engine.commandPage = .buildBasic
            }
            addSlot(title: L10n.t("Build Tech", "科技建筑"), icon: "cpu.fill", hotkey: "V", accent: SFTheme.supplyGold) {
                engine.commandPage = .buildAdvanced
            }
        }

        // Collect unique active abilities from selected combat units
        var shownAbilities = Set<AbilityKind>()
        for ent in sel {
            for ab in ent.spec.abilities where !shownAbilities.contains(ab) {
                shownAbilities.insert(ab)
                let minCd = sel.filter { $0.spec.abilities.contains(ab) }.map(\.abilityCooldown).min() ?? 0
                addSlot(
                    title: ab.title,
                    icon: ab.iconName,
                    hotkey: ab.hotkey,
                    accent: SFTheme.supplyGold,
                    active: engine.commandMode == .abilityTarget(ab) || (ab == .toggleSiegeMode && ent.isSieged),
                    disabled: minCd > 0,
                    badge: minCd > 0 ? "\(Int(ceil(minCd)))s" : nil
                ) {
                    engine.triggerAbility(ab)
                }
            }
        }

        return slots
    }
}
