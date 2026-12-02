import Foundation
import PedalMacOSTTSInterfaces

/// Persists settings in `UserDefaults` under the app's bundle identifier.
public final class UserDefaultsSettingsStore: SettingsStore, @unchecked Sendable {
    // UserDefaults is documented as thread safe; it is just not marked Sendable.
    private let defaults: UserDefaults
    private let key = "speechSettings"

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func load() -> SpeechSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(SpeechSettings.self, from: data) else {
            return .defaults
        }
        return settings
    }

    public func save(_ settings: SpeechSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
