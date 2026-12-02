import Foundation
import PedalMacOSTTSInterfaces

final class InMemorySettingsStore: SettingsStore, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: SpeechSettings

    init(_ settings: SpeechSettings = .defaults) {
        stored = settings
    }

    var current: SpeechSettings { lock.withLock { stored } }

    func load() -> SpeechSettings { current }

    func save(_ settings: SpeechSettings) {
        lock.withLock { stored = settings }
    }
}
