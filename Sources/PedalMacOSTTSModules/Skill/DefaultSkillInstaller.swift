import Foundation
import PedalMacOSTTSInterfaces

/// Keeps `<skillsDirectory>/<name>/SKILL.md` in step with the rendered skill, comparing by digest.
public struct DefaultSkillInstaller: SkillInstaller {
    private let fileSystem: any FileSystem
    private let hasher: any ContentHasher
    private let renderer: any SkillRenderer
    public let skillDirectory: URL

    public init(fileSystem: any FileSystem, hasher: any ContentHasher, renderer: any SkillRenderer,
                skillsDirectory: URL) {
        self.fileSystem = fileSystem
        self.hasher = hasher
        self.renderer = renderer
        self.skillDirectory = skillsDirectory.appendingPathComponent(renderer.skillName, isDirectory: true)
    }

    private var skillFile: URL { skillDirectory.appendingPathComponent("SKILL.md") }

    public func status(port: UInt16) throws -> SkillStatus {
        guard fileSystem.fileExists(at: skillFile) else { return .notInstalled }
        let installed = hasher.hexDigest(of: try fileSystem.read(skillFile))
        let bundled = hasher.hexDigest(of: Data(renderer.render(port: port).utf8))
        return installed == bundled ? .upToDate : .differs
    }

    public func install(port: UInt16) throws {
        try fileSystem.write(Data(renderer.render(port: port).utf8), to: skillFile)
    }

    public func uninstall() throws {
        if fileSystem.fileExists(at: skillFile) {
            try fileSystem.remove(skillFile)
        }
        if fileSystem.fileExists(at: skillDirectory), try fileSystem.contentsOfDirectory(at: skillDirectory).isEmpty {
            try fileSystem.remove(skillDirectory)
        }
    }
}
