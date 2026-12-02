/// A single file belonging to an installed skill bundle.
public struct SkillFile: Sendable, Equatable {
    public let relativePath: String
    public let content: String
    public let executable: Bool

    public init(relativePath: String, content: String, executable: Bool = false) {
        self.relativePath = relativePath
        self.content = content
        self.executable = executable
    }
}
