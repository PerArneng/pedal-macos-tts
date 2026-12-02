/// The user's persisted settings.
public struct SpeechSettings: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var voice: String
    public var speed: Double
    public var port: UInt16

    public init(enabled: Bool, voice: String, speed: Double, port: UInt16) {
        self.enabled = enabled
        self.voice = voice
        self.speed = speed
        self.port = port
    }

    public static let defaults = SpeechSettings(enabled: true, voice: "af_heart", speed: 1.0, port: 7499)
    public static let speedRange: ClosedRange<Double> = 0.5...2.0
    public static let portRange: ClosedRange<UInt16> = 1024...65535
}
