import Foundation
import PedalMacOSTTSInterfaces
import PedalMacOSTTSModules
import Testing

@MainActor
struct DefaultEngineTests {
    let store: InMemorySettingsStore
    let listener = ManualDatagramListener()
    let synth = FakeSpeechSynthesizer()
    let output = RecordingAudioOutput()
    let logger = RecordingLogger()
    let fileSystem = InMemoryFileSystem()
    let skillInstaller: DefaultSkillInstaller
    let engine: DefaultEngine

    init() {
        skillInstaller = DefaultSkillInstaller(fileSystem: fileSystem, hasher: MD5ContentHasher(),
                                               renderer: PedalMacOSTTSSkillRenderer(),
                                               skillsDirectory: URL(fileURLWithPath: "/home/me/.claude/skills"))
        store = InMemorySettingsStore(SpeechSettings(enabled: true, voice: "af_heart", speed: 1.0, port: 7499))
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: SentenceTextChunker(),
                                       logger: logger)
        engine = DefaultEngine(settingsStore: store, listener: listener, synthesizer: synth, queue: queue,
                               parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
                               examples: DefaultUsageExampleProvider(), skillInstaller: skillInstaller,
                               logger: logger)
    }

    @Test func startTurnsOnWhenPersistedEnabled() async {
        await engine.start()
        #expect(engine.status == .listening(port: 7499))
        #expect(await synth.loadCount == 1)
        #expect(await listener.openPort == 7499)
    }

    @Test func startStaysOffWhenPersistedDisabled() async {
        store.save(SpeechSettings(enabled: false, voice: "af_heart", speed: 1, port: 7499))
        let engine = DefaultEngine(settingsStore: store, listener: listener, synthesizer: synth,
                                   queue: DefaultSpeechQueue(synthesizer: synth, output: output,
                                                             chunker: SentenceTextChunker(), logger: logger),
                                   parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
                                   examples: DefaultUsageExampleProvider(), skillInstaller: skillInstaller,
                                   logger: logger)
        await engine.start()
        #expect(engine.status == .disabled)
        #expect(await synth.loadCount == 0)
        #expect(await listener.startedPorts.isEmpty)
    }

    @Test func aDatagramIsSpokenWithTheCurrentVoiceAndSpeed() async {
        await engine.start()
        engine.setVoice("bf_emma")
        engine.setSpeed(1.3)
        #expect(await listener.deliver("Build finished."))
        await engine.waitUntilIdle()
        #expect(await synth.calls == [.init(text: "Build finished.", voice: "bf_emma", speed: 1.3)])
        #expect(await output.played.count == 1)
    }

    @Test func jsonOverridesApplyToOneRequestOnly() async {
        await engine.start()
        await listener.deliver(#"{"text": "Cheerio.", "voice": "bm_george", "speed": 5}"#)
        await listener.deliver("Back to normal.")
        await engine.waitUntilIdle()
        #expect(await synth.calls == [
            .init(text: "Cheerio.", voice: "bm_george", speed: 2.0),
            .init(text: "Back to normal.", voice: "af_heart", speed: 1.0),
        ])
    }

    @Test func unknownVoiceFallsBackToTheCurrentOne() async {
        await engine.start()
        await listener.deliver(#"{"text": "Hi.", "voice": "nobody"}"#)
        await engine.waitUntilIdle()
        #expect(await synth.calls.map(\.voice) == ["af_heart"])
        #expect(logger.lines.contains { $0.contains("unknown voice") })
    }

    @Test func disableClosesThePortStopsSpeechAndUnloads() async {
        await engine.start()
        await engine.setEnabled(false)
        #expect(engine.status == .disabled)
        #expect(await listener.openPort == nil)
        #expect(await synth.unloadCount == 1)
        #expect(await output.stopCount == 1)
        #expect(store.current.enabled == false)
        #expect(await listener.deliver("anyone?") == false)
    }

    @Test func portChangeWhileOnReopensTheListener() async {
        await engine.start()
        await engine.setPort(8123)
        #expect(engine.status == .listening(port: 8123))
        #expect(await listener.startedPorts == [7499, 8123])
        #expect(store.current.port == 8123)
        #expect(engine.usageExamples.allSatisfy { $0.code.contains("8123") })
    }

    @Test func portChangeWhileOffOnlySaves() async {
        await engine.setEnabled(false)
        await engine.setPort(8123)
        #expect(await listener.startedPorts.isEmpty)
        #expect(store.current.port == 8123)
    }

    @Test func invalidPortIsRejected() async {
        await engine.setPort(80)
        #expect(engine.settings.port == 7499)
    }

    @Test func loadFailureShowsAnError() async {
        await synth.setFailLoad(true)
        await engine.start()
        #expect(engine.status == .error("could not load the voice model"))
        #expect(await listener.startedPorts.isEmpty)
    }

    @Test func portInUseShowsAnError() async {
        await listener.failOnPort(7499)
        await engine.start()
        #expect(engine.status == .error("could not open UDP port 7499"))
    }

    @Test func stopCommandStopsSpeech() async {
        await engine.start()
        await listener.deliver(#"{"command": "stop"}"#)
        await engine.waitUntilIdle()
        #expect(await output.stopCount == 1)
    }

    @Test func persistedGarbageIsRepairedOnLoad() {
        let store = InMemorySettingsStore(SpeechSettings(enabled: false, voice: "gone", speed: 9, port: 7499))
        let engine = DefaultEngine(settingsStore: store, listener: listener, synthesizer: synth,
                                   queue: DefaultSpeechQueue(synthesizer: synth, output: output,
                                                             chunker: SentenceTextChunker(), logger: logger),
                                   parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
                                   examples: DefaultUsageExampleProvider(), skillInstaller: skillInstaller,
                                   logger: logger)
        #expect(engine.settings.voice == "af_heart")
        #expect(engine.settings.speed == 2.0)
    }

    @Test func skillInstallUpdateAndUninstallThroughTheEngine() async {
        #expect(engine.skillStatus == .notInstalled)
        engine.installSkill()
        #expect(engine.skillStatus == .upToDate)
        await engine.setPort(8123)
        #expect(engine.skillStatus == .differs)
        engine.installSkill()
        #expect(engine.skillStatus == .upToDate)
        #expect(fileSystem.text(at: "/home/me/.claude/skills/pedal-macos-tts/SKILL.md")?.contains("8123") == true)
        engine.uninstallSkill()
        #expect(engine.skillStatus == .notInstalled)
    }
}
