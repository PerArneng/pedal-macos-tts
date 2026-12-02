/// Loads and saves `SpeechSettings`. An edge: persistent, process-global state.
public protocol SettingsStore: Sendable {
    func load() -> SpeechSettings
    func save(_ settings: SpeechSettings)
}
