import Foundation
import PedalMacOSTTSInterfaces

final class RecordingLogger: Logger, @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [(LogLevel, String)] = []

    var lines: [String] { lock.withLock { entries.map { "\($0.0.rawValue) \($0.1)" } } }

    func log(_ level: LogLevel, _ message: String) {
        lock.withLock { entries.append((level, message)) }
    }
}
