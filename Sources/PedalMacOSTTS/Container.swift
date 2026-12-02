import Foundation
import PedalMacOSTTSInterfaces
import PedalMacOSTTSKokoro
import PedalMacOSTTSModules

/// The composition root: the only place concrete types are constructed and wired.
@MainActor
final class Container {
    static let subsystem = Bundle.main.bundleIdentifier ?? "com.pedal.macos-tts"

    let engine: DefaultEngine

    init() {
        let logger = OSLogLogger(subsystem: Self.subsystem)
        let synthesizer = KokoroSpeechSynthesizer(logger: logger)
        let queue = DefaultSpeechQueue(
            synthesizer: synthesizer,
            output: AVAudioEngineOutput(),
            chunker: SentenceTextChunker(),
            logger: logger
        )
        engine = DefaultEngine(
            settingsStore: UserDefaultsSettingsStore(defaults: .standard),
            listener: NetworkDatagramListener(),
            synthesizer: synthesizer,
            queue: queue,
            parser: DefaultMessageParser(),
            catalog: KokoroVoiceCatalog(),
            examples: DefaultUsageExampleProvider(),
            skillInstaller: DefaultSkillInstaller(
                fileSystem: LocalFileSystem(),
                hasher: MD5ContentHasher(),
                renderer: PedalMacOSTTSSkillRenderer(),
                skillsDirectory: FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent(".claude/skills", isDirectory: true)
            ),
            logger: logger
        )
        let engine = engine
        Task { await engine.start() }
    }
}
