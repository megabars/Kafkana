# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Build
swift build

# Run with proper .app bundle (icon, Info.plist) — preferred method
./run.sh

# Run quick (no icon/plist, but faster)
swift build && open .build/debug/Kafkana

# Clean build
swift package clean && swift build
```

`swift run` does not work — SwiftUI requires a process with a bundle. Always use `open` or `run.sh`.

There are no tests in this project.

## Architecture

**Kafkana** is a macOS 14+ SwiftUI app for browsing and sending Apache Kafka messages. It is a Swift Package Manager executable target (not an Xcode project).

### Key design decisions

- **No librdkafka for reading.** `swift-kafka-client` (alpha) only supports producing. All topic listing, partition metadata, offset queries, and message fetching are done via a hand-rolled Kafka wire protocol implementation (`KafkaProtocolClient`) using POSIX sockets directly. Only `sendMessage` uses `swift-kafka-client`.
- **Two actor layers.** `KafkaProtocolClient` (actor) handles raw binary protocol framing. `KafkaService` (actor) orchestrates multi-partition fetches and calls `KafkaProtocolClient`. `AppState` (@MainActor class) is the SwiftUI view model.
- **Pagination is in-memory.** All messages are fetched upfront (up to `maxMessages`), stored in `AppState.messages`, and sliced into pages of 30 in `currentPageMessages`. There is no lazy loading.
- **Settings are persisted via UserDefaults** through `AppSettings.shared` (singleton). Bootstrap servers default to `localhost:9092`.

### Data flow for message fetch

1. View calls `appState.loadMessages(for: topic)`
2. `AppState` calls `kafkaService.fetchMessages(...)`
3. `KafkaService` calls `protocolClient.listPartitions` → `listEndOffsets` → `listStartOffsets`, then `fetchMessages` per partition
4. `KafkaProtocolClient.sendReceive` runs blocking POSIX I/O on `DispatchQueue.global` via `withCheckedThrowingContinuation`, with one automatic retry (500ms delay) on failure
5. Results are sorted newest-first and returned to `AppState`

### Kafka protocol details (`KafkaProtocolClient`)

- **Metadata** (API key 3, v0) — lists topics or partitions
- **ListOffsets** (API key 2, v1) — timestamp `-1` = latest, `-2` = earliest
- **Fetch** (API key 1, v4) — only RecordBatch format (magic byte = 2) is parsed; old message formats (magic 0/1) are skipped
- All integer encoding is big-endian. Variable-length fields use zigzag varint encoding (standard Kafka record format)
- `readInt*` helpers return `0` for out-of-bounds reads (silent, not throwing)

### Sending messages

`KafkaService.sendMessage` creates a short-lived `KafkaProducer`, sends one message, waits for a delivery report via the events `AsyncSequence`, then cancels the producer. A 10-second timeout task cancels the producer if no delivery report arrives.

### Constraints

- Plaintext connections only (no SASL/TLS)
- Messages displayed as UTF-8 text (binary payloads not supported)
- `swift-kafka-client 1.0.0-alpha.1` does not support sending headers
