/// One selectable voice.
public struct Voice: Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var language: String
    public var isFemale: Bool

    public init(id: String, name: String, language: String, isFemale: Bool) {
        self.id = id
        self.name = name
        self.language = language
        self.isFemale = isFemale
    }
}
