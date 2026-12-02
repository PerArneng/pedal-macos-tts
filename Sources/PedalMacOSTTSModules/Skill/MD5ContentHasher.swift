import CryptoKit
import Foundation
import PedalMacOSTTSInterfaces

/// MD5, used only to compare file contents, never for security.
public struct MD5ContentHasher: ContentHasher {
    public init() {}

    public func hexDigest(of data: Data) -> String {
        Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
