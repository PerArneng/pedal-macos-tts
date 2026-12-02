/// The user's persisted settings.
public struct SpeechSettings: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var voice: String
    public var speed: Double
    public var port: UInt16
    /// Pause in seconds inserted between consecutive queued messages.
    public var queueDelay: Double

    public init(enabled: Bool, voice: String, speed: Double, port: UInt16, queueDelay: Double = 0.5) {
        self.enabled = enabled
        self.voice = voice
        self.speed = speed
        self.port = port
        self.queueDelay = queueDelay
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        voice = try container.decode(String.self, forKey: .voice)
        speed = try container.decode(Double.self, forKey: .speed)
        port = try container.decode(UInt16.self, forKey: .port)
        queueDelay = try container.decodeIfPresent(Double.self, forKey: .queueDelay) ?? Self.defaults.queueDelay
    }

    public static let defaults = SpeechSettings(
        enabled: true,
        voice: "af_heart",
        speed: 1.0,
        port: 7499,
        queueDelay: 0.5
    )
    public static let speedRange: ClosedRange<Double> = 0.5...2.0
    public static let portRange: ClosedRange<UInt16> = 1024...65535
    public static let queueDelayRange: ClosedRange<Double> = 0.0...5.0
}
