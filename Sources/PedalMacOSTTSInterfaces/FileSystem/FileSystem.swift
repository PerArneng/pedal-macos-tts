import Foundation

/// Reads and writes files. An edge.
public protocol FileSystem: Sendable {
    func fileExists(at url: URL) -> Bool
    func read(_ url: URL) throws -> Data
    /// Writes atomically, creating missing parent folders.
    func write(_ data: Data, to url: URL) throws
    /// Marks a file executable (chmod 0755).
    func setExecutable(_ url: URL) throws
    func remove(_ url: URL) throws
    /// The entries of a folder, including hidden ones.
    func contentsOfDirectory(at url: URL) throws -> [URL]
}
