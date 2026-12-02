import Foundation

/// Supplies the current wall-clock time. An edge, so timestamps and timeouts are deterministic in tests.
public protocol Clock: Sendable {
    func now() -> Date
}
