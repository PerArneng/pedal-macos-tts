/// Produces the skill's `SKILL.md` for the server's current port.
public protocol SkillRenderer: Sendable {
    var skillName: String { get }
    func render(port: UInt16) -> String
}
