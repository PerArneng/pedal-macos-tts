/// Produces the skill's files (`SKILL.md` and any bundled helper scripts) for the server's current port.
public protocol SkillRenderer: Sendable {
    var skillName: String { get }
    func render(port: UInt16, skillDirectory: String) -> String
    func renderFiles(port: UInt16, skillDirectory: String) -> [SkillFile]
}

public extension SkillRenderer {
    func render(port: UInt16) -> String {
        render(port: port, skillDirectory: "~/.claude/skills/\(skillName)")
    }

    func renderFiles(port: UInt16) -> [SkillFile] {
        renderFiles(port: port, skillDirectory: "~/.claude/skills/\(skillName)")
    }

    func renderFiles(port: UInt16, skillDirectory: String) -> [SkillFile] {
        [SkillFile(relativePath: "SKILL.md", content: render(port: port, skillDirectory: skillDirectory))]
    }
}
