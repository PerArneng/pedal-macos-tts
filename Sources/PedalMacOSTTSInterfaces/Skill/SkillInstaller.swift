import Foundation

/// Installs, compares and removes the bundled Claude Code skill.
public protocol SkillInstaller: Sendable {
    /// The skill's folder, `~/.claude/skills/<name>`.
    var skillDirectory: URL { get }
    func status(port: UInt16) throws -> SkillStatus
    func install(port: UInt16) throws
    /// Removes the skill's `SKILL.md`, and its folder when nothing else is left in it.
    func uninstall() throws
}
