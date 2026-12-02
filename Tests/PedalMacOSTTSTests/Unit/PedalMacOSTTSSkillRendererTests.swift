import PedalMacOSTTSModules
import Testing

struct PedalMacOSTTSSkillRendererTests {
    let renderer = PedalMacOSTTSSkillRenderer()

    @Test func rendersFrontmatterNamedAfterTheSkill() {
        let skill = renderer.render(port: 7499)
        #expect(skill.hasPrefix("---\nname: pedal-macos-tts\ndescription: "))
        #expect(renderer.skillName == "pedal-macos-tts")
    }

    @Test func everyExampleUsesThePortAndNoPlaceholderIsLeft() {
        let skill = renderer.render(port: 9123)
        #expect(!skill.contains("{{PORT}}"))
        #expect(!skill.contains("7499"))
        let sends = skill.components(separatedBy: "\n").filter { $0.contains("127.0.0.1") }
        #expect(sends.count >= 3)
        #expect(sends.allSatisfy { $0.contains("9123") })
    }

    @Test func rendersExecutablePythonCLIScriptWithPort() {
        let files = renderer.renderFiles(port: 9123, skillDirectory: "~/.codex/skills/pedal-macos-tts")
        let skill = files.first { $0.relativePath == "SKILL.md" }
        let script = files.first { $0.relativePath == "scripts/speak.py" }
        #expect(skill?.content.contains("~/.codex/skills/pedal-macos-tts/scripts/speak.py") == true)
        #expect(skill?.content.contains("{{SKILL_DIR}}") == false)
        #expect(script != nil)
        #expect(script?.executable == true)
        #expect(script?.content.contains("DEFAULT_PORT = 9123") == true)
        #expect(script?.content.contains("{{PORT}}") == false)
    }

    @Test func listsAllVoices() {
        let skill = renderer.render(port: 7499)
        for voice in KokoroVoiceCatalog().voices {
            #expect(skill.contains(voice.id), "missing \(voice.id)")
        }
    }
}
