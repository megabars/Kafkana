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
                Text(L10n.version)
                    .foregroundColor(.secondary)
            }

            Text(L10n.aboutDescription)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)

            Divider()

            VStack(spacing: 4) {
                Text(L10n.author)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(L10n.builtWith)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Button(L10n.close) { dismiss() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(32)
        .frame(width: 360)
    }
}
