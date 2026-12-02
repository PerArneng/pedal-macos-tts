import Foundation
import PedalMacOSTTSInterfaces

/// Buffers and reorders multi-packet UDP messages carrying the prefix `msg_<hex>-num_<index>_<total>:`.
///
/// Incomplete messages are discarded if all parts do not arrive within `timeoutSeconds` (default 3 s).
/// Datagrams without a valid prefix pass through unchanged.
public actor DefaultPacketReassembler: PacketReassembler {
    private struct Buffer {
        let id: String
        let total: Int
        let createdAt: Date
        var parts: [Int: Data]
        var timeoutTask: Task<Void, Never>?
    }

    private struct Header {
        let id: String
        let index: Int
        let total: Int
        let payloadOffset: Int
    }

    private static let maxParts = 10_000
    private static let maxHeaderBytes = 64

    private let clock: any Clock
    private let sleeper: any Sleeper
    private let logger: any Logger
    private let timeoutSeconds: TimeInterval

    private var buffers: [String: Buffer] = [:]

    public init(
        clock: any Clock,
        sleeper: any Sleeper,
        logger: any Logger,
        timeoutSeconds: TimeInterval = 3.0
    ) {
        self.clock = clock
        self.sleeper = sleeper
        self.logger = logger
        self.timeoutSeconds = timeoutSeconds
    }

    public func ingest(_ datagram: Data) async -> Data? {
        purgeExpired()

        guard let header = Self.parseHeader(datagram) else {
            return datagram
        }

        guard header.total >= 1, header.total <= Self.maxParts,
              header.index >= 1, header.index <= header.total else {
            logger.log(.warning, "packet ignored invalid index=\(header.index) total=\(header.total) id=\(header.id)")
            return nil
        }

        let payload = datagram.subdata(in: header.payloadOffset..<datagram.count)
        if header.total == 1 {
            return payload
        }

        let now = clock.now()
        if var existing = buffers[header.id] {
            guard existing.total == header.total else {
                logger.log(.warning, "packet ignored mismatched total=\(header.total) expected=\(existing.total) id=\(header.id)")
                return nil
            }
            existing.parts[header.index] = payload
            if existing.parts.count == existing.total {
                existing.timeoutTask?.cancel()
                buffers.removeValue(forKey: header.id)
                return Self.assemble(existing.parts, total: existing.total)
            }
            buffers[header.id] = existing
            return nil
        }

        let id = header.id
        let timeout = timeoutSeconds
        let sleeper = sleeper
        let timeoutTask = Task { [weak self] in
            do {
                try await sleeper.sleep(for: .seconds(timeout))
            } catch {
                return
            }
            await self?.expire(id: id, createdAt: now)
        }
        buffers[id] = Buffer(
            id: id,
            total: header.total,
            createdAt: now,
            parts: [header.index: payload],
            timeoutTask: timeoutTask
        )
        return nil
    }

    public func reset() async {
        for buffer in buffers.values {
            buffer.timeoutTask?.cancel()
        }
        buffers.removeAll()
    }

    /// Exposed for tests to verify expired buffers were cleaned up.
    public var pendingMessageCount: Int { buffers.count }

    private func expire(id: String, createdAt: Date) {
        guard let buffer = buffers[id], buffer.createdAt == createdAt else { return }
        buffers.removeValue(forKey: id)
        logger.log(.warning, "packet message timed out id=\(id) received=\(buffer.parts.count)/\(buffer.total)")
    }

    private func purgeExpired() {
        let now = clock.now()
        let expiredIDs = buffers.compactMap { id, buffer -> String? in
            now.timeIntervalSince(buffer.createdAt) >= timeoutSeconds ? id : nil
        }
        for id in expiredIDs {
            if let buffer = buffers.removeValue(forKey: id) {
                buffer.timeoutTask?.cancel()
                logger.log(.warning, "packet message expired id=\(id) received=\(buffer.parts.count)/\(buffer.total)")
            }
        }
    }

    private static func assemble(_ parts: [Int: Data], total: Int) -> Data {
        var combined = Data()
        for index in 1...total {
            if let chunk = parts[index] {
                combined.append(chunk)
            }
        }
        return combined
    }

    /// Parses `msg_<hex>-num_<index>_<total>:` at the start of `datagram`.
    private static func parseHeader(_ datagram: Data) -> Header? {
        let prefixBytes: [UInt8] = [0x6D, 0x73, 0x67, 0x5F] // "msg_"
        guard datagram.count > prefixBytes.count else { return nil }
        for (i, byte) in prefixBytes.enumerated() where datagram[datagram.startIndex + i] != byte {
            return nil
        }

        let searchEnd = min(datagram.count, maxHeaderBytes)
        let slice = datagram.subdata(in: 0..<searchEnd)
        guard let colonIndex = slice.firstIndex(of: 0x3A) else { return nil } // ':'
        guard let headerString = String(data: slice.subdata(in: 0..<colonIndex), encoding: .ascii) else {
            return nil
        }

        // Expected: msg_<hex>-num_<index>_<total>
        guard headerString.hasPrefix("msg_") else { return nil }
        let afterMsg = headerString.dropFirst(4)
        guard let numRange = afterMsg.range(of: "-num_") else { return nil }

        let idPart = afterMsg[..<numRange.lowerBound]
        guard !idPart.isEmpty, idPart.count <= 32, idPart.allSatisfy(\.isHexDigit) else { return nil }

        let countsPart = afterMsg[numRange.upperBound...]
        let pieces = countsPart.split(separator: "_", omittingEmptySubsequences: false)
        guard pieces.count == 2,
              let index = Int(pieces[0]),
              let total = Int(pieces[1]) else {
            return nil
        }

        return Header(
            id: idPart.lowercased(),
            index: index,
            total: total,
            payloadOffset: colonIndex + 1
        )
    }
}
