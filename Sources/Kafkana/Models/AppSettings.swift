import Foundation

@MainActor
class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var bootstrapServers: String {
        didSet { UserDefaults.standard.set(bootstrapServers, forKey: "bootstrapServers") }
    }
    @Published var maxMessages: Int {
        didSet { UserDefaults.standard.set(maxMessages, forKey: "maxMessages") }
    }
    @Published var defaultFormat: MessageFormat {
        didSet { UserDefaults.standard.set(defaultFormat.rawValue, forKey: "defaultFormat") }
    }
    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }

    private init() {
        self.bootstrapServers = UserDefaults.standard.string(forKey: "bootstrapServers") ?? "localhost:9092"
        let rawMax = UserDefaults.standard.integer(forKey: "maxMessages")
        self.maxMessages = rawMax <= 0 ? 100 : min(max(rawMax, 1), 10000)
        let formatRaw = UserDefaults.standard.string(forKey: "defaultFormat") ?? ""
        self.defaultFormat = MessageFormat(rawValue: formatRaw) ?? .text
        let langRaw = UserDefaults.standard.string(forKey: "language") ?? ""
        self.language = AppLanguage(rawValue: langRaw) ?? .russian
    }
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case russian = "ru"
    case english = "en"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .russian: return "Русский"
        case .english: return "English"
        }
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
