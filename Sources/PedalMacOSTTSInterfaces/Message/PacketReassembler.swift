import Foundation

/// Reassembles multi-packet UDP messages (`msg_<hex>-num_<index>_<total>:<payload>`) in order, discarding
/// incomplete messages after a timeout. Unprefixed datagrams pass through immediately.
public protocol PacketReassembler: Sendable {
    func ingest(_ datagram: Data) async -> Data?
    /// Drops any buffered incomplete messages (e.g. when the server stops).
    func reset() async
}
