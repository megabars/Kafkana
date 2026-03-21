import Foundation
import SwiftUI

@MainActor
class AppState: ObservableObject {
    @Published var topics: [String] = []
    @Published var selectedTopic: String? = nil
    @Published var messages: [KafkaMessage] = []

    @Published var isLoadingTopics = false
    @Published var isLoadingMessages = false
    @Published var topicsError: String? = nil
    @Published var messagesError: String? = nil

    @Published var activeSheet: ActiveSheet? = nil
    @Published var messageForResend: KafkaMessage? = nil

    enum ActiveSheet: Identifiable {
        case settings
        case about
        case messageDetail(KafkaMessage)
        case sendMessage

        var id: String {
            switch self {
            case .settings: return "settings"
            case .about: return "about"
            case .messageDetail(let msg): return "detail-\(msg.id)"
            case .sendMessage: return "sendMessage"
            }
        }
    }

    // Pagination
    @Published var currentPage = 0
    let pageSize = 30

    var totalPages: Int {
        max(1, Int(ceil(Double(messages.count) / Double(pageSize))))
    }

    var currentPageMessages: [KafkaMessage] {
        let start = currentPage * pageSize
        let end = min(start + pageSize, messages.count)
        guard start < messages.count else { return [] }
        return Array(messages[start..<end])
    }

    private let kafkaService = KafkaService()
    private var fetchTask: Task<Void, Never>? = nil
    private var hasLoadedInitialTopics = false

    // MARK: - Topics

    func loadTopics(force: Bool = false) {
        guard !isLoadingTopics else { return }
        if hasLoadedInitialTopics && !force { return }
        hasLoadedInitialTopics = true
        isLoadingTopics = true
        topicsError = nil

        Task {
            let servers = AppSettings.shared.bootstrapServers
            do {
                let result = try await kafkaService.listTopics(bootstrapServers: servers)
                self.topics = result
                self.isLoadingTopics = false
            } catch {
                self.topicsError = error.localizedDescription
                self.isLoadingTopics = false
            }
        }
    }

    // MARK: - Messages

    func loadMessages(for topic: String) {
        fetchTask?.cancel()
        messages = []
        messagesError = nil
        currentPage = 0
        isLoadingMessages = true

        fetchTask = Task {
            let servers = AppSettings.shared.bootstrapServers
            let max = AppSettings.shared.maxMessages
            do {
                let result = try await kafkaService.fetchMessages(
                    topic: topic,
                    bootstrapServers: servers,
                    maxMessages: max
                )
                guard !Task.isCancelled else { return }
                self.messages = result
                self.isLoadingMessages = false
            } catch {
                guard !Task.isCancelled else { return }
                self.messagesError = error.localizedDescription
                self.isLoadingMessages = false
            }
        }
    }

    func reloadMessages() {
        guard let topic = selectedTopic else { return }
        loadMessages(for: topic)
    }

    // MARK: - Message sending

    func sendMessage(
        topic: String,
        key: String?,
        value: String,
        headers: [(name: String, value: String)]
    ) async throws {
        let servers = AppSettings.shared.bootstrapServers
        try await kafkaService.sendMessage(
            topic: topic,
            bootstrapServers: servers,
            key: key,
            value: value,
            headers: headers
        )
    }

    // MARK: - Connection test

    func testConnection(bootstrapServers: String) async throws {
        try await kafkaService.testConnection(bootstrapServers: bootstrapServers)
    }

    // MARK: - Pagination

    func nextPage() {
        if currentPage < totalPages - 1 {
            currentPage += 1
        }
    }

    func prevPage() {
        if currentPage > 0 {
            currentPage -= 1
        }
    }
}
