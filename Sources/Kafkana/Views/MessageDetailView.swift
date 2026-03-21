import SwiftUI

struct MessageDetailView: View {
    let message: KafkaMessage
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) var dismiss

    @State private var selectedFormat: MessageFormat = .text
    @State private var pendingResend = false

    var formattedValue: String {
        switch selectedFormat {
        case .text: return message.value
        case .json: return prettyJSON(message.value)
        case .xml: return prettyXML(message.value)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Детали сообщения")
                    .font(.headline)
                Spacer()
                Picker("Формат", selection: $selectedFormat) {
                    ForEach(MessageFormat.allCases) { fmt in
                        Text(fmt.displayName).tag(fmt)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 200)

                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()

            // Metadata
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    Text("Топик:").foregroundColor(.secondary)
                    Text(message.topic).font(.system(.body, design: .monospaced))
                }
                GridRow {
                    Text("Партиция:").foregroundColor(.secondary)
                    Text("\(message.partition)")
                }
                GridRow {
                    Text("Offset:").foregroundColor(.secondary)
                    Text("\(message.offset)")
                }
                GridRow {
                    Text("Timestamp:").foregroundColor(.secondary)
                    Text(message.formattedTimestamp)
                }
                if let key = message.key, !key.isEmpty {
                    GridRow {
                        Text("Ключ:").foregroundColor(.secondary)
                        Text(key).font(.system(.body, design: .monospaced))
                    }
                }
            }
            .padding()

            // Headers
            if !message.headers.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Headers")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .padding(.horizontal)
                        .padding(.top, 8)

                    ForEach(message.headers, id: \.name) { header in
                        HStack {
                            Text(header.name)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(width: 120, alignment: .trailing)
                            Text(header.value)
                                .font(.system(.caption, design: .monospaced))
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.bottom, 8)
            }

            Divider()

            // Message content
            ScrollView {
                Text(formattedValue)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }

            Divider()

            // Footer actions
            HStack {
                Spacer()
                Button("Переотправить") {
                    pendingResend = true
                    dismiss()
                }
                Button("Закрыть") { dismiss() }
                    .keyboardShortcut(.escape, modifiers: [])
            }
            .padding()
        }
        .frame(minWidth: 600, minHeight: 400)
        .onAppear {
            selectedFormat = settings.defaultFormat
        }
        .onDisappear {
            if pendingResend {
                appState.messageForResend = message
                appState.showSendMessage = true
            }
        }
    }

    // MARK: - Formatters

    private func prettyJSON(_ text: String) -> String {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
              let result = String(data: pretty, encoding: .utf8) else {
            return text
        }
        return result
    }

    private func prettyXML(_ text: String) -> String {
        guard let data = text.data(using: .utf8) else { return text }
        let doc = (try? XMLDocument(data: data, options: .nodePreserveWhitespace))
            ?? (try? XMLDocument(data: data, options: []))
        guard let d = doc else { return text }
        return d.xmlString(options: .nodePrettyPrint)
    }
}
