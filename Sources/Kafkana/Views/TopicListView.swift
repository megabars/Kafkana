import SwiftUI

struct TopicListView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var settings: AppSettings

    @State private var searchText = ""

    var filteredTopics: [String] {
        if searchText.isEmpty { return appState.topics }
        return appState.topics.filter { $0.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text(L10n.topics)
                    .font(.headline)
                Spacer()
                if appState.isLoadingTopics {
                    ProgressView().scaleEffect(0.7)
                }
                Button(action: { appState.loadTopics(force: true) }) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .help(L10n.refreshTopics)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider()

            if let error = appState.topicsError {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.red)
                        .font(.title2)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                    Button(L10n.retry) { appState.loadTopics(force: true) }
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else if appState.topics.isEmpty && !appState.isLoadingTopics {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundColor(.secondary)
                    Text(L10n.noTopics)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredTopics, id: \.self, selection: $appState.selectedTopic) { topic in
                    Text(topic)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .font(.system(.body, design: .monospaced))
                }
                .listStyle(.sidebar)
                .onChange(of: appState.selectedTopic) { _, newTopic in
                    if let topic = newTopic {
                        appState.loadMessages(for: topic)
                    }
                }
            }

            Divider()

            // Footer: search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.caption)
                TextField(L10n.search, text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.caption)
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            // Stats label
            if !appState.topics.isEmpty {
                Text(L10n.topicsCount(appState.topics.count))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.bottom, 4)
            }
        }
        .navigationTitle("Kafkana")
    }
}
