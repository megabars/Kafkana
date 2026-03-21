import SwiftUI

struct SendMessageView: View {
    let topic: String
    let prefill: KafkaMessage?

    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var key = ""
    @State private var value = ""
    @State private var isSending = false
    @State private var sendError: String? = nil
    @State private var sendSuccess = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text(L10n.sendMessage)
                    .font(.headline)
                Spacer()
                Button(action: { dismiss() }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding()

            Divider()

            Form {
                Section {
                    LabeledContent(L10n.topicLabel) {
                        Text(topic)
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    LabeledContent(L10n.keyLabel) {
                        TextField(L10n.optional, text: $key)
                            .font(.system(.body, design: .monospaced))
                    }
                }

                Section(L10n.messageRequired) {
                    TextEditor(text: $value)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 120)
                }
            }
            .formStyle(.grouped)

            Divider()

            // Status + actions
            HStack {
                if isSending {
                    ProgressView().scaleEffect(0.7)
                    Text(L10n.sending).foregroundColor(.secondary)
                } else if sendSuccess {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                    Text(L10n.sent).foregroundColor(.green)
                } else if let error = sendError {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.red)
                    Text(error).foregroundColor(.red).font(.caption).lineLimit(2)
                }
                Spacer()
                Button(L10n.cancel) { dismiss() }
                Button(L10n.send) { send() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                    .buttonStyle(.borderedProminent)
            }
            .padding()
        }
        .frame(minWidth: 560, minHeight: 480)
        .onAppear {
            if let msg = prefill {
                key = msg.key ?? ""
                value = msg.value
            }
        }
    }

    private func send() {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isSending = true
        sendError = nil
        sendSuccess = false

        Task { @MainActor in
            do {
                try await appState.sendMessage(
                    topic: topic,
                    key: key.isEmpty ? nil : key,
                    value: value,
                    headers: []
                )
                isSending = false
                sendSuccess = true
                appState.reloadMessages()
                // Auto-hide success after 3s
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                sendSuccess = false
            } catch {
                isSending = false
                sendError = error.localizedDescription
            }
        }
    }
}
