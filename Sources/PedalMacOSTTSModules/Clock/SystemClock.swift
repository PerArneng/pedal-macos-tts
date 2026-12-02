import Foundation
import PedalMacOSTTSInterfaces

/// Production wall-clock edge.
public struct SystemClock: Clock {
    public init() {}

    public func now() -> Date {
        Date()
    }
}
