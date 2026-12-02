/// The voices the synthesizer offers.
public protocol VoiceCatalog: Sendable {
    var voices: [Voice] { get }
    var groups: [VoiceGroup] { get }
    func voice(id: String) -> Voice?
}
