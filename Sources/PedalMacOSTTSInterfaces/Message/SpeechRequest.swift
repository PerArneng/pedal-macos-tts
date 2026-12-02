/// What a datagram asked to have spoken; `nil` fields fall back to the settings.
public struct SpeechRequest: Sendable, Equatable {
    public var text: String
    public var voice: String?
    public var speed: Double?

    public init(text: String, voice: String? = nil, speed: Double? = nil) {
        self.text = text
        self.voice = voice
        self.speed = speed
    }
}
