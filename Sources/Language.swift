import Foundation

enum Language: String, CaseIterable {
    case english = "en"
    case chinese = "zh-Hans"

    static let preference = "MiniDeskLanguage"

    static func resolve(saved: String?, preferred: [String]) -> Language {
        if let saved, let choice = Language(rawValue: saved) { return choice }
        for candidate in preferred {
            switch candidate.split(separator: "-").first {
            case "zh": return .chinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    static var current: Language {
        resolve(saved: UserDefaults.standard.string(forKey: preference),
                preferred: Locale.preferredLanguages)
    }

    var guide: String { self == .english ? "Guide.en" : "Guide.zh-CN" }

    static let dictionaries: [Language: [String: String]] = {
        guard let root = Bundle.main.resourceURL else { return [:] }
        var result: [Language: [String: String]] = [:]
        for lang in Language.allCases {
            let path = root.appendingPathComponent(lang.rawValue + ".lproj/Localizable.strings")
            guard let data = try? Data(contentsOf: path),
                  let strings = try? PropertyListSerialization.propertyList(
                    from: data, options: [], format: nil) as? [String: String] else { continue }
            result[lang] = strings
        }
        return result
    }()

    func string(_ key: String) -> String {
        Self.dictionaries[self]?[key] ?? Self.dictionaries[.english]?[key] ?? key
    }
}

func tr(_ key: String) -> String { Language.current.string(key) }
