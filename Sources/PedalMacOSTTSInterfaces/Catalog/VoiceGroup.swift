/// The voices of one language, for grouped pickers.
public struct VoiceGroup: Sendable, Equatable, Identifiable {
    public var language: String
    public var voices: [Voice]

    public init(language: String, voices: [Voice]) {
        self.language = language
        self.voices = voices
    }

    public var id: String { language }
}
