import SwiftUI

struct PostGameSummaryView: View {
    let summary: MatchSummary
    let onRematch: () -> Void
    let onNextMission: (() -> Void)?
    let onReturnMenu: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.78).ignoresSafeArea()

            VStack(spacing: 14) {
                // Header Banner
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary.didWin ? L10n.t("VICTORY", "战场凯旋") : L10n.t("DEFEAT", "防线失守"))
                            .font(.system(size: 28, weight: .black, design: .monospaced))
                            .foregroundColor(summary.didWin ? SFTheme.gasGreen : SFTheme.dangerRed)
                        Text("\(summary.mapName) · \(SFTheme.formatTime(summary.elapsedTime)) · \(summary.playerFaction.displayName) vs \(summary.enemyFaction.displayName)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(SFTheme.textMuted)
                    }
                    Spacer()

                    if summary.campaignMissionId != nil {
                        HStack(spacing: 4) {
                            ForEach(1...3, id: \.self) { star in
                                Image(systemName: star <= summary.starsEarned ? "star.fill" : "star")
                                    .font(.system(size: 22))
                                    .foregroundColor(star <= summary.starsEarned ? SFTheme.supplyGold : SFTheme.textMuted.opacity(0.4))
                            }
                        }
                    }
                }

                // Core Metrics Row
                HStack(spacing: 10) {
                    statTile(L10n.t("APM", "操作速度 APM"), "\(summary.apm)", SFTheme.crystalBlue)
                    statTile(L10n.t("CRYSTALS MINED", "晶体总开采"), "\(summary.playerEconomy.totalCrystalsMined)", SFTheme.crystalBlue)
                    statTile(L10n.t("GAS HARVESTED", "瓦斯总采集"), "\(summary.playerEconomy.totalGasMined)", SFTheme.gasGreen)
                    statTile(L10n.t("UNITS TRAINED", "生产单位"), "\(summary.playerEconomy.unitsTrained)", SFTheme.supplyGold)
                    statTile(L10n.t("ENEMIES DESTROYED", "歼敌战果"), "\(summary.playerEconomy.enemiesDestroyed)", SFTheme.dangerRed)
                }

                // Army Value Timeline Graph (Player vs AI)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("ARMY VALUE TIMELINE", "战力曲线对比"))
                            .font(.system(size: 11, weight: .heavy, design: .monospaced))
                            .foregroundColor(SFTheme.textMuted)
                        Spacer()
                        HStack(spacing: 12) {
                            legendDot(summary.playerFaction.accentColor, L10n.t("You", "我方"))
                            legendDot(SFTheme.dangerRed, L10n.t("Opponent AI", "敌方 AI"))
                        }
                    }
                    armyGraph
                        .frame(height: 112)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.32)))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.10), lineWidth: 1))

                // Action Buttons
                HStack(spacing: 12) {
                    Button(action: onReturnMenu) {
                        Text(L10n.t("Command Menu", "返回指挥大厅"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)

                    Button(action: onRematch) {
                        Text(L10n.t("Play Again", "再来一局"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(RoundedRectangle(cornerRadius: 8).fill(SFTheme.supplyGold))
                    }
                    .buttonStyle(.plain)

                    if summary.didWin, let next = onNextMission {
                        Button(action: next) {
                            Text(L10n.t("Next Mission →", "下一关战役 →"))
                                .font(.system(size: 13, weight: .black))
                                .foregroundColor(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(RoundedRectangle(cornerRadius: 8).fill(SFTheme.gasGreen))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(22)
            .frame(maxWidth: 680)
            .scifiPanel(border: (summary.didWin ? SFTheme.gasGreen : SFTheme.dangerRed).opacity(0.75), radius: 14)
        }
    }

    private func statTile(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .black, design: .monospaced))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(SFTheme.textMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.32), lineWidth: 1))
    }

    private func legendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundColor(SFTheme.textMuted)
        }
    }

    private var armyGraph: some View {
        Canvas { ctx, size in
            let pts = summary.telemetry
            guard pts.count >= 2 else { return }
            let maxVal = max(250, pts.map { max($0.playerArmyValue, $0.enemyArmyValue) }.max() ?? 250)

            // Horizontal gridlines
            for step in 1...3 {
                let y = size.height * CGFloat(step) / 4.0
                var grid = Path()
                grid.move(to: CGPoint(x: 0, y: y))
                grid.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(grid, with: .color(.white.opacity(0.08)), lineWidth: 1)
            }

            func makePath(_ extractor: (TelemetryPoint) -> Int) -> Path {
                var path = Path()
                for (i, p) in pts.enumerated() {
                    let x = size.width * CGFloat(i) / CGFloat(max(1, pts.count - 1))
                    let y = size.height - (CGFloat(extractor(p)) / CGFloat(maxVal)) * (size.height - 8) - 4
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
                return path
            }

            ctx.stroke(makePath(\.enemyArmyValue), with: .color(SFTheme.dangerRed), lineWidth: 2.2)
            ctx.stroke(makePath(\.playerArmyValue), with: .color(summary.playerFaction.accentColor), lineWidth: 2.6)
        }
    }
}
