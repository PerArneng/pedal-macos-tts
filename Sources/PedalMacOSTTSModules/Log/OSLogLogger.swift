import os
import PedalMacOSTTSInterfaces

/// Writes to the unified log (info is written as notice so `log show` keeps it): `log stream --predicate 'subsystem == "<subsystem>"'`.
public struct OSLogLogger: PedalMacOSTTSInterfaces.Logger {
    private let logger: os.Logger

    public init(subsystem: String, category: String = "server") {
        logger = os.Logger(subsystem: subsystem, category: category)
    }

    public func log(_ level: LogLevel, _ message: String) {
        switch level {
        case .debug: logger.debug("\(message, privacy: .public)")
        case .info: logger.notice("\(message, privacy: .public)")
        case .warning: logger.warning("\(message, privacy: .public)")
        case .error: logger.error("\(message, privacy: .public)")
        }
    }
}
