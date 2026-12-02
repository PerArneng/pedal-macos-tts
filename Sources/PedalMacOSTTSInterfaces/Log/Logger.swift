/// Writes log lines. An edge: the unified log.
public protocol Logger: Sendable {
    func log(_ level: LogLevel, _ message: String)
}
