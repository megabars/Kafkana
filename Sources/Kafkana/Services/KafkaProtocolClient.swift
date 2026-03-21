import Foundation
import Logging

/// Pure Swift implementation of minimal Kafka wire protocol (API keys 1, 2, 3)
/// Uses POSIX sockets directly for reliability.
actor KafkaProtocolClient {

    private let logger = Logger(label: "kafkana.protocol")

    // MARK: - Public API

    func listTopics(bootstrapServers: String) async throws -> [String] {
        let (host, port) = try parseFirstServer(bootstrapServers)
        let data = try await sendReceive(host: host, port: port, request: buildMetadataRequest())
        return try parseMetadataResponse(data)
    }

    func listEndOffsets(bootstrapServers: String, topic: String, partitions: [Int32]) async throws -> [Int32: Int64] {
        let (host, port) = try parseFirstServer(bootstrapServers)
        let data = try await sendReceive(host: host, port: port, request: buildListOffsetsRequest(topic: topic, partitions: partitions, timestamp: -1))
        return try parseListOffsetsResponse(data)
    }

    func listStartOffsets(bootstrapServers: String, topic: String, partitions: [Int32]) async throws -> [Int32: Int64] {
        let (host, port) = try parseFirstServer(bootstrapServers)
        let data = try await sendReceive(host: host, port: port, request: buildListOffsetsRequest(topic: topic, partitions: partitions, timestamp: -2))
        return try parseListOffsetsResponse(data)
    }

    func listPartitions(bootstrapServers: String, topic: String) async throws -> [Int32] {
        let (host, port) = try parseFirstServer(bootstrapServers)
        let data = try await sendReceive(host: host, port: port, request: buildMetadataRequest(topic: topic))
        return try parsePartitionIds(data)
    }

    func fetchMessages(
        bootstrapServers: String,
        topic: String,
        partition: Int32,
        startOffset: Int64,
        maxMessages: Int
    ) async throws -> [FetchedMessage] {
        let (host, port) = try parseFirstServer(bootstrapServers)
        let request = buildFetchRequest(topic: topic, partition: partition, offset: startOffset)
        let data = try await sendReceive(host: host, port: port, request: request)
        return try parseFetchResponse(data: data, topic: topic, partition: partition, limit: maxMessages)
    }

    // MARK: - POSIX socket send/receive with retry

    private func sendReceive(host: String, port: Int, request: Data, attempt: Int = 0) async throws -> Data {
        let logger = self.logger
        do {
            return try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let result = try KafkaProtocolClient.blockingSendReceive(
                            host: host, port: port, request: request, logger: logger
                        )
                        continuation.resume(returning: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } catch {
            // Don't retry on cancellation
            try Task.checkCancellation()
            // Retry once on transient network errors
            if attempt == 0 {
                logger.warning("Request failed, retrying: \(error)")
                try await Task.sleep(nanoseconds: 500_000_000) // 500ms
                return try await sendReceive(host: host, port: port, request: request, attempt: 1)
            }
            throw error
        }
    }

    private static func blockingSendReceive(host: String, port: Int, request: Data, logger: Logger) throws -> Data {
        // Resolve hostname
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        hints.ai_protocol = IPPROTO_TCP
        var servinfo: UnsafeMutablePointer<addrinfo>?

        let gaiResult = getaddrinfo(host, String(port), &hints, &servinfo)
        guard gaiResult == 0, let info = servinfo else {
            throw KafkaProtocolError.connectionFailed("Cannot resolve \(host): \(String(cString: gai_strerror(gaiResult)))")
        }
        defer { freeaddrinfo(servinfo) }

        // Create TCP socket
        let sockfd = socket(Int32(info.pointee.ai_family), SOCK_STREAM, 0)
        guard sockfd >= 0 else {
            throw KafkaProtocolError.connectionFailed("socket() failed: errno \(errno)")
        }
        defer { close(sockfd) }

        // Set send/receive timeouts (10 seconds)
        var timeout = timeval(tv_sec: 10, tv_usec: 0)
        let rcvResult = setsockopt(sockfd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        if rcvResult != 0 {
            logger.warning("Failed to set SO_RCVTIMEO: errno \(errno)")
        }
        let sndResult = setsockopt(sockfd, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        if sndResult != 0 {
            logger.warning("Failed to set SO_SNDTIMEO: errno \(errno)")
        }

        // Connect
        let cr = connect(sockfd, info.pointee.ai_addr, info.pointee.ai_addrlen)
        logger.debug("connect result=\(cr), errno=\(errno), family=\(info.pointee.ai_family)")
        guard cr == 0 else {
            throw KafkaProtocolError.connectionFailed("connect() failed: errno \(errno)")
        }

        // Send all bytes
        logger.debug("sending \(request.count) bytes: \(request.prefix(30).map{String(format:"%02x",$0)}.joined())")
        try request.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) throws -> Void in
            guard !request.isEmpty else { return }
            guard let baseAddress = ptr.baseAddress else {
                throw KafkaProtocolError.incompleteResponse
            }
            var sent = 0
            while sent < request.count {
                let n = Darwin.send(sockfd, baseAddress.advanced(by: sent), request.count - sent, 0)
                logger.debug("send n=\(n), errno=\(errno)")
                guard n > 0 else { throw KafkaProtocolError.sendFailed(errno) }
                sent += n
            }
        }

        // Read 4-byte length prefix
        var lenBuf = [UInt8](repeating: 0, count: 4)
        var totalRead = 0
        while totalRead < 4 {
            let n = lenBuf.withUnsafeMutableBytes { ptr -> Int in
                guard let baseAddress = ptr.baseAddress else { return -1 }
                return Darwin.recv(sockfd, baseAddress.advanced(by: totalRead), 4 - totalRead, 0)
            }
            logger.debug("recv(4) n=\(n), errno=\(errno)")
            guard n > 0 else { throw KafkaProtocolError.incompleteResponse }
            totalRead += n
        }

        let bodyLen = Int(Int32(bigEndian: lenBuf.withUnsafeBytes { $0.load(as: Int32.self) }))
        logger.debug("bodyLen=\(bodyLen), lenBuf=\(lenBuf.map{String(format:"%02x",$0)}.joined())")
        guard bodyLen > 0, bodyLen < 16_000_000 else {
            throw KafkaProtocolError.invalidResponseLength
        }

        // Read body
        var bodyBuf = [UInt8](repeating: 0, count: bodyLen)
        totalRead = 0
        while totalRead < bodyLen {
            let n = bodyBuf.withUnsafeMutableBytes { ptr -> Int in
                guard let baseAddress = ptr.baseAddress else { return -1 }
                return Darwin.recv(sockfd, baseAddress.advanced(by: totalRead), bodyLen - totalRead, 0)
            }
            logger.debug("recv(body) n=\(n), total=\(totalRead+max(0,n))/\(bodyLen)")
            guard n > 0 else { throw KafkaProtocolError.incompleteResponse }
            totalRead += n
        }

        return Data(bodyBuf)
    }

    // MARK: - Metadata Request (API key 3, version 0)

    private func buildMetadataRequest(topic: String? = nil) -> Data {
        var body = Data()
        if let topic = topic {
            body.appendInt32(1)
            body.appendKafkaString(topic)
        } else {
            body.appendInt32(0)  // empty array = all topics
        }

        var request = Data()
        request.appendInt16(3)            // apiKey: Metadata
        request.appendInt16(0)            // apiVersion: 0
        request.appendInt32(1)            // correlationId
        request.appendKafkaString("kafkana")
        request.append(body)

        var framed = Data()
        framed.appendInt32(Int32(request.count))
        framed.append(request)
        return framed
    }

    // MARK: - Metadata Response (version 0) parsing

    private func parseMetadataResponse(_ data: Data) throws -> [String] {
        var offset = 0
        offset += 4 // skip correlationId

        let brokerCount = data.readInt32(at: offset); offset += 4
        guard brokerCount >= 0 else { throw KafkaProtocolError.invalidResponseLength }
        for _ in 0..<brokerCount {
            offset += 4 // nodeId
            let hostLen = Int(data.readInt16(at: offset)); offset += 2
            guard hostLen >= 0 else { throw KafkaProtocolError.incompleteResponse }
            offset += hostLen
            offset += 4 // port
        }

        let topicCount = data.readInt32(at: offset); offset += 4
        guard topicCount >= 0 else { throw KafkaProtocolError.invalidResponseLength }

        var topics: [String] = []
        for _ in 0..<topicCount {
            let errorCode = data.readInt16(at: offset); offset += 2
            let nameLen = Int(data.readInt16(at: offset)); offset += 2
            guard nameLen >= 0, offset + nameLen <= data.count else { throw KafkaProtocolError.incompleteResponse }
            let name = String(data: data[offset..<(offset + nameLen)], encoding: .utf8) ?? ""
            offset += nameLen

            let partCount = Int(data.readInt32(at: offset)); offset += 4
            for _ in 0..<max(0, partCount) {
                offset += 2  // partition error
                offset += 4  // partition id
                offset += 4  // leader
                let repCount = Int(data.readInt32(at: offset)); offset += 4
                offset += max(0, repCount) * 4
                let isrCount = Int(data.readInt32(at: offset)); offset += 4
                offset += max(0, isrCount) * 4
            }
            if errorCode == 0 && !name.isEmpty && !name.hasPrefix("__") {
                topics.append(name)
            }
        }
        return topics.sorted()
    }

    private func parsePartitionIds(_ data: Data) throws -> [Int32] {
        var offset = 0
        offset += 4 // skip correlationId

        let brokerCount = data.readInt32(at: offset); offset += 4
        for _ in 0..<max(0, brokerCount) {
            offset += 4
            let hostLen = Int(data.readInt16(at: offset)); offset += 2
            guard hostLen >= 0 else { break }
            offset += hostLen
            offset += 4
        }

        let topicCount = data.readInt32(at: offset); offset += 4
        guard topicCount > 0 else { return [] }

        offset += 2  // errorCode
        let nameLen = Int(data.readInt16(at: offset)); offset += 2
        guard nameLen >= 0 else { return [] }
        offset += nameLen

        let partCount = Int(data.readInt32(at: offset)); offset += 4
        var partitions: [Int32] = []
        for _ in 0..<max(0, partCount) {
            offset += 2  // partition error
            let partId = data.readInt32(at: offset); offset += 4
            offset += 4  // leader
            let repCount = Int(data.readInt32(at: offset)); offset += 4
            offset += max(0, repCount) * 4
            let isrCount = Int(data.readInt32(at: offset)); offset += 4
            offset += max(0, isrCount) * 4
            partitions.append(partId)
        }
        return partitions.sorted()
    }

    // MARK: - ListOffsets Request (API key 2, version 1)

    private func buildListOffsetsRequest(topic: String, partitions: [Int32], timestamp: Int64) -> Data {
        var body = Data()
        body.appendInt32(-1)  // replica_id = -1 (consumer)
        body.appendInt32(1)   // 1 topic
        body.appendKafkaString(topic)
        body.appendInt32(Int32(partitions.count))
        for part in partitions {
            body.appendInt32(part)        // partition_index
            body.appendInt64(timestamp)   // timestamp: -1 = latest, -2 = earliest
        }

        var request = Data()
        request.appendInt16(2)            // apiKey: ListOffsets
        request.appendInt16(1)            // apiVersion: 1
        request.appendInt32(2)            // correlationId
        request.appendKafkaString("kafkana")
        request.append(body)

        var framed = Data()
        framed.appendInt32(Int32(request.count))
        framed.append(request)
        return framed
    }

    // MARK: - ListOffsets Response (version 1) parsing

    private func parseListOffsetsResponse(_ data: Data) throws -> [Int32: Int64] {
        var offset = 0
        offset += 4 // correlationId

        let topicCount = data.readInt32(at: offset); offset += 4
        guard topicCount > 0 else { return [:] }

        let nameLen = Int(data.readInt16(at: offset)); offset += 2
        guard nameLen >= 0 else { return [:] }
        offset += nameLen

        let partCount = Int(data.readInt32(at: offset)); offset += 4
        var result: [Int32: Int64] = [:]
        for _ in 0..<max(0, partCount) {
            let partId = data.readInt32(at: offset); offset += 4
            let errorCode = data.readInt16(at: offset); offset += 2
            offset += 8  // timestamp (v1)
            let endOffset = data.readInt64(at: offset); offset += 8
            if errorCode == 0 {
                result[partId] = endOffset
            }
        }
        return result
    }

    // MARK: - Fetch Request (API key 1, version 4)

    private func buildFetchRequest(topic: String, partition: Int32, offset: Int64) -> Data {
        var body = Data()
        body.appendInt32(-1)          // replica_id = -1 (consumer)
        body.appendInt32(5000)        // max_wait_ms
        body.appendInt32(1)           // min_bytes
        body.appendInt32(10_000_000)  // max_bytes (v3+)
        body.appendInt8(0)            // isolation_level = READ_UNCOMMITTED (v4)
        body.appendInt32(1)           // topics count
        body.appendKafkaString(topic)
        body.appendInt32(1)           // partitions count
        body.appendInt32(partition)
        body.appendInt64(offset)      // fetch_offset
        body.appendInt32(10_000_000)  // partition_max_bytes

        var request = Data()
        request.appendInt16(1)        // apiKey: Fetch
        request.appendInt16(4)        // apiVersion: 4
        request.appendInt32(3)        // correlationId
        request.appendKafkaString("kafkana")
        request.append(body)

        var framed = Data()
        framed.appendInt32(Int32(request.count))
        framed.append(request)
        return framed
    }

    // MARK: - Fetch Response (version 4) parsing

    private func parseFetchResponse(data: Data, topic: String, partition: Int32, limit: Int) throws -> [FetchedMessage] {
        var pos = 0
        pos += 4 // correlationId
        pos += 4 // throttle_time_ms

        let topicCount = Int(data.readInt32(at: pos)); pos += 4
        guard topicCount > 0 else { return [] }

        let nameLen = Int(data.readInt16(at: pos)); pos += 2
        guard nameLen >= 0, pos + nameLen <= data.count else { return [] }
        pos += nameLen

        let partCount = Int(data.readInt32(at: pos)); pos += 4
        guard partCount > 0 else { return [] }

        pos += 4 // partition id
        let errorCode = data.readInt16(at: pos); pos += 2
        guard errorCode == 0 else {
            logger.warning("Fetch error code: \(errorCode) for topic=\(topic) partition=\(partition)")
            return []
        }

        pos += 8 // high_watermark
        pos += 8 // last_stable_offset (v4)

        // aborted_transactions array (v4)
        let abortedCount = Int(data.readInt32(at: pos)); pos += 4
        for _ in 0..<max(0, abortedCount) {
            pos += 8 // producer_id
            pos += 8 // first_offset
        }

        let recordsSize = Int(data.readInt32(at: pos)); pos += 4
        logger.debug("recordsSize=\(recordsSize)")
        guard recordsSize > 0 else { return [] }
        let recordsEnd = pos + recordsSize
        guard recordsEnd <= data.count else { return [] }

        var messages: [FetchedMessage] = []

        while pos < recordsEnd && messages.count < limit {
            guard pos + 12 <= data.count else { break }
            let baseOffset = data.readInt64(at: pos); pos += 8
            let batchLength = Int(data.readInt32(at: pos)); pos += 4
            guard batchLength > 0 else { break }
            let batchEnd = pos + batchLength
            guard batchEnd <= data.count else { break }

            pos += 4 // partitionLeaderEpoch
            let magic = data[pos]; pos += 1

            // magic == 2 means RecordBatch format (Kafka 0.11+)
            if magic == 2 {
                pos += 4 // crc
                pos += 2 // attributes
                pos += 4 // lastOffsetDelta
                let firstTimestamp = data.readInt64(at: pos); pos += 8
                pos += 8 // maxTimestamp
                pos += 8 // producerId
                pos += 2 // producerEpoch
                pos += 4 // baseSequence

                let numRecords = Int(data.readInt32(at: pos)); pos += 4

                for _ in 0..<max(0, numRecords) {
                    guard pos < batchEnd else { break }
                    let recLen = readZigzagVarint(data, at: &pos)
                    guard recLen > 0 else { break }
                    let recEnd = pos + recLen
                    guard recEnd <= data.count else { break }

                    pos += 1 // attributes
                    // timestampDelta is zigzag-encoded offset from firstTimestamp (ms)
                    let timestampDelta = readZigzagVarlong(data, at: &pos)
                    let offsetDelta = readZigzagVarint(data, at: &pos)

                    let keyLen = readZigzagVarint(data, at: &pos)
                    var keyStr: String? = nil
                    if keyLen > 0 {
                        let end = min(pos + keyLen, data.count)
                        keyStr = String(bytes: data[pos..<end], encoding: .utf8)
                        pos += keyLen
                    }

                    let valueLen = readZigzagVarint(data, at: &pos)
                    var valueStr = ""
                    if valueLen > 0 {
                        let end = min(pos + valueLen, data.count)
                        valueStr = String(bytes: data[pos..<end], encoding: .utf8) ?? ""
                        pos += valueLen
                    }

                    // Parse headers
                    var parsedHeaders: [(name: String, value: String)] = []
                    let headersCount = readZigzagVarint(data, at: &pos)
                    for _ in 0..<max(0, headersCount) {
                        let hKeyLen = readZigzagVarint(data, at: &pos)
                        var hKeyStr = ""
                        if hKeyLen > 0 {
                            let end = min(pos + hKeyLen, data.count)
                            hKeyStr = String(bytes: data[pos..<end], encoding: .utf8) ?? ""
                            pos += hKeyLen
                        }
                        let hValLen = readZigzagVarint(data, at: &pos)
                        var hValStr = ""
                        if hValLen > 0 {
                            let end = min(pos + hValLen, data.count)
                            hValStr = String(bytes: data[pos..<end], encoding: .utf8) ?? ""
                            pos += hValLen
                        }
                        if !hKeyStr.isEmpty {
                            parsedHeaders.append((name: hKeyStr, value: hValStr))
                        }
                    }

                    let msgOffset = baseOffset + Int64(offsetDelta)
                    let timestamp = firstTimestamp >= 0 ? firstTimestamp + timestampDelta : nil
                    messages.append(FetchedMessage(offset: msgOffset, timestamp: timestamp, key: keyStr, value: valueStr, headers: parsedHeaders))

                    pos = recEnd
                    if messages.count >= limit { break }
                }
            } else {
                // Old message format (magic 0/1) — skip entire batch
                logger.debug("Old message format magic=\(magic), skipping batch")
            }

            pos = batchEnd
        }

        logger.debug("parseFetchResponse: \(messages.count) messages from topic=\(topic) partition=\(partition)")
        return messages
    }

    // MARK: - Varint helpers

    private func readZigzagVarint(_ data: Data, at pos: inout Int) -> Int {
        var raw = 0
        var shift = 0
        while pos < data.count {
            let byte = Int(data[pos]); pos += 1
            raw |= (byte & 0x7F) << shift
            if (byte & 0x80) == 0 { break }
            shift += 7
        }
        return (raw >> 1) ^ -(raw & 1)
    }

    private func readZigzagVarlong(_ data: Data, at pos: inout Int) -> Int64 {
        var raw: Int64 = 0
        var shift = 0
        while pos < data.count {
            let byte = Int64(data[pos]); pos += 1
            raw |= (byte & 0x7F) << shift
            if (byte & 0x80) == 0 { break }
            shift += 7
        }
        return (raw >> 1) ^ -(raw & 1)
    }

    // MARK: - Helpers

    private func parseFirstServer(_ servers: String) throws -> (String, Int) {
        let first = servers.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces) ?? servers
        let parts = first.components(separatedBy: ":")
        let host = parts[0].trimmingCharacters(in: .whitespaces)
        guard !host.isEmpty else { throw KafkaProtocolError.invalidConfiguration }
        let port: Int
        if parts.count > 1 {
            guard let p = Int(parts[1]), (1...65535).contains(p) else {
                throw KafkaProtocolError.invalidPort
            }
            port = p
        } else {
            port = 9092
        }
        return (host, port)
    }
}

