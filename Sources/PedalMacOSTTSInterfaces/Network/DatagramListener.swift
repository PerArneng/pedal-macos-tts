import Foundation

/// Receives UDP datagrams on a loopback port. An edge: opens a socket.
public protocol DatagramListener: Sendable {
    /// Starts listening and returns once the port is open. Throws if it cannot be opened (for example in use).
    func start(port: UInt16, onDatagram: @escaping @Sendable (Data) -> Void) async throws
    /// Closes the port. Safe to call when not started.
    func stop() async
}
