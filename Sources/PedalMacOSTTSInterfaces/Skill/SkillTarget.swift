/// An agent client whose personal skills directory the app can install into.
public enum SkillTarget: String, Sendable, Equatable, Hashable, CaseIterable, Identifiable {
    case claudeCode = "claude-code"
    case codex = "codex"
    case antigravity = "antigravity"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .antigravity: "Antigravity CLI"
        }
    }

    /// Path relative to the user's home directory for this agent's skills folder.
    public var relativeSkillsPath: String {
        switch self {
        case .claudeCode: ".claude/skills"
        case .codex: ".codex/skills"
        case .antigravity: ".gemini/config/skills"
        }
    }
}
