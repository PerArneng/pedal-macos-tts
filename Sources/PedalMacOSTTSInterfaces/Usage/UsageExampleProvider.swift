/// Produces the usage snippets for a port.
public protocol UsageExampleProvider: Sendable {
    func examples(port: UInt16) -> [UsageExample]
}
