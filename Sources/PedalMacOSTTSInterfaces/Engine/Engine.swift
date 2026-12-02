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

    /// Applies the persisted settings at launch (turns the server on if it was on).
    func start() async
    func setEnabled(_ enabled: Bool) async
    func setVoice(_ voiceID: String)
    func setSpeed(_ speed: Double)
    /// Saves the port and, when the server is on, reopens the listener on it.
    func setPort(_ port: UInt16) async
    /// Speaks text with the current settings, as if it had arrived over UDP.
    func speak(_ text: String) async
    func stopSpeaking() async

    /// Compares the installed skill with the bundled one for the current port.
    func refreshSkillStatus()
    /// Installs the skill, or overwrites a copy that differs.
    func installSkill()
    func uninstallSkill()
}
