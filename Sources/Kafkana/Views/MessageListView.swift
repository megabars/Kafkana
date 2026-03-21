import SwiftUI

struct MessageListView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var settings: AppSettings

    @State private var sortOrder = [KeyPathComparator(\KafkaMessage.offset, order: .reverse)]
    @State private var selection: Set<KafkaMessage.ID> = []

    // Сообщение, выбранное в таблице (nil если ничего не выбрано)
    var selectedMessage: KafkaMessage? {
        guard selection.count == 1, let id = selection.first else { return nil }
        return appState.currentPageMessages.first { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let topic = appState.selectedTopic {
                // Toolbar
                HStack {
                    Text(topic)
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    if appState.isLoadingMessages {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text(L10n.loading)
                            .foregroundColor(.secondary)
                            .font(.caption)
                    }

                    // Кнопка открытия деталей выбранного сообщения
                    Button(action: openSelected) {
                        Image(systemName: "doc.text.magnifyingglass")
                        Text(L10n.open)
                    }
                    .disabled(selectedMessage == nil)
                    .help(L10n.openSelectedMessage)

                    Button(action: { appState.reloadMessages() }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help(L10n.reloadMessages)
                    .disabled(appState.isLoadingMessages)

                    Button(action: {
                        appState.messageForResend = nil
                        appState.activeSheet = .sendMessage
                    }) {
                        Image(systemName: "paperplane")
                        Text(L10n.send)
                    }
                    .help(L10n.sendMessageToTopic)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                Divider()

                if let error = appState.messagesError {
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundColor(.red)
                            .font(.title2)
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                } else {
                    Table(appState.currentPageMessages, selection: $selection, sortOrder: $sortOrder) {
                        TableColumn("Partition") { msg in
                            Text("\(msg.partition)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .width(60)

                        TableColumn(L10n.columnMessage) { msg in
                            Text(msg.truncatedValue)
                                .lineLimit(1)
                                .font(.system(.body, design: .monospaced))
                                .help(msg.value)
                        }

                        TableColumn("Timestamp") { msg in
                            Text(msg.formattedTimestamp)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .width(160)

                        TableColumn("Key") { msg in
                            if let key = msg.truncatedKey {
                                Text(key)
                                    .font(.system(.caption, design: .monospaced))
                                    .help(msg.key ?? "")
                            } else {
                                Text("—")
                                    .foregroundColor(.secondary)
                                    .font(.caption)
                            }
                        }
                        .width(100)

                        TableColumn("Offset") { msg in
                            Text("\(msg.offset)")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .width(70)
                    }
                    .contextMenu(forSelectionType: KafkaMessage.ID.self) { ids in
                        let msgs = ids.compactMap { id in appState.currentPageMessages.first { $0.id == id } }
                        if let msg = msgs.first {
                            Button(L10n.view) {
                                appState.activeSheet = .messageDetail(msg)
                            }
                            Divider()
                            Button(L10n.resend) {
                                appState.messageForResend = msg
                                appState.activeSheet = .sendMessage
                            }
                        }
                    } primaryAction: { ids in
                        if let id = ids.first,
                           let msg = appState.currentPageMessages.first(where: { $0.id == id }) {
                            appState.activeSheet = .messageDetail(msg)
                        }
                    }
                    .onChange(of: sortOrder) { _, newOrder in
                        appState.messages.sort(using: newOrder)
                        appState.currentPage = 0
                    }
                    // Сброс выделения при смене топика
                    .onChange(of: appState.selectedTopic) { _, _ in
                        selection = []
                    }

                    Divider()

                    // Pagination
                    HStack {
                        Text(L10n.messagesCount(appState.messages.count))
                            .font(.caption)
                            .foregroundColor(.secondary)

                        Spacer()

                        if appState.totalPages > 1 {
                            Button(action: appState.prevPage) {
                                Image(systemName: "chevron.left")
                            }
                            .disabled(appState.currentPage == 0)
                            .buttonStyle(.plain)

                            Text(L10n.pageOf(appState.currentPage + 1, appState.totalPages))
                                .font(.caption)

                            Button(action: appState.nextPage) {
                                Image(systemName: "chevron.right")
                            }
                            .disabled(appState.currentPage >= appState.totalPages - 1)
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "tray.2")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary)
                    Text(L10n.selectTopic)
                        .font(.title3)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(appState.selectedTopic ?? "Kafkana")
    }

    private func openSelected() {
        guard let msg = selectedMessage else { return }
        appState.activeSheet = .messageDetail(msg)
    }
}
