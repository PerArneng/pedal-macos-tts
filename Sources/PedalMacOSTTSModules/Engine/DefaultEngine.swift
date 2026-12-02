import Foundation
import Observation
import PedalMacOSTTSInterfaces

/// The app's facade. Owns the server lifecycle: load the model, open the port, route datagrams into the speech
/// queue, and close everything again when disabled.
@MainActor
@Observable
public final class DefaultEngine: Engine {
    public private(set) var status: ServerStatus = .disabled
    public private(set) var settings: SpeechSettings
    public private(set) var skillStatus: SkillStatus = .notInstalled

    @ObservationIgnored private let settingsStore: any SettingsStore
    @ObservationIgnored private let listener: any DatagramListener
    @ObservationIgnored private let synthesizer: any SpeechSynthesizer
    @ObservationIgnored private let queue: any SpeechQueue
    @ObservationIgnored private let parser: any MessageParser
    @ObservationIgnored private let catalog: any VoiceCatalog
    @ObservationIgnored private let examples: any UsageExampleProvider
    @ObservationIgnored private let skillInstaller: any SkillInstaller
    @ObservationIgnored private let logger: any Logger

    /// Bumped on every enable/disable, so a slow model load that was overtaken by a newer toggle gives up.
    @ObservationIgnored private var transition = 0
    @ObservationIgnored private var inflight: [UUID: Task<Void, Never>] = [:]

    public init(settingsStore: any SettingsStore, listener: any DatagramListener,
                synthesizer: any SpeechSynthesizer, queue: any SpeechQueue, parser: any MessageParser,
                catalog: any VoiceCatalog, examples: any UsageExampleProvider, skillInstaller: any SkillInstaller,
                logger: any Logger) {
        self.settingsStore = settingsStore
        self.listener = listener
        self.synthesizer = synthesizer
        self.queue = queue
        self.parser = parser
        self.catalog = catalog
        self.examples = examples
        self.skillInstaller = skillInstaller
        self.logger = logger
        var settings = settingsStore.load()
        if catalog.voice(id: settings.voice) == nil { settings.voice = SpeechSettings.defaults.voice }
        settings.speed = settings.speed.clamped(to: SpeechSettings.speedRange)
        self.settings = settings
        refreshSkillStatus()
    }

    public var voiceGroups: [VoiceGroup] { catalog.groups }

    public var usageExamples: [UsageExample] { examples.examples(port: settings.port) }

    public var skillDirectory: URL { skillInstaller.skillDirectory }

    public func start() async {
        if settings.enabled { await turnOn() }
    }

    public func setEnabled(_ enabled: Bool) async {
        settings.enabled = enabled
        settingsStore.save(settings)
        if enabled { await turnOn() } else { await turnOff() }
    }

    public func setVoice(_ voiceID: String) {
        guard catalog.voice(id: voiceID) != nil else {
            logger.log(.warning, "unknown voice ignored voice=\(voiceID)")
            return
        }
        settings.voice = voiceID
        settingsStore.save(settings)
    }

    public func setSpeed(_ speed: Double) {
        settings.speed = speed.clamped(to: SpeechSettings.speedRange)
        settingsStore.save(settings)
    }

    public func setPort(_ port: UInt16) async {
        guard SpeechSettings.portRange.contains(port), port != settings.port else { return }
        settings.port = port
        settingsStore.save(settings)
        refreshSkillStatus()
        guard settings.enabled, status != .loading else { return }
        transition += 1
        let current = transition
        await listener.stop()
        await openListener(transition: current)
    }

    public func speak(_ text: String) async {
        await handle(.speak(SpeechRequest(text: text)))
    }

    public func stopSpeaking() async {
        await queue.stop()
    }

    // MARK: - Claude Code skill

    public func refreshSkillStatus() {
        do {
            skillStatus = try skillInstaller.status(port: settings.port)
        } catch {
            logger.log(.error, "skill status failed: \(error.localizedDescription)")
            skillStatus = .error(error.localizedDescription)
        }
    }

    public func installSkill() {
        do {
            try skillInstaller.install(port: settings.port)
            logger.log(.info, "skill installed path=\(skillInstaller.skillDirectory.path)")
        } catch {
            logger.log(.error, "skill install failed: \(error.localizedDescription)")
        }
        refreshSkillStatus()
    }

    public func uninstallSkill() {
        do {
            try skillInstaller.uninstall()
            logger.log(.info, "skill uninstalled path=\(skillInstaller.skillDirectory.path)")
        } catch {
            logger.log(.error, "skill uninstall failed: \(error.localizedDescription)")
        }
        refreshSkillStatus()
    }

    /// For tests: waits for datagrams already received to be queued, and for the queue to finish speaking.
    public func waitUntilIdle() async {
        while let (id, task) = inflight.first {
            await task.value
            inflight[id] = nil
        }
        await queue.waitUntilIdle()
    }

    // MARK: - Lifecycle

    private func turnOn() async {
        transition += 1
        let current = transition
        status = .loading
        do {
            try await synthesizer.load()
        } catch {
            guard current == transition else { return }
            logger.log(.error, "model load failed: \(error.localizedDescription)")
            status = .error("could not load the voice model")
            return
        }
        guard current == transition else { return }
        await openListener(transition: current)
    }

    private func turnOff() async {
        transition += 1
        await listener.stop()
        await queue.stop()
        await synthesizer.unload()
        status = .disabled
        logger.log(.info, "server disabled")
    }

    private func openListener(transition current: Int) async {
        let port = settings.port
        do {
            try await listener.start(port: port) { [weak self] data in
                Task { @MainActor in self?.receive(data) }
            }
            guard current == transition else { return }
            status = .listening(port: port)
            logger.log(.info, "listening port=\(port)")
        } catch {
            guard current == transition else { return }
            logger.log(.error, "could not open port=\(port): \(error.localizedDescription)")
            status = .error("could not open UDP port \(port)")
        }
    }

    // MARK: - Datagrams

    private func receive(_ data: Data) {
        let id = UUID()
        inflight[id] = Task { [parser] in
            await self.handle(parser.parse(data))
            self.inflight[id] = nil
        }
    }

    private func handle(_ message: ParsedMessage) async {
        switch message {
        case .speak(let request):
            var voice = settings.voice
            if let requested = request.voice {
                if catalog.voice(id: requested) != nil {
                    voice = requested
                } else {
                    logger.log(.warning, "unknown voice, using \(voice) requested=\(requested)")
                }
            }
            let speed = (request.speed ?? settings.speed).clamped(to: SpeechSettings.speedRange)
            await queue.enqueue(SpeechJob(text: request.text, voice: voice, speed: speed))
        case .stop:
            await queue.stop()
        case .ignored(let reason):
            logger.log(.debug, "datagram ignored reason=\(reason)")
        }
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        isFinite ? Swift.min(Swift.max(self, range.lowerBound), range.upperBound) : 1.0
    }
}
