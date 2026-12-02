import PedalMacOSTTSModules
import Testing

struct DefaultUsageExampleProviderTests {
    @Test func everyExampleUsesThePort() {
        let examples = DefaultUsageExampleProvider().examples(port: 9123)
        #expect(examples.count >= 4)
        #expect(examples.allSatisfy { $0.code.contains("9123") })
        #expect(examples.allSatisfy { $0.code.contains("127.0.0.1") })
        #expect(Set(examples.map(\.id)).count == examples.count)
    }
}
