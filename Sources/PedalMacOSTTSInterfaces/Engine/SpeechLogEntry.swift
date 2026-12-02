import Foundation

/// A spoken TTS message recorded for the Live View.
public struct SpeechLogEntry: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let timestamp: Date
    public let text: String
    public let voice: String
    public let speed: Double

    public init(id: UUID = UUID(), timestamp: Date, text: String, voice: String, speed: Double) {
        self.id = id
        self.timestamp = timestamp
        self.text = text
        self.voice = voice
        self.speed = speed
    }
}
