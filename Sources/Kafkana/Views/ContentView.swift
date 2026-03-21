import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        NavigationSplitView {
            TopicListView()
                .navigationSplitViewColumnWidth(min: 200, ideal: 260)
        } detail: {
            MessageListView()
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: { appState.activeSheet = .settings }) {
                    Image(systemName: "gear")
                }
                .help(L10n.settings)
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: { appState.activeSheet = .about }) {
                    Image(systemName: "info.circle")
                }
                .help(L10n.aboutKafkana)
            }
        }
        .sheet(item: $appState.activeSheet) { sheet in
            switch sheet {
            case .settings:
                SettingsView()
                    .environmentObject(settings)
                    .environmentObject(appState)
            case .about:
                AboutView()
            case .messageDetail(let message):
                MessageDetailView(message: message)
                    .environmentObject(appState)
                    .environmentObject(settings)
            case .sendMessage:
                SendMessageView(
                    topic: appState.selectedTopic ?? "",
                    prefill: appState.messageForResend
                )
                .environmentObject(appState)
                .onDisappear { appState.messageForResend = nil }
            }
        }
    }
}
