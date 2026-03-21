import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var bootstrapServersInput = ""
    @State private var maxMessagesInput = ""
    @State private var isTestingConnection = false
    @State private var testResult: TestResult? = nil

    enum TestResult {
        case success
        case failure(String)
    }

    var isValidServers: Bool {
        let servers = bootstrapServersInput.trimmingCharacters(in: .whitespaces)
        guard !servers.isEmpty else { return false }
        return servers.components(separatedBy: ",").allSatisfy { entry in
            let part = entry.trimmingCharacters(in: .whitespaces)
            let components = part.components(separatedBy: ":")
            guard components.count == 2 else { return false }
            let host = components[0].trimmingCharacters(in: .whitespaces)
            let portStr = components[1].trimmingCharacters(in: .whitespaces)
            guard !host.isEmpty, let port = Int(portStr), (1...65535).contains(port) else { return false }
            return true
        }
    }

    var isValidMaxMessages: Bool {
        if let val = Int(maxMessagesInput), (1...10000).contains(val) { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            // Заголовок
            HStack {
                Text("Настройки")
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            TabView {
                connectionTab
                    .tabItem { Label("Подключение", systemImage: "network") }

                displayTab
                    .tabItem { Label("Отображение", systemImage: "eye") }

                interfaceTab
                    .tabItem { Label("Интерфейс", systemImage: "globe") }
            }

            Divider()

            HStack {
                Spacer()
                Button("Закрыть") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 480, height: 370)
        .onAppear {
            bootstrapServersInput = settings.bootstrapServers
            maxMessagesInput = "\(settings.maxMessages)"
        }
    }

    // MARK: - Connection Tab

    var connectionTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Bootstrap серверы
            VStack(alignment: .leading, spacing: 4) {
                Text("Bootstrap серверы:")
                    .font(.callout)
                    .foregroundColor(.secondary)
                TextField("localhost:9092", text: $bootstrapServersInput)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: bootstrapServersInput) { _, _ in
                        testResult = nil
                        saveIfValid()
                    }
                Text("Через запятую: broker1:9092,broker2:9092")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if !isValidServers && !bootstrapServersInput.isEmpty {
                    Text("Формат: host:port (например localhost:9092)")
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }

            // Макс. сообщений
            VStack(alignment: .leading, spacing: 4) {
                Text("Макс. сообщений (1–10000):")
                    .font(.callout)
                    .foregroundColor(.secondary)
                TextField("100", text: $maxMessagesInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                    .onChange(of: maxMessagesInput) { _, _ in saveIfValid() }
                if !isValidMaxMessages && !maxMessagesInput.isEmpty {
                    Text("Введите число от 1 до 10000")
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }

            // Проверка соединения
            HStack(spacing: 12) {
                Button(action: testConnection) {
                    if isTestingConnection {
                        ProgressView().scaleEffect(0.7)
                    }
                    Text("Проверить соединение")
                }
                .disabled(!isValidServers || isTestingConnection)

                if let result = testResult {
                    switch result {
                    case .success:
                        Label("Успешно", systemImage: "checkmark.circle.fill")
                            .foregroundColor(.green)
                    case .failure(let msg):
                        Label(msg, systemImage: "xmark.circle.fill")
                            .foregroundColor(.red)
                            .lineLimit(2)
                    }
                }
            }

            Spacer()
        }
        .padding(20)
    }

    // MARK: - Display Tab

    var displayTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Формат по умолчанию:")
                .font(.callout)
                .foregroundColor(.secondary)
            Picker("", selection: $settings.defaultFormat) {
                ForEach(MessageFormat.allCases) { fmt in
                    Text(fmt.displayName).tag(fmt)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
            Spacer()
        }
        .padding(20)
    }

    // MARK: - Interface Tab

    var interfaceTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Язык интерфейса:")
                .font(.callout)
                .foregroundColor(.secondary)
            Picker("", selection: $settings.language) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
            Text("Изменение языка требует перезапуска приложения.")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(20)
    }

    // MARK: - Actions

    private func saveIfValid() {
        if isValidServers {
            settings.bootstrapServers = bootstrapServersInput.trimmingCharacters(in: .whitespaces)
        }
        if isValidMaxMessages, let val = Int(maxMessagesInput) {
            settings.maxMessages = val
        }
    }

    private func testConnection() {
        isTestingConnection = true
        testResult = nil
        let servers = bootstrapServersInput

        Task {
            let service = KafkaService()
            do {
                try await service.testConnection(bootstrapServers: servers)
                await MainActor.run {
                    isTestingConnection = false
                    testResult = .success
                }
            } catch {
                await MainActor.run {
                    isTestingConnection = false
                    testResult = .failure(error.localizedDescription)
                }
            }
        }
    }
}
