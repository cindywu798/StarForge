import UIKit

@MainActor
final class HapticsManager {
    static let shared = HapticsManager()

    private let lightGen = UIImpactFeedbackGenerator(style: .light)
    private let medGen = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGen = UIImpactFeedbackGenerator(style: .heavy)
    private let notifGen = UINotificationFeedbackGenerator()

    private init() {
        lightGen.prepare()
        medGen.prepare()
    }

    func play(_ event: RTSHapticEvent) {
        guard ProgressStore.shared.hapticsEnabled else { return }
        switch event {
        case .light:
            lightGen.impactOccurred(intensity: 0.7)
        case .medium:
            medGen.impactOccurred(intensity: 0.85)
        case .heavy:
            heavyGen.impactOccurred(intensity: 1.0)
        case .warning:
            notifGen.notificationOccurred(.warning)
        case .success:
            notifGen.notificationOccurred(.success)
        }
    }
}
