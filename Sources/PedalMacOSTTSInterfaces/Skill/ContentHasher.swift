import Foundation

/// Fingerprints content, to tell whether two files are the same.
public protocol ContentHasher: Sendable {
    /// Lowercase hex digest.
    func hexDigest(of data: Data) -> String
}
