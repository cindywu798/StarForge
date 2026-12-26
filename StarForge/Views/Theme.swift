import SwiftUI

enum SFTheme {
    static let bgDeep = Color(red: 0.04, green: 0.06, blue: 0.10)
    static let panelBg = Color(red: 0.08, green: 0.11, blue: 0.17)
    static let panelElevated = Color(red: 0.12, green: 0.16, blue: 0.24)
    static let borderCyan = Color(red: 0.20, green: 0.78, blue: 1.00)
    static let crystalBlue = Color(red: 0.24, green: 0.86, blue: 1.00)
    static let gasGreen = Color(red: 0.28, green: 0.95, blue: 0.56)
    static let supplyGold = Color(red: 1.00, green: 0.80, blue: 0.28)
    static let dangerRed = Color(red: 1.00, green: 0.30, blue: 0.34)
    static let textPrimary = Color(red: 0.94, green: 0.97, blue: 1.00)
    static let textMuted = Color(red: 0.58, green: 0.67, blue: 0.78)

    static func iconName(for kind: UnitKind) -> String {
        let s = kind.spec
        if s.isBase { return "building.columns.fill" }
        if s.isRefinery { return "flame.circle.fill" }
        if s.isWorker { return "wrench.and.screwdriver.fill" }
        if s.supplyProvided > 0 { return s.faction == .conclave ? "diamond.fill" : "shippingbox.fill" }
        if s.isHealer { return "cross.case.fill" }
        if s.isBuilding && s.attackDamage > 0 { return "scope" }
        if s.isBuilding && s.trainableUnits.isEmpty { return "gearshape.2.fill" }
        if s.isBuilding { return "square.grid.2x2.fill" }
        if s.isAir { return "airplane" }
        if kind == .vSiegeTank || kind == .cColossus || kind == .sBehemoth { return "shield.lefthalf.filled" }
        if s.attackRange > 100 { return "bolt.horizontal.fill" }
        return "figure.fencing"
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let m = total / 60
        let s = total % 60
        return String(format: "%02d:%02d", m, s)
    }
}

struct SciFiPanelModifier: ViewModifier {
    var borderColor: Color = SFTheme.borderCyan.opacity(0.42)
    var cornerRadius: CGFloat = 10

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(
                        LinearGradient(
                            colors: [SFTheme.panelElevated.opacity(0.95), SFTheme.panelBg.opacity(0.97)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(borderColor, lineWidth: 1.2)
            )
            .shadow(color: Color.black.opacity(0.45), radius: 8, y: 3)
    }
}

extension View {
    func scifiPanel(border: Color = SFTheme.borderCyan.opacity(0.42), radius: CGFloat = 10) -> some View {
        modifier(SciFiPanelModifier(borderColor: border, cornerRadius: radius))
    }
}
