import SwiftUI

struct SendMessageView: View {
    let topic: String
    let prefill: KafkaMessage?

    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) var dismiss

    @State private var key = ""
    @State private var value = ""
    @State private var headers: [(name: String, value: String)] = []
    @State private var isSending = false
    @State private var sendError: String? = nil
    @State private var sendSuccess = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("Отправить сообщение")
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
                    LabeledContent("Топик:") {
                        Text(topic)
                            .font(.system(.body, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    LabeledContent("Ключ:") {
                        TextField("Опционально", text: $key)
                            .font(.system(.body, design: .monospaced))
                    }
                }

                Section("Headers") {
                    ForEach(headers.indices, id: \.self) { i in
                        HStack {
                            TextField("Имя", text: Binding(
                                get: { headers[i].name },
                                set: { headers[i].name = $0 }
                            ))
                            .frame(width: 150)
                            TextField("Значение", text: Binding(
                                get: { headers[i].value },
                                set: { headers[i].value = $0 }
                            ))
                            Button(action: { headers.remove(at: i) }) {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundColor(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button(action: { headers.append((name: "", value: "")) }) {
                        Label("Добавить header", systemImage: "plus.circle")
                    }
                }

                Section("Сообщение *") {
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
                    Text("Отправка…").foregroundColor(.secondary)
                } else if sendSuccess {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                    Text("Отправлено!").foregroundColor(.green)
                } else if let error = sendError {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.red)
                    Text(error).foregroundColor(.red).font(.caption).lineLimit(2)
                }
                Spacer()
                Button("Отмена") { dismiss() }
                Button("Отправить") { send() }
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
                headers = msg.headers
            }
        }
    }

    private func send() {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isSending = true
        sendError = nil
        sendSuccess = false

        Task {
            do {
                try await appState.sendMessage(
                    topic: topic,
                    key: key.isEmpty ? nil : key,
                    value: value,
                    headers: headers.filter { !$0.name.isEmpty }
                )
                await MainActor.run {
                    isSending = false
                    sendSuccess = true
                    appState.reloadMessages()
                }
                // Auto-hide success after 3s
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await MainActor.run { sendSuccess = false }
            } catch {
                await MainActor.run {
                    isSending = false
                    sendError = error.localizedDescription
                }
            }
        }
    }
}
