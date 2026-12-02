/// A copyable snippet showing how to send text to the server.
public struct UsageExample: Sendable, Equatable, Identifiable {
    public var title: String
    public var code: String

    public init(title: String, code: String) {
        self.title = title
        self.code = code
    }

    public var id: String { title }
}
