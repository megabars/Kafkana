import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "server.rack")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)

            VStack(spacing: 4) {
                Text("Kafkana")
                    .font(.largeTitle.bold())
                Text("Версия 1.0.0")
                    .foregroundColor(.secondary)
            }

            Text("Инструмент для просмотра и отправки\nсообщений Apache Kafka")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)

            Divider()

            VStack(spacing: 4) {
                Text("Автор: Ivan Mezentsev")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("Переписано на SwiftUI для macOS")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Button("Закрыть") { dismiss() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(32)
        .frame(width: 360)
    }
}
