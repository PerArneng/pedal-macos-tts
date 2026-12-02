/// Suspends for a duration. An edge, so delays and timeouts never sleep in tests.
public protocol Sleeper: Sendable {
    func sleep(for duration: Duration) async throws
}
