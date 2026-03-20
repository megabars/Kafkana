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
                Button(action: { appState.showSettings = true }) {
                    Image(systemName: "gear")
                }
                .help("Настройки")
            }
            ToolbarItem(placement: .primaryAction) {
                Button(action: { appState.showAbout = true }) {
                    Image(systemName: "info.circle")
                }
                .help("О программе")
            }
        }
        .sheet(isPresented: $appState.showSettings) {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(appState)
        }
        .sheet(isPresented: $appState.showAbout) {
            AboutView()
        }
        .sheet(item: $appState.selectedMessage) { message in
            MessageDetailView(message: message)
                .environmentObject(appState)
                .environmentObject(settings)
        }
        .sheet(isPresented: $appState.showSendMessage) {
            SendMessageView(
                topic: appState.selectedTopic ?? "",
                prefill: appState.messageForResend
            )
            .environmentObject(appState)
            .onDisappear { appState.messageForResend = nil }
        }
    }
}
