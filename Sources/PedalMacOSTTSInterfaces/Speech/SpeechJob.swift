/// A request to speak text with a resolved voice and speed.
public struct SpeechJob: Sendable, Equatable {
    public var text: String
    public var voice: String
    public var speed: Double

    public init(text: String, voice: String, speed: Double) {
        self.text = text
        self.voice = voice
        self.speed = speed
    }
}
