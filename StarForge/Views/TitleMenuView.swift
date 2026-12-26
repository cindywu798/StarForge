import SwiftUI

enum MenuTab: String, CaseIterable, Identifiable {
    case campaign
    case skirmish
    case codex
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .campaign: return L10n.t("Campaign", "星域战役")
        case .skirmish: return L10n.t("Skirmish", "遭遇战")
        case .codex:    return L10n.t("Codex", "兵种图鉴")
        case .settings: return L10n.t("Settings", "设置")
        }
    }

    var icon: String {
        switch self {
        case .campaign: return "star.circle.fill"
        case .skirmish: return "bolt.shield.fill"
        case .codex:    return "book.closed.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct TitleMenuView: View {
    @ObservedObject var store = ProgressStore.shared
    @State private var selectedTab: MenuTab = .skirmish
    @State private var skirmishSetup = SkirmishSetup()
    @State private var codexFaction: Faction = .vanguard

    let onStartSkirmish: (SkirmishSetup) -> Void
    let onStartMission: (CampaignMission) -> Void

    var body: some View {
        ZStack {
            cosmicBackground.ignoresSafeArea()

            HStack(spacing: 0) {
                // LEFT COMMAND SIDEBAR
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 22, weight: .black))
                                .foregroundColor(SFTheme.crystalBlue)
                            Text("STARFORGE")
                                .font(.system(size: 22, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                        }
                        Text(L10n.t("SECTOR COMMAND RTS", "星际铸造 · 实时战略"))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(SFTheme.crystalBlue.opacity(0.9))
                    }
                    .padding(.bottom, 8)

                    ForEach(MenuTab.allCases) { tab in
                        Button {
                            selectedTab = tab
                            HapticsManager.shared.play(.light)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 15, weight: .bold))
                                    .frame(width: 22)
                                Text(tab.title)
                                    .font(.system(size: 14, weight: .bold))
                                Spacer()
                            }
                            .foregroundColor(selectedTab == tab ? .black : SFTheme.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 9)
                                    .fill(selectedTab == tab ? SFTheme.crystalBlue : Color.white.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(selectedTab == tab ? .white : Color.white.opacity(0.10), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    // Commander Stats Card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "star.fill").foregroundColor(SFTheme.supplyGold)
                            Text("\(store.totalStars) / \(MapCatalog.campaignMissions.count * 3)")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                            Spacer()
                            Text(L10n.t("Campaign", "战役星数"))
                                .font(.system(size: 10))
                                .foregroundColor(SFTheme.textMuted)
                        }
                        HStack {
                            Image(systemName: "trophy.fill").foregroundColor(SFTheme.gasGreen)
                            Text("\(store.skirmishWins) W / \(store.skirmishPlayed) G")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                            Spacer()
                            Text(L10n.t("Skirmish", "遭遇战绩"))
                                .font(.system(size: 10))
                                .foregroundColor(SFTheme.textMuted)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.32)))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.10), lineWidth: 1))
                }
                .padding(18)
                .frame(width: 230)
                .background(SFTheme.panelBg.opacity(0.95))
                .overlay(Rectangle().fill(SFTheme.borderCyan.opacity(0.28)).frame(width: 1), alignment: .trailing)

                // MAIN WORKSPACE
                ScrollView {
                    Group {
                        switch selectedTab {
                        case .campaign: campaignContent
                        case .skirmish: skirmishContent
                        case .codex:    codexContent
                        case .settings: settingsContent
                        }
                    }
                    .padding(22)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .statusBarHidden(true)
    }

    // MARK: - Animated Cosmic Backdrop

    private var cosmicBackground: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.09),
                    Color(red: 0.06, green: 0.09, blue: 0.16),
                    Color(red: 0.04, green: 0.04, blue: 0.08)
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [SFTheme.crystalBlue.opacity(0.16), .clear],
                center: .topTrailing, startRadius: 20, endRadius: 520
            )
            RadialGradient(
                colors: [Color.purple.opacity(0.14), .clear],
                center: .bottomLeading, startRadius: 10, endRadius: 460
            )
        }
    }

    // MARK: - Campaign Tab

    private var campaignContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("GALACTIC CAMPAIGN (5 MISSIONS)", "星域战役（5 大战术关卡）"))
                .font(.system(size: 18, weight: .black, design: .monospaced))
                .foregroundColor(SFTheme.crystalBlue)

            ForEach(MapCatalog.campaignMissions) { m in
                let stars = store.missionStars[m.id] ?? 0
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(m.title)
                                .font(.system(size: 16, weight: .black))
                                .foregroundColor(.white)
                            Text(m.playerFaction.displayName)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(m.playerFaction.accentColor))
                            Text("vs \(m.enemyFaction.displayName) (\(m.difficulty.displayName))")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(SFTheme.textMuted)
                        }
                        Text(m.briefing)
                            .font(.system(size: 12.5))
                            .foregroundColor(SFTheme.textMuted)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 8) {
                        HStack(spacing: 3) {
                            ForEach(1...3, id: \.self) { s in
                                Image(systemName: s <= stars ? "star.fill" : "star")
                                    .font(.system(size: 13))
                                    .foregroundColor(s <= stars ? SFTheme.supplyGold : SFTheme.textMuted.opacity(0.35))
                            }
                        }

                        Button {
                            HapticsManager.shared.play(.medium)
                            onStartMission(m)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "play.fill")
                                Text(L10n.t("DEPLOY", "开始出击"))
                            }
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundColor(.black)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 7).fill(SFTheme.crystalBlue))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .scifiPanel(border: m.playerFaction.accentColor.opacity(0.45), radius: 11)
            }
        }
    }

    // MARK: - Skirmish Lobby Tab

    private var skirmishContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("1v1 CUSTOM SKIRMISH", "1v1 自定义遭遇战"))
                        .font(.system(size: 18, weight: .black, design: .monospaced))
                        .foregroundColor(SFTheme.crystalBlue)
                    Text(L10n.t("Command any of 3 asymmetric factions across 4 tactical arenas.", "任选三大非对称阵营，在 4 张经典竞技地图与多难度 AI 展开全面对决。"))
                        .font(.system(size: 12.5))
                        .foregroundColor(SFTheme.textMuted)
                }
                Spacer()
                Button {
                    HapticsManager.shared.play(.heavy)
                    onStartSkirmish(skirmishSetup)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "flame.fill")
                        Text(L10n.t("LAUNCH BATTLE", "立即开战"))
                    }
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 9).fill(SFTheme.gasGreen))
                    .shadow(color: SFTheme.gasGreen.opacity(0.45), radius: 10)
                }
                .buttonStyle(.plain)
            }

            // Pick Your Faction
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("YOUR FACTION", "选择你的阵营"))
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundColor(SFTheme.supplyGold)

                HStack(spacing: 10) {
                    ForEach(Faction.allCases) { f in
                        let selected = skirmishSetup.playerFaction == f
                        Button {
                            skirmishSetup.playerFaction = f
                            HapticsManager.shared.play(.light)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: f.iconName)
                                        .font(.system(size: 18, weight: .bold))
                                        .foregroundColor(f.accentColor)
                                    Text(f.displayName)
                                        .font(.system(size: 14, weight: .black))
                                        .foregroundColor(.white)
                                    Spacer()
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(f.accentColor)
                                    }
                                }
                                Text(f.subtitle)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(f.accentColor.opacity(0.95))
                                Text(f.signatureTrait)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(SFTheme.textMuted)
                                    .lineLimit(2)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .scifiPanel(border: selected ? f.accentColor : Color.white.opacity(0.12), radius: 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // Opponent Faction + AI Difficulty
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("OPPONENT AI FACTION", "敌方 AI 阵营"))
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(SFTheme.dangerRed)
                    HStack(spacing: 8) {
                        ForEach(Faction.allCases) { f in
                            let sel = skirmishSetup.enemyFaction == f
                            Button {
                                skirmishSetup.enemyFaction = f
                            } label: {
                                Text(f.displayName)
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(sel ? .black : .white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(sel ? SFTheme.dangerRed : Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
                .scifiPanel(radius: 10)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("AI DIFFICULTY", "AI 难度"))
                        .font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .foregroundColor(SFTheme.supplyGold)
                    HStack(spacing: 6) {
                        ForEach(AIDifficulty.allCases) { d in
                            let sel = skirmishSetup.difficulty == d
                            Button {
                                skirmishSetup.difficulty = d
                            } label: {
                                Text(d.displayName)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundColor(sel ? .black : .white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 7).fill(sel ? SFTheme.supplyGold : Color.white.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(12)
                .scifiPanel(radius: 10)
            }

            // Map Selection
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.t("BATTLEFIELD ARENA", "选择战场地图"))
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundColor(SFTheme.crystalBlue)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(MapCatalog.skirmishMaps) { m in
                        let sel = skirmishSetup.mapId == m.id
                        Button {
                            skirmishSetup.mapId = m.id
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(m.displayName)
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text("\(m.cols)×\(m.rows)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(SFTheme.crystalBlue)
                                }
                                Text(m.descriptionText)
                                    .font(.system(size: 11))
                                    .foregroundColor(SFTheme.textMuted)
                                    .lineLimit(2)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .scifiPanel(border: sel ? SFTheme.crystalBlue : Color.white.opacity(0.12), radius: 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Codex / Tech Tree Encyclopedia Tab

    private var codexContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.t("FACTION CODEX & TECH TREE", "三大阵营兵种与建筑图鉴"))
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .foregroundColor(SFTheme.crystalBlue)
                Spacer()
                HStack(spacing: 6) {
                    ForEach(Faction.allCases) { f in
                        Button {
                            codexFaction = f
                        } label: {
                            Text(f.displayName)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(codexFaction == f ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(codexFaction == f ? f.accentColor : Color.white.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Text(codexFaction.signatureTrait)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(codexFaction.accentColor)

            Text(L10n.t("COMBAT & WORKER UNITS", "作战与工兵单位"))
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(SFTheme.supplyGold)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(codexFaction.allUnits) { uk in
                    codexCard(uk)
                }
            }

            Text(L10n.t("STRUCTURES & TECH TREE", "基地建筑与科技树"))
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .foregroundColor(SFTheme.crystalBlue)
                .padding(.top, 4)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(codexFaction.allBuildings) { bk in
                    codexCard(bk)
                }
            }
        }
    }

    private func codexCard(_ kind: UnitKind) -> some View {
        let s = kind.spec
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: SFTheme.iconName(for: kind))
                    .foregroundColor(s.faction.accentColor)
                Text(s.displayName)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                HStack(spacing: 6) {
                    if s.costCrystals > 0 {
                        Text("\(s.costCrystals)C").foregroundColor(SFTheme.crystalBlue)
                    }
                    if s.costGas > 0 {
                        Text("\(s.costGas)G").foregroundColor(SFTheme.gasGreen)
                    }
                    if s.supplyCost > 0 {
                        Text("\(s.supplyCost)S").foregroundColor(SFTheme.supplyGold)
                    }
                }
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            }
            Text(s.roleText)
                .font(.system(size: 11))
                .foregroundColor(SFTheme.textMuted)
            HStack(spacing: 10) {
                Text("HP \(Int(s.maxHP))")
                    .foregroundColor(SFTheme.gasGreen)
                if s.maxShield > 0 {
                    Text("SH \(Int(s.maxShield))")
                        .foregroundColor(SFTheme.crystalBlue)
                }
                if s.attackDamage > 0 {
                    Text("ATK \(Int(s.attackDamage))")
                        .foregroundColor(SFTheme.supplyGold)
                }
                Text("ARM \(Int(s.armor))")
                    .foregroundColor(SFTheme.textMuted)
                if s.isAir {
                    Text("AIR").foregroundColor(.cyan)
                }
            }
            .font(.system(size: 10, weight: .bold, design: .monospaced))
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .scifiPanel(border: s.faction.accentColor.opacity(0.32), radius: 9)
    }

    // MARK: - Settings Tab

    private var settingsContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("COMMAND SETTINGS", "指挥官设置"))
                .font(.system(size: 18, weight: .black, design: .monospaced))
                .foregroundColor(SFTheme.crystalBlue)

            VStack(spacing: 14) {
                HStack {
                    Text(L10n.t("Interface Language", "界面语言"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Picker("", selection: $store.language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 220)
                }

                Toggle(isOn: $store.soundEnabled) {
                    Text(L10n.t("Sci-Fi Synthesized Sound Effects", "科幻实时合成音效"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                }
                .tint(SFTheme.crystalBlue)

                Toggle(isOn: $store.hapticsEnabled) {
                    Text(L10n.t("Tactile Haptics", "触控震动反馈"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                }
                .tint(SFTheme.crystalBlue)

                Toggle(isOn: $store.defaultBoxSelectMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Default 1-Finger Drag = Box Select", "单指拖动默认开启绿色框选模式"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                        Text(L10n.t("Turn off to pan camera with 1 finger (2-finger pan always works).", "关闭后单指拖动平移地图，双指平移与缩放始终生效。"))
                            .font(.system(size: 11))
                            .foregroundColor(SFTheme.textMuted)
                    }
                }
                .tint(SFTheme.gasGreen)
            }
            .padding(18)
            .scifiPanel(radius: 12)
        }
    }
}
