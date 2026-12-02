import Foundation
import PedalMacOSTTSInterfaces

/// Records start/stop and lets the test deliver datagrams by hand.
actor ManualDatagramListener: DatagramListener {
    private(set) var startedPorts: [UInt16] = []
    private(set) var stopCount = 0
    private(set) var openPort: UInt16?
    private var handler: (@Sendable (Data) -> Void)?
    private var failingPorts: Set<UInt16> = []

    func failOnPort(_ port: UInt16) {
        failingPorts.insert(port)
    }

    func start(port: UInt16, onDatagram: @escaping @Sendable (Data) -> Void) async throws {
        startedPorts.append(port)
        if failingPorts.contains(port) { throw URLError(.cannotConnectToHost) }
        openPort = port
        handler = onDatagram
    }

    func stop() async {
        stopCount += 1
        openPort = nil
        handler = nil
    }

    /// Delivers a datagram as the network would; returns false when the port is closed.
    @discardableResult
    func deliver(_ text: String) -> Bool {
        guard let handler else { return false }
        handler(Data(text.utf8))
        return true
    }
}
