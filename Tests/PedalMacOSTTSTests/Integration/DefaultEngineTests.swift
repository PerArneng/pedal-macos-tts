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
    let clock = FrozenClock()
    let sleeper = RecordingSleeper()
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
                                       sleeper: sleeper, logger: logger)
        let reassembler = DefaultPacketReassembler(clock: clock, sleeper: RecordingSleeper(hold: true), logger: logger)
        engine = DefaultEngine(settingsStore: store, listener: listener, synthesizer: synth, queue: queue,
                               reassembler: reassembler, parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
                               examples: DefaultUsageExampleProvider(), skillInstaller: skillInstaller,
                               clock: clock, logger: logger)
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
                                                             chunker: SentenceTextChunker(), sleeper: sleeper,
                                                             logger: logger),
                                   reassembler: DefaultPacketReassembler(clock: clock, sleeper: RecordingSleeper(hold: true), logger: logger),
                                   parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
                                   examples: DefaultUsageExampleProvider(), skillInstaller: skillInstaller,
                                   clock: clock, logger: logger)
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
                                                             chunker: SentenceTextChunker(), sleeper: sleeper,
                                                             logger: logger),
                                   reassembler: DefaultPacketReassembler(clock: clock, sleeper: RecordingSleeper(hold: true), logger: logger),
                                   parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
                                   examples: DefaultUsageExampleProvider(), skillInstaller: skillInstaller,
                                   clock: clock, logger: logger)
        #expect(engine.settings.voice == "af_heart")
        #expect(engine.settings.speed == 2.0)
    }

    @Test func multiPacketJsonDeliveredOutOfOrderIsAssembledSpokenAndLogged() async {
        await engine.start()
        await listener.deliver(#"msg_afc1b-num_2_2:world.", "voice": "bf_emma"}"#)
        await engine.waitUntilIdle()
        #expect(await synth.calls.isEmpty)
        #expect(engine.speechLog.isEmpty)

        await listener.deliver(#"msg_afc1b-num_1_2:{"text": "Hello "#)
        await engine.waitUntilIdle()
        #expect(await synth.calls == [.init(text: "Hello world.", voice: "bf_emma", speed: 1.0)])
        #expect(engine.speechLog.count == 1)
        #expect(engine.speechLog[0].text == "Hello world.")
        #expect(engine.speechLog[0].timestamp == clock.now())
    }

    @Test func speechLogOrdersNewestFirstAndQueueDelayPersists() async {
        await engine.start()
        await engine.setQueueDelay(1.2)
        #expect(engine.settings.queueDelay == 1.2)
        #expect(store.current.queueDelay == 1.2)

        let firstTime = clock.now()
        await listener.deliver("First message.")
        await engine.waitUntilIdle()

        clock.advance(by: 5)
        let secondTime = clock.now()
        await listener.deliver("Second message.")
        await engine.waitUntilIdle()

        #expect(engine.speechLog.map(\.text) == ["Second message.", "First message."])
        #expect(engine.speechLog.map(\.timestamp) == [secondTime, firstTime])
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

    @Test func installsAndTracksClaudeCodexAndAntigravityIndependently() async {
        let home = URL(fileURLWithPath: "/home/me")
        let renderer = PedalMacOSTTSSkillRenderer()
        var installers: [SkillTarget: any SkillInstaller] = [:]
        for target in SkillTarget.allCases {
            installers[target] = DefaultSkillInstaller(
                fileSystem: fileSystem,
                hasher: MD5ContentHasher(),
                renderer: renderer,
                skillsDirectory: home.appendingPathComponent(target.relativeSkillsPath, isDirectory: true),
                displaySkillDirectory: "~/\(target.relativeSkillsPath)/\(renderer.skillName)"
            )
        }
        let multiEngine = DefaultEngine(
            settingsStore: store, listener: listener, synthesizer: synth,
            queue: DefaultSpeechQueue(synthesizer: synth, output: output,
                                      chunker: SentenceTextChunker(), sleeper: sleeper, logger: logger),
            reassembler: DefaultPacketReassembler(clock: clock, sleeper: RecordingSleeper(hold: true), logger: logger),
            parser: DefaultMessageParser(), catalog: KokoroVoiceCatalog(),
            examples: DefaultUsageExampleProvider(), skillInstallers: installers,
            clock: clock, logger: logger
        )

        #expect(multiEngine.skillTargets == [.claudeCode, .codex, .antigravity])
        multiEngine.installSkill(for: .codex)
        multiEngine.installSkill(for: .antigravity)

        #expect(multiEngine.skillStatus(for: .claudeCode) == .notInstalled)
        #expect(multiEngine.skillStatus(for: .codex) == .upToDate)
        #expect(multiEngine.skillStatus(for: .antigravity) == .upToDate)
        #expect(fileSystem.text(at: "/home/me/.codex/skills/pedal-macos-tts/SKILL.md")?.contains("~/.codex/skills/pedal-macos-tts/scripts/speak.py") == true)
        #expect(fileSystem.text(at: "/home/me/.gemini/config/skills/pedal-macos-tts/SKILL.md")?.contains("~/.gemini/config/skills/pedal-macos-tts/scripts/speak.py") == true)
        #expect(fileSystem.isExecutable(at: "/home/me/.codex/skills/pedal-macos-tts/scripts/speak.py"))
        #expect(fileSystem.isExecutable(at: "/home/me/.gemini/config/skills/pedal-macos-tts/scripts/speak.py"))

        multiEngine.uninstallSkill(for: .codex)
        #expect(multiEngine.skillStatus(for: .codex) == .notInstalled)
        #expect(multiEngine.skillStatus(for: .antigravity) == .upToDate)
    }
}
