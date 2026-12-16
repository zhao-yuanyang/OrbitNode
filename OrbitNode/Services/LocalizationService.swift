import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system = "system"
    case zhHans = "zh-Hans"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return L10n.tr("language.system")
        case .zhHans: return "简体中文"
        case .english: return "English"
        }
    }

    /// 返回当前生效的语言代码（"zh-Hans" 或 "en"）
    var resolvedCode: String {
        switch self {
        case .zhHans: return "zh-Hans"
        case .english: return "en"
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh") ? "zh-Hans" : "en"
        }
    }

    var effectiveLocale: Locale {
        Locale(identifier: resolvedCode)
    }
}

enum L10n {
    static let storageKey = "com.orbitnode.appLanguage"

    static var currentLanguage: AppLanguage {
        get {
            guard let raw = UserDefaults.standard.string(forKey: storageKey),
                  let lang = AppLanguage(rawValue: raw) else {
                return .system
            }
            return lang
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: storageKey)
        }
    }

    static var isEnglish: Bool {
        currentLanguage.resolvedCode == "en"
    }

    static func bundle(for languageCode: String, baseBundle: Bundle = .main) -> Bundle {
        if let path = baseBundle.path(forResource: languageCode, ofType: "lproj"),
           let localizedBundle = Bundle(path: path) {
            return localizedBundle
        }
        return baseBundle
    }

    static func tr(_ key: String) -> String {
        let code = currentLanguage.resolvedCode
        let targetBundle = bundle(for: code)
        return targetBundle.localizedString(forKey: key, value: key, table: "Localizable")
    }

    static func tr(_ key: String, _ args: CVarArg...) -> String {
        let format = tr(key)
        return String(format: format, locale: currentLanguage.effectiveLocale, arguments: args)
    }
}

@MainActor
final class LanguageManager: ObservableObject {
    @Published var language: AppLanguage {
        didSet {
            L10n.currentLanguage = language
        }
    }

    init() {
        self.language = L10n.currentLanguage
    }

    var effectiveLocale: Locale {
        language.effectiveLocale
    }
}
