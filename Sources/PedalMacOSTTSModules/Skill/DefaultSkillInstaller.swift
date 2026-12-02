import Foundation
import PedalMacOSTTSInterfaces

/// Keeps `<skillsDirectory>/<name>/` (including `SKILL.md` and bundled scripts) in step with the rendered skill,
/// comparing every bundled file by digest.
public struct DefaultSkillInstaller: SkillInstaller {
    private let fileSystem: any FileSystem
    private let hasher: any ContentHasher
    private let renderer: any SkillRenderer
    public let skillDirectory: URL
    private let displaySkillDirectory: String

    public init(fileSystem: any FileSystem, hasher: any ContentHasher, renderer: any SkillRenderer,
                skillsDirectory: URL, displaySkillDirectory: String? = nil) {
        self.fileSystem = fileSystem
        self.hasher = hasher
        self.renderer = renderer
        let dir = skillsDirectory.appendingPathComponent(renderer.skillName, isDirectory: true)
        self.skillDirectory = dir
        self.displaySkillDirectory = displaySkillDirectory ?? "~/.claude/skills/\(renderer.skillName)"
    }

    private var skillFile: URL { skillDirectory.appendingPathComponent("SKILL.md") }

    public func status(port: UInt16) throws -> SkillStatus {
        guard fileSystem.fileExists(at: skillFile) else { return .notInstalled }
        for file in renderer.renderFiles(port: port, skillDirectory: displaySkillDirectory) {
            let url = url(for: file.relativePath)
            guard fileSystem.fileExists(at: url) else { return .differs }
            let installed = hasher.hexDigest(of: try fileSystem.read(url))
            let bundled = hasher.hexDigest(of: Data(file.content.utf8))
            if installed != bundled {
                return .differs
            }
        }
        return .upToDate
    }

    public func install(port: UInt16) throws {
        for file in renderer.renderFiles(port: port, skillDirectory: displaySkillDirectory) {
            let url = url(for: file.relativePath)
            try fileSystem.write(Data(file.content.utf8), to: url)
            if file.executable {
                try fileSystem.setExecutable(url)
            }
        }
    }

    public func uninstall() throws {
        var parentDirs: Set<URL> = []
        for file in renderer.renderFiles(port: 0, skillDirectory: displaySkillDirectory) {
            let fileURL = url(for: file.relativePath)
            if fileSystem.fileExists(at: fileURL) {
                try fileSystem.remove(fileURL)
            }
            let parent = fileURL.deletingLastPathComponent().standardizedFileURL
            if parent != skillDirectory.standardizedFileURL {
                parentDirs.insert(parent)
            }
        }
        for dir in parentDirs.sorted(by: { $0.path.count > $1.path.count }) {
            if fileSystem.fileExists(at: dir), try fileSystem.contentsOfDirectory(at: dir).isEmpty {
                try fileSystem.remove(dir)
            }
        }
        if fileSystem.fileExists(at: skillDirectory), try fileSystem.contentsOfDirectory(at: skillDirectory).isEmpty {
            try fileSystem.remove(skillDirectory)
        }
    }

    private func url(for relativePath: String) -> URL {
        relativePath.split(separator: "/").reduce(skillDirectory) { current, component in
            current.appendingPathComponent(String(component))
        }
    }
}
