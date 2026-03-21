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
            let host = components[0].trimmingCharacters(in: .whitespaces)
            guard !host.isEmpty else { return false }
            if components.count == 1 { return true } // host without port — default 9092
            if components.count == 2 {
                let portStr = components[1].trimmingCharacters(in: .whitespaces)
                guard let port = Int(portStr), (1...65535).contains(port) else { return false }
                return true
            }
            return false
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
                Text(L10n.settings)
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)

            Divider()

            TabView {
                connectionTab
                    .tabItem { Label(L10n.connectionTab, systemImage: "network") }

                displayTab
                    .tabItem { Label(L10n.displayTab, systemImage: "eye") }

                interfaceTab
                    .tabItem { Label(L10n.interfaceTab, systemImage: "globe") }
            }

            Divider()

            HStack {
                Spacer()
                Button(L10n.close) { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 480, height: 400)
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
                Text(L10n.bootstrapServers)
                    .font(.callout)
                    .foregroundColor(.secondary)
                TextField("localhost:9092", text: $bootstrapServersInput)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: bootstrapServersInput) { _, _ in
                        testResult = nil
                        saveIfValid()
                    }
                Text(L10n.bootstrapHint)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if !isValidServers && !bootstrapServersInput.isEmpty {
                    Text(L10n.bootstrapError)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }

            // Макс. сообщений
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.maxMessages)
                    .font(.callout)
                    .foregroundColor(.secondary)
                TextField("100", text: $maxMessagesInput)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                    .onChange(of: maxMessagesInput) { _, _ in saveIfValid() }
                if !isValidMaxMessages && !maxMessagesInput.isEmpty {
                    Text(L10n.maxMessagesError)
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
                    Text(L10n.testConnection)
                }
                .disabled(!isValidServers || isTestingConnection)

                if let result = testResult {
                    switch result {
                    case .success:
                        Label(L10n.success, systemImage: "checkmark.circle.fill")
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
            Text(L10n.defaultFormat)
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
            Text(L10n.interfaceLanguage)
                .font(.callout)
                .foregroundColor(.secondary)
            Picker("", selection: $settings.language) {
                ForEach(AppLanguage.allCases) { lang in
                    Text(lang.displayName).tag(lang)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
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

        Task { @MainActor in
            do {
                try await appState.testConnection(bootstrapServers: servers)
                isTestingConnection = false
                testResult = .success
            } catch {
                isTestingConnection = false
                testResult = .failure(error.localizedDescription)
            }
        }
    }
}
