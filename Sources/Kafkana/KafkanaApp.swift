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
                Button("О программе Kafkana") {
                    appState.showAbout = true
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Настройки…") {
                    appState.showSettings = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
