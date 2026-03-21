import Foundation

/// App-level localization based on AppSettings.shared.language.
/// All UI strings go through this enum so language switching works at runtime.
@MainActor
enum L10n {
    private static var lang: AppLanguage { AppSettings.shared.language }

    // MARK: - General
    static var close: String { lang == .english ? "Close" : "Закрыть" }
    static var cancel: String { lang == .english ? "Cancel" : "Отмена" }
    static var retry: String { lang == .english ? "Retry" : "Повторить" }
    static var search: String { lang == .english ? "Search" : "Поиск" }
    static var send: String { lang == .english ? "Send" : "Отправить" }
    static var loading: String { lang == .english ? "Loading…" : "Загрузка…" }
    static var success: String { lang == .english ? "Success" : "Успешно" }

    // MARK: - Topics
    static var topics: String { lang == .english ? "Topics" : "Топики" }
    static var refreshTopics: String { lang == .english ? "Refresh topic list" : "Обновить список топиков" }
    static var noTopics: String { lang == .english ? "No topics" : "Нет топиков" }
    static func topicsCount(_ n: Int) -> String { lang == .english ? "\(n) topics" : "\(n) топиков" }
    static var selectTopic: String { lang == .english ? "Select a topic" : "Выберите топик" }

    // MARK: - Messages
    static var open: String { lang == .english ? "Open" : "Открыть" }
    static var openSelectedMessage: String { lang == .english ? "Open selected message" : "Открыть выбранное сообщение" }
    static var reloadMessages: String { lang == .english ? "Reload messages" : "Перезагрузить сообщения" }
    static var sendMessageToTopic: String { lang == .english ? "Send message to topic" : "Отправить сообщение в топик" }
    static func messagesCount(_ n: Int) -> String { lang == .english ? "\(n) messages" : "\(n) сообщений" }
    static func pageOf(_ current: Int, _ total: Int) -> String {
        lang == .english ? "Page \(current) of \(total)" : "Стр. \(current) из \(total)"
    }
    static var view: String { lang == .english ? "View" : "Просмотреть" }
    static var resend: String { lang == .english ? "Resend" : "Переотправить" }

    // MARK: - Table columns
    static var columnMessage: String { lang == .english ? "Message" : "Сообщение" }

    // MARK: - Message Detail
    static var messageDetails: String { lang == .english ? "Message details" : "Детали сообщения" }
    static var format: String { lang == .english ? "Format" : "Формат" }
    static var topicLabel: String { lang == .english ? "Topic:" : "Топик:" }
    static var partitionLabel: String { lang == .english ? "Partition:" : "Партиция:" }
    static var keyLabel: String { lang == .english ? "Key:" : "Ключ:" }

    // MARK: - Send Message
    static var sendMessage: String { lang == .english ? "Send message" : "Отправить сообщение" }
    static var optional: String { lang == .english ? "Optional" : "Опционально" }
    static var messageRequired: String { lang == .english ? "Message *" : "Сообщение *" }
    static var sending: String { lang == .english ? "Sending…" : "Отправка…" }
    static var sent: String { lang == .english ? "Sent!" : "Отправлено!" }

    // MARK: - Settings
    static var settings: String { lang == .english ? "Settings" : "Настройки" }
    static var settingsEllipsis: String { lang == .english ? "Settings…" : "Настройки…" }
    static var connectionTab: String { lang == .english ? "Connection" : "Подключение" }
    static var displayTab: String { lang == .english ? "Display" : "Отображение" }
    static var interfaceTab: String { lang == .english ? "Interface" : "Интерфейс" }
    static var bootstrapServers: String { lang == .english ? "Bootstrap servers:" : "Bootstrap серверы:" }
    static var bootstrapHint: String {
        lang == .english ? "Comma-separated: broker1:9092,broker2:9092" : "Через запятую: broker1:9092,broker2:9092"
    }
    static var bootstrapError: String {
        lang == .english ? "Format: host or host:port (e.g. localhost:9092)" : "Формат: host или host:port (например localhost:9092)"
    }
    static var maxMessages: String { lang == .english ? "Max messages (1–10000):" : "Макс. сообщений (1–10000):" }
    static var maxMessagesError: String { lang == .english ? "Enter a number from 1 to 10000" : "Введите число от 1 до 10000" }
    static var testConnection: String { lang == .english ? "Test connection" : "Проверить соединение" }
    static var defaultFormat: String { lang == .english ? "Default format:" : "Формат по умолчанию:" }
    static var interfaceLanguage: String { lang == .english ? "Interface language:" : "Язык интерфейса:" }

    // MARK: - About
    static var aboutKafkana: String { lang == .english ? "About Kafkana" : "О программе Kafkana" }
    static var version: String { lang == .english ? "Version 1.0.0" : "Версия 1.0.0" }
    static var aboutDescription: String {
        lang == .english
            ? "A tool for browsing and sending\nApache Kafka messages"
            : "Инструмент для просмотра и отправки\nсообщений Apache Kafka"
    }
    static var author: String { lang == .english ? "Author: Ivan Mezentsev" : "Автор: Ivan Mezentsev" }
    static var builtWith: String {
        lang == .english ? "Built with SwiftUI for macOS" : "Переписано на SwiftUI для macOS"
    }
}