// MARK: - Fetched message model

struct FetchedMessage {
    let offset: Int64
    let timestamp: Int64?   // milliseconds since epoch, nil if unavailable
    let key: String?
    let value: String
    let headers: [(name: String, value: String)]
}

// MARK: - Errors

enum KafkaProtocolError: Error, LocalizedError {
    case invalidConfiguration
    case invalidPort
    case connectionFailed(String)
    case connectionCancelled
    case incompleteResponse
    case invalidResponseLength
    case sendFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration: return "Неверная конфигурация брокеров"
        case .invalidPort: return "Неверный порт (допустимо 1–65535)"
        case .connectionFailed(let msg): return "Ошибка подключения: \(msg)"
        case .connectionCancelled: return "Соединение прервано"
        case .incompleteResponse: return "Неполный ответ от брокера"
        case .invalidResponseLength: return "Неверная длина ответа"
        case .sendFailed(let err): return "Ошибка отправки данных: errno \(err)"
        }
    }
}

// MARK: - Data extensions

private extension Data {
    func readInt32(at offset: Int) -> Int32 {
        guard offset + 4 <= count else { return 0 }
        var value: Int32 = 0
        _ = Swift.withUnsafeMutableBytes(of: &value) { self.copyBytes(to: $0, from: offset..<(offset + 4)) }
        return Int32(bigEndian: value)
    }

