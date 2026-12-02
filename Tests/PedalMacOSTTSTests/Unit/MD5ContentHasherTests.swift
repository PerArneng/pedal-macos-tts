import Foundation
import PedalMacOSTTSModules
import Testing

struct MD5ContentHasherTests {
    @Test func matchesReferenceDigests() {
        let hasher = MD5ContentHasher()
        #expect(hasher.hexDigest(of: Data()) == "d41d8cd98f00b204e9800998ecf8427e")
        #expect(hasher.hexDigest(of: Data("The quick brown fox jumps over the lazy dog".utf8))
            == "9e107d9d372bb6826bd81d3542a419d6")
    }
}
