import Foundation
import PedalMacOSTTSInterfaces

/// Files and folders in a dictionary. Writing a file creates its parent folders, like `LocalFileSystem`.
final class InMemoryFileSystem: FileSystem, @unchecked Sendable {
    private let lock = NSLock()
    private var files: [String: Data] = [:]
    private var folders: Set<String> = []
    private var executables: Set<String> = []

    func fileExists(at url: URL) -> Bool {
        lock.withLock { files[url.standardizedFileURL.path] != nil || folders.contains(url.standardizedFileURL.path) }
    }

    func read(_ url: URL) throws -> Data {
        guard let data = lock.withLock({ files[url.standardizedFileURL.path] }) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        return data
    }

    func write(_ data: Data, to url: URL) throws {
        lock.withLock {
            var parent = url.standardizedFileURL.deletingLastPathComponent()
            while parent.path != "/" {
                folders.insert(parent.path)
                parent = parent.deletingLastPathComponent()
            }
            files[url.standardizedFileURL.path] = data
        }
    }

    func setExecutable(_ url: URL) throws {
        let path = url.standardizedFileURL.path
        try lock.withLock {
            guard files[path] != nil else { throw CocoaError(.fileNoSuchFile) }
            executables.insert(path)
        }
    }

    func isExecutable(at path: String) -> Bool {
        lock.withLock { executables.contains(path) }
    }

    func remove(_ url: URL) throws {
        let path = url.standardizedFileURL.path
        try lock.withLock {
            guard files[path] != nil || folders.contains(path) else { throw CocoaError(.fileNoSuchFile) }
            files[path] = nil
            executables.remove(path)
            folders.remove(path)
            files = files.filter { !$0.key.hasPrefix(path + "/") }
            executables = executables.filter { !$0.hasPrefix(path + "/") }
            folders = folders.filter { !$0.hasPrefix(path + "/") }
        }
    }

    func contentsOfDirectory(at url: URL) throws -> [URL] {
        let path = url.standardizedFileURL.path
        return try lock.withLock {
            guard folders.contains(path) else { throw CocoaError(.fileReadNoSuchFile) }
            let children = (Array(files.keys) + Array(folders)).filter {
                $0.hasPrefix(path + "/") && !$0.dropFirst(path.count + 1).contains("/")
            }
            return children.map { URL(fileURLWithPath: $0) }
        }
    }

    func text(at path: String) -> String? {
        lock.withLock { files[path].map { String(decoding: $0, as: UTF8.self) } }
    }
}
