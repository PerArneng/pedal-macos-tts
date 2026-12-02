import Foundation
import Network
import PedalMacOSTTSInterfaces

/// A UDP listener bound to 127.0.0.1 only, so other machines cannot make this one talk.
public actor NetworkDatagramListener: DatagramListener {
    private let queue = DispatchQueue(label: "pedal-macos-tts.udp")
    private var listener: NWListener?
    private var connections: [NWConnection] = []

    public init() {}

    public func start(port: UInt16, onDatagram: @escaping @Sendable (Data) -> Void) async throws {
        await stop()
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { throw ListenerError.invalidPort(port) }
        let parameters = NWParameters.udp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        parameters.allowLocalEndpointReuse = false
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            Task { await self?.accept(connection, onDatagram: onDatagram) }
        }
        self.listener = listener
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let once = ResumeOnce(continuation)
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready: once.resume()
                case .failed(let error), .waiting(let error): once.resume(throwing: error)
                case .cancelled: once.resume(throwing: ListenerError.cancelled)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    public func stop() async {
        connections.forEach { $0.cancel() }
        connections.removeAll()
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
    }

    private func accept(_ connection: NWConnection, onDatagram: @escaping @Sendable (Data) -> Void) {
        guard listener != nil else {
            connection.cancel()
            return
        }
        connections.append(connection)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: Task { await self?.forget(connection) }
            default: break
            }
        }
        connection.start(queue: queue)
        Self.receive(on: connection, onDatagram: onDatagram)
    }

    private func forget(_ connection: NWConnection) {
        connections.removeAll { $0 === connection }
    }

    /// UDP "connections" are per sender; each delivers whole datagrams until it is cancelled.
    private nonisolated static func receive(on connection: NWConnection,
                                            onDatagram: @escaping @Sendable (Data) -> Void) {
        connection.receiveMessage { data, _, _, error in
            if let data, !data.isEmpty { onDatagram(data) }
            if error == nil, connection.state != .cancelled {
                receive(on: connection, onDatagram: onDatagram)
            }
        }
    }

    public enum ListenerError: Error, LocalizedError {
        case invalidPort(UInt16)
        case cancelled

        public var errorDescription: String? {
            switch self {
            case .invalidPort(let port): "invalid port \(port)"
            case .cancelled: "listener cancelled"
            }
        }
    }
}

/// Resumes a continuation at most once; Network may report several state changes.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func resume() {
        take()?.resume()
    }

    func resume(throwing error: Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Void, Error>? {
        lock.withLock {
            defer { continuation = nil }
            return continuation
        }
    }
}
