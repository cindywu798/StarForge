import Foundation
import SwiftUI

final class ProgressStore: ObservableObject {
    static let shared = ProgressStore()

    @Published var language: AppLanguage {
        didSet {
            L10n.language = language
            UserDefaults.standard.set(language.rawValue, forKey: "starforge.language")
        }
    }

    @Published var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: "starforge.sound") }
    }

    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: "starforge.haptics") }
    }

    @Published var defaultBoxSelectMode: Bool {
        didSet { UserDefaults.standard.set(defaultBoxSelectMode, forKey: "starforge.boxSelect") }
    }

    @Published var missionStars: [Int: Int] = [:] // missionId -> 1..3
    @Published var skirmishWins: Int = 0
    @Published var skirmishPlayed: Int = 0

    private init() {
        let savedLang = UserDefaults.standard.string(forKey: "starforge.language")
        let initialLang = savedLang.flatMap(AppLanguage.init(rawValue:)) ?? L10n.language
        self.language = initialLang
        L10n.language = initialLang

        self.soundEnabled = UserDefaults.standard.object(forKey: "starforge.sound") as? Bool ?? true
        self.hapticsEnabled = UserDefaults.standard.object(forKey: "starforge.haptics") as? Bool ?? true
        self.defaultBoxSelectMode = UserDefaults.standard.object(forKey: "starforge.boxSelect") as? Bool ?? true

        if let data = UserDefaults.standard.data(forKey: "starforge.missionStars"),
           let decoded = try? JSONDecoder().decode([Int: Int].self, from: data) {
            self.missionStars = decoded
        }
        self.skirmishWins = UserDefaults.standard.integer(forKey: "starforge.skirmishWins")
        self.skirmishPlayed = UserDefaults.standard.integer(forKey: "starforge.skirmishPlayed")
    }

    func recordCampaignWin(missionId: Int, stars: Int) {
        let prev = missionStars[missionId] ?? 0
        if stars > prev {
            missionStars[missionId] = stars
            if let encoded = try? JSONEncoder().encode(missionStars) {
                UserDefaults.standard.set(encoded, forKey: "starforge.missionStars")
            }
        }
    }

    func recordSkirmishResult(didWin: Bool) {
        skirmishPlayed += 1
        if didWin { skirmishWins += 1 }
        UserDefaults.standard.set(skirmishPlayed, forKey: "starforge.skirmishPlayed")
        UserDefaults.standard.set(skirmishWins, forKey: "starforge.skirmishWins")
    }

    func isMissionUnlocked(_ missionId: Int) -> Bool {
        if missionId <= 1 { return true }
        return (missionStars[missionId - 1] ?? 0) > 0
    }

    var totalStars: Int {
        missionStars.values.reduce(0, +)
    }
}
