import Foundation
import Kafka
import Logging

/// High-level Kafka service that orchestrates topic listing, message fetching, and message sending.
actor KafkaService {

    private let logger = Logger(label: "kafkana.service")
    private let protocolClient = KafkaProtocolClient()

    // MARK: - Topic listing

    func listTopics(bootstrapServers: String) async throws -> [String] {
        try await protocolClient.listTopics(bootstrapServers: bootstrapServers)
    }

    func testConnection(bootstrapServers: String) async throws {
        _ = try await protocolClient.listTopics(bootstrapServers: bootstrapServers)
    }

    // MARK: - Message fetching

    /// Fetches up to `maxMessages` recent messages from a Kafka topic near the tail.
    func fetchMessages(
        topic: String,
        bootstrapServers: String,
        maxMessages: Int
    ) async throws -> [KafkaMessage] {

        // 1. Get partitions for this topic
        let partitions: [Int32]
        do {
            partitions = try await protocolClient.listPartitions(bootstrapServers: bootstrapServers, topic: topic)
            logger.debug("listPartitions OK: \(partitions)")
        } catch {
            logger.error("listPartitions ERROR: \(error)")
            throw KafkaServiceError.metadataFailed(error.localizedDescription)
        }
        guard !partitions.isEmpty else {
            logger.warning("noPartitions for \(topic)")
            throw KafkaServiceError.noPartitions(topic)
        }

        // 2. Get end and start offsets for all partitions
        let endOffsets: [Int32: Int64]
        do {
            endOffsets = try await protocolClient.listEndOffsets(
                bootstrapServers: bootstrapServers,
                topic: topic,
                partitions: partitions
            )
            logger.debug("listEndOffsets OK: \(endOffsets)")
        } catch {
            logger.error("listEndOffsets ERROR: \(error)")
            throw KafkaServiceError.metadataFailed(error.localizedDescription)
        }

        let startOffsets: [Int32: Int64]
        do {
            startOffsets = try await protocolClient.listStartOffsets(
                bootstrapServers: bootstrapServers,
                topic: topic,
                partitions: partitions
            )
            logger.debug("listStartOffsets OK: \(startOffsets)")
        } catch {
            // Non-fatal — log and fall back to offset 0 per partition
            logger.warning("listStartOffsets failed, falling back to offset 0: \(error)")
            startOffsets = [:]
        }

        // 3. Calculate per-partition quota
        let quotaPerPartition = max(1, maxMessages / partitions.count)

        // 4. Consume messages from each partition
        var allMessages: [KafkaMessage] = []

        for partitionId in partitions {
            let endOffset = endOffsets[partitionId] ?? 0
            let logStart = startOffsets[partitionId] ?? 0
            let rawStart = max(0, endOffset - Int64(quotaPerPartition))
            let startOffset = max(rawStart, logStart)
            logger.debug("partition=\(partitionId) endOffset=\(endOffset) logStart=\(logStart) startOffset=\(startOffset)")

            if startOffset >= endOffset {
                logger.debug("partition \(partitionId) is empty, skipping")
                continue // empty partition
            }

            do {
                let msgs = try await fetchPartitionMessages(
                    topic: topic,
                    partition: partitionId,
                    startOffset: startOffset,
                    endOffset: endOffset,
                    bootstrapServers: bootstrapServers,
                    limit: quotaPerPartition
                )
                logger.debug("partition \(partitionId) got \(msgs.count) messages")
                allMessages.append(contentsOf: msgs)
            } catch {
                logger.error("fetchPartitionMessages ERROR partition=\(partitionId): \(error)")
                continue // skip partition on error
            }
        }

        // Sort by offset descending (newest first)
        allMessages.sort { $0.offset > $1.offset }

        return Array(allMessages.prefix(maxMessages))
    }

    // MARK: - Private: single partition fetch

    private func fetchPartitionMessages(
        topic: String,
        partition: Int32,
        startOffset: Int64,
        endOffset: Int64,
        bootstrapServers: String,
        limit: Int
    ) async throws -> [KafkaMessage] {
        logger.debug("Fetching partition=\(partition) offset=\(startOffset)...\(endOffset) limit=\(limit)")
        let fetched = try await protocolClient.fetchMessages(
            bootstrapServers: bootstrapServers,
            topic: topic,
            partition: partition,
            startOffset: startOffset,
            maxMessages: limit
        )
        logger.debug("fetchMessages returned \(fetched.count) raw messages for partition=\(partition)")
        return fetched.compactMap { msg -> KafkaMessage? in
            guard msg.offset < endOffset else { return nil }
            // Kafka timestamps are in milliseconds since epoch
            let date: Date? = msg.timestamp.map { Date(timeIntervalSince1970: Double($0) / 1000.0) }
            return KafkaMessage(
                topic: topic,
                partition: partition,
                offset: msg.offset,
                timestamp: date,
                key: msg.key,
                value: msg.value,
                headers: msg.headers
            )
        }
    }

    // MARK: - Message sending

    /// Send a message to Kafka.
    /// Note: message headers are not supported in swift-kafka-client 1.0.0-alpha.1.
    func sendMessage(
        topic: String,
        bootstrapServers: String,
        key: String?,
        value: String,
        headers: [(name: String, value: String)]
    ) async throws {

        let brokerAddress = try parseBrokerAddress(bootstrapServers)

        let config = KafkaProducerConfiguration(
            bootstrapBrokerAddresses: [brokerAddress]
        )

        let (producer, events) = try KafkaProducer.makeProducerWithEvents(
            configuration: config,
            logger: logger
        )

        let producerTask = Task {
            do {
                try await producer.run()
            } catch {
                logger.error("Producer run failed: \(error)")
            }
        }

        // Ensure producerTask is always cancelled on exit
        let messageID: KafkaProducerMessageID
        do {
            if let key = key, !key.isEmpty {
                messageID = try producer.send(
                    KafkaProducerMessage(topic: topic, key: key, value: value)
                )
            } else {
                messageID = try producer.send(
                    KafkaProducerMessage<Never, String>(topic: topic, value: value)
                )
            }
        } catch {
            producerTask.cancel()
            throw error
        }

        // Wait for delivery report (with timeout)
        let timeoutTask = Task {
            try? await Task.sleep(nanoseconds: 10_000_000_000) // 10s
            producerTask.cancel()
        }
        defer {
            timeoutTask.cancel()
            producerTask.cancel()
        }

        var delivered = false
        var deliveryError: Error? = nil

        for await event in events {
            switch event {
            case .deliveryReports(let reports):
                for report in reports where report.id == messageID {
                    if case .failure(let err) = report.status {
                        deliveryError = err
                    }
                    delivered = true
                    break
                }
            default:
                break
            }
            if delivered { break }
        }

        if let error = deliveryError {
            throw error
        }
    }

    // MARK: - Helpers

    private func parseBrokerAddress(_ servers: String) throws -> KafkaConfiguration.BrokerAddress {
        let first = servers.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? servers
        let parts = first.components(separatedBy: ":")
        let host = parts[0].trimmingCharacters(in: .whitespaces)
        let port = parts.count > 1 ? Int(parts[1]) ?? 9092 : 9092
        return KafkaConfiguration.BrokerAddress(host: host, port: port)
    }
}

// MARK: - Errors

enum KafkaServiceError: Error, LocalizedError {
    case metadataFailed(String)
    case noPartitions(String)
    case connectionFailed(String)

    var errorDescription: String? {
        switch self {
        case .metadataFailed(let msg): return "Ошибка получения метаданных: \(msg)"
        case .noPartitions(let topic): return "Нет партиций у топика: \(topic)"
        case .connectionFailed(let msg): return "Ошибка подключения: \(msg)"
        }
    }
}