    func readInt16(at offset: Int) -> Int16 {
        guard offset + 2 <= count else { return 0 }
        var value: Int16 = 0
        _ = Swift.withUnsafeMutableBytes(of: &value) { self.copyBytes(to: $0, from: offset..<(offset + 2)) }
        return Int16(bigEndian: value)
    }

    func readInt64(at offset: Int) -> Int64 {
        guard offset + 8 <= count else { return 0 }
        var value: Int64 = 0
        _ = Swift.withUnsafeMutableBytes(of: &value) { self.copyBytes(to: $0, from: offset..<(offset + 8)) }
        return Int64(bigEndian: value)
    }

    mutating func appendInt8(_ value: Int8) {
        append(UInt8(bitPattern: value))
    }

    mutating func appendInt16(_ value: Int16) {
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    mutating func appendInt32(_ value: Int32) {
        append(UInt8(truncatingIfNeeded: value >> 24))
        append(UInt8(truncatingIfNeeded: value >> 16))
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    mutating func appendInt64(_ value: Int64) {
        append(UInt8(truncatingIfNeeded: value >> 56))
        append(UInt8(truncatingIfNeeded: value >> 48))
        append(UInt8(truncatingIfNeeded: value >> 40))
        append(UInt8(truncatingIfNeeded: value >> 32))
        append(UInt8(truncatingIfNeeded: value >> 24))
        append(UInt8(truncatingIfNeeded: value >> 16))
        append(UInt8(truncatingIfNeeded: value >> 8))
        append(UInt8(truncatingIfNeeded: value))
    }

    mutating func appendKafkaString(_ s: String) {
        let bytes = s.utf8
        appendInt16(Int16(bytes.count))
        append(contentsOf: bytes)
    }
}
