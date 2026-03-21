import SwiftUI

@main
struct KafkanaApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(AppSettings.shared)
                .frame(minWidth: 900, minHeight: 600)
                .onAppear {
                    appState.loadTopics()
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button(L10n.aboutKafkana) {
                    appState.activeSheet = .about
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button(L10n.settingsEllipsis) {
                    appState.activeSheet = .settings
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
