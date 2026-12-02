import Foundation

/// The facade every frontend calls. All behaviour of the app hangs off this.
@MainActor
public protocol Engine: AnyObject {
    var status: ServerStatus { get }
    var settings: SpeechSettings { get }
    var voiceGroups: [VoiceGroup] { get }
    var usageExamples: [UsageExample] { get }
    var skillStatus: SkillStatus { get }
    /// Where the Claude Code skill is installed, `~/.claude/skills/pedal-macos-tts`.
    var skillDirectory: URL { get }
    /// Supported agent skill targets (Claude Code, Codex, Antigravity CLI).
    var skillTargets: [SkillTarget] { get }
    /// Recent spoken TTS entries, newest first, for the Live View.
    var speechLog: [SpeechLogEntry] { get }

    /// Applies the persisted settings at launch (turns the server on if it was on).
    func start() async
    func setEnabled(_ enabled: Bool) async
    func setVoice(_ voiceID: String)
    func setSpeed(_ speed: Double)
    func setQueueDelay(_ delay: Double) async
    /// Saves the port and, when the server is on, reopens the listener on it.
    func setPort(_ port: UInt16) async
    /// Speaks text with the current settings, as if it had arrived over UDP.
    func speak(_ text: String) async
    func stopSpeaking() async

    /// Compares all installed skills with the bundled version for the current port.
    func refreshSkillStatus()
    func skillStatus(for target: SkillTarget) -> SkillStatus
    func skillDirectory(for target: SkillTarget) -> URL
    /// Installs the skill for a target, or overwrites a copy that differs.
    func installSkill(for target: SkillTarget)
    func uninstallSkill(for target: SkillTarget)
    /// Convenience methods targeting Claude Code.
    func installSkill()
    func uninstallSkill()
}
