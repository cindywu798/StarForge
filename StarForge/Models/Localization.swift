import Foundation

enum AppLanguage: String, CaseIterable, Codable, Identifiable {
    case zh = "zh"
    case en = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .zh: return "简体中文"
        case .en: return "English"
        }
    }
}

final class L10n {
    static var language: AppLanguage = {
        if let saved = UserDefaults.standard.string(forKey: "starforge.language"),
           let lang = AppLanguage(rawValue: saved) {
            return lang
        }
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.lowercased().hasPrefix("zh") ? .zh : .en
    }()

    static func t(_ en: String, _ zh: String) -> String {
        language == .zh ? zh : en
    }
}
