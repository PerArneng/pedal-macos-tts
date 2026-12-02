import Foundation
import PedalMacOSTTSInterfaces
import PedalMacOSTTSModules
import Testing

struct DefaultSkillInstallerTests {
    let fileSystem = InMemoryFileSystem()
    let skills = URL(fileURLWithPath: "/home/me/.claude/skills")
    let installer: DefaultSkillInstaller

    init() {
        installer = DefaultSkillInstaller(fileSystem: fileSystem, hasher: MD5ContentHasher(),
                                          renderer: PedalMacOSTTSSkillRenderer(), skillsDirectory: skills)
    }

    @Test func missingSkillIsNotInstalled() throws {
        #expect(try installer.status(port: 7499) == .notInstalled)
        #expect(installer.skillDirectory.path == "/home/me/.claude/skills/pedal-macos-tts")
    }

    @Test func installWritesTheRenderedSkillAndExecutableScript() throws {
        try installer.install(port: 7499)
        #expect(fileSystem.text(at: "/home/me/.claude/skills/pedal-macos-tts/SKILL.md") == PedalMacOSTTSSkillRenderer().render(port: 7499))
        #expect(fileSystem.text(at: "/home/me/.claude/skills/pedal-macos-tts/scripts/speak.py")?.contains("DEFAULT_PORT = 7499") == true)
        #expect(fileSystem.isExecutable(at: "/home/me/.claude/skills/pedal-macos-tts/scripts/speak.py"))
        #expect(try installer.status(port: 7499) == .upToDate)
    }

    @Test func missingOrEditedScriptMakesStatusDiffer() throws {
        try installer.install(port: 7499)
        try fileSystem.remove(skills.appendingPathComponent("pedal-macos-tts/scripts/speak.py"))
        #expect(try installer.status(port: 7499) == .differs)
        try installer.install(port: 7499)
        #expect(try installer.status(port: 7499) == .upToDate)
    }

    @Test func anEditedCopyDiffersAndUpdateRestoresIt() throws {
        try installer.install(port: 7499)
        try fileSystem.write(Data("my own edit".utf8), to: skills.appendingPathComponent("pedal-macos-tts/SKILL.md"))
        #expect(try installer.status(port: 7499) == .differs)
        try installer.install(port: 7499)
        #expect(try installer.status(port: 7499) == .upToDate)
    }

    @Test func aPortChangeMakesTheInstalledCopyDiffer() throws {
        try installer.install(port: 7499)
        #expect(try installer.status(port: 8000) == .differs)
    }

    @Test func uninstallRemovesTheFolderWhenEmpty() throws {
        try installer.install(port: 7499)
        try installer.uninstall()
        #expect(try installer.status(port: 7499) == .notInstalled)
        #expect(!fileSystem.fileExists(at: installer.skillDirectory))
        #expect(fileSystem.fileExists(at: skills))
    }

    @Test func uninstallKeepsFilesTheUserAdded() throws {
        try installer.install(port: 7499)
        let notes = skills.appendingPathComponent("pedal-macos-tts/notes.md")
        try fileSystem.write(Data("mine".utf8), to: notes)
        try installer.uninstall()
        #expect(try installer.status(port: 7499) == .notInstalled)
        #expect(fileSystem.fileExists(at: notes))
    }

    @Test func uninstallWhenNotInstalledIsANoOp() throws {
        try installer.uninstall()
        #expect(try installer.status(port: 7499) == .notInstalled)
    }
}
