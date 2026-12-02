/// What the server is doing, as shown in the menu bar.
public enum ServerStatus: Sendable, Equatable {
    case disabled
    case loading
    case listening(port: UInt16)
    case error(String)

    /// SF Symbol for the status bar icon.
    public var symbolName: String {
        switch self {
        case .disabled: "waveform.slash"
        case .loading: "hourglass"
        case .listening: "waveform"
        case .error: "waveform.badge.exclamationmark"
        }
    }

    public var title: String {
        switch self {
        case .disabled: "TTS server off"
        case .loading: "Loading voice model…"
        case .listening(let port): "Listening on UDP 127.0.0.1:\(port)"
        case .error(let message): "Error: \(message)"
        }
    }
}
