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
        let clock = SystemClock()
        let sleeper = TaskSleeper()
        let synthesizer = KokoroSpeechSynthesizer(logger: logger)
        let queue = DefaultSpeechQueue(
            synthesizer: synthesizer,
            output: AVAudioEngineOutput(),
            chunker: SentenceTextChunker(),
            sleeper: sleeper,
            logger: logger
        )
        let reassembler = DefaultPacketReassembler(
            clock: clock,
            sleeper: sleeper,
            logger: logger
        )
        let fileSystem = LocalFileSystem()
        let hasher = MD5ContentHasher()
        let renderer = PedalMacOSTTSSkillRenderer()
        let home = FileManager.default.homeDirectoryForCurrentUser
        var skillInstallers: [SkillTarget: any SkillInstaller] = [:]
        for target in SkillTarget.allCases {
            skillInstallers[target] = DefaultSkillInstaller(
                fileSystem: fileSystem,
                hasher: hasher,
                renderer: renderer,
                skillsDirectory: home.appendingPathComponent(target.relativeSkillsPath, isDirectory: true),
                displaySkillDirectory: "~/\(target.relativeSkillsPath)/\(renderer.skillName)"
            )
        }
        engine = DefaultEngine(
            settingsStore: UserDefaultsSettingsStore(defaults: .standard),
            listener: NetworkDatagramListener(),
            synthesizer: synthesizer,
            queue: queue,
            reassembler: reassembler,
            parser: DefaultMessageParser(),
            catalog: KokoroVoiceCatalog(),
            examples: DefaultUsageExampleProvider(),
            skillInstallers: skillInstallers,
            clock: clock,
            logger: logger
        )
        let engine = engine
        Task { await engine.start() }
    }
}
