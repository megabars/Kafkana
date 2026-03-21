import Foundation

struct KafkaMessage: Identifiable, Hashable {
    let id: UUID = UUID()
    let topic: String
    let partition: Int32
    let offset: Int64
    let timestamp: Date?
    let key: String?
    let value: String
    let headers: [(name: String, value: String)]

    private static let timestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    var formattedTimestamp: String {
        guard let ts = timestamp else { return "—" }
        return Self.timestampFormatter.string(from: ts)
    }

    var truncatedValue: String {
        value.count > 120 ? String(value.prefix(120)) + "…" : value
    }

    var truncatedKey: String? {
        guard let k = key, !k.isEmpty else { return nil }
        return k.count > 40 ? String(k.prefix(40)) + "…" : k
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: KafkaMessage, rhs: KafkaMessage) -> Bool {
        lhs.id == rhs.id
    }
}

enum MessageFormat: String, CaseIterable, Identifiable {
    case text = "TEXT"
    case json = "JSON"
    case xml = "XML"

    var id: String { rawValue }

    var displayName: String { rawValue }
}
