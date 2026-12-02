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
    public private(set) var skillStatuses: [SkillTarget: SkillStatus] = [:]
    public private(set) var speechLog: [SpeechLogEntry] = []

    @ObservationIgnored private let settingsStore: any SettingsStore
    @ObservationIgnored private let listener: any DatagramListener
    @ObservationIgnored private let synthesizer: any SpeechSynthesizer
    @ObservationIgnored private let queue: any SpeechQueue
    @ObservationIgnored private let reassembler: any PacketReassembler
    @ObservationIgnored private let parser: any MessageParser
    @ObservationIgnored private let catalog: any VoiceCatalog
    @ObservationIgnored private let examples: any UsageExampleProvider
    @ObservationIgnored private let skillInstallers: [SkillTarget: any SkillInstaller]
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let logger: any Logger

    @ObservationIgnored private static let maxSpeechLogEntries = 20

    /// Bumped on every enable/disable, so a slow model load that was overtaken by a newer toggle gives up.
    @ObservationIgnored private var transition = 0
    @ObservationIgnored private var inflight: [UUID: Task<Void, Never>] = [:]

    public init(settingsStore: any SettingsStore, listener: any DatagramListener,
                synthesizer: any SpeechSynthesizer, queue: any SpeechQueue,
                reassembler: any PacketReassembler, parser: any MessageParser,
                catalog: any VoiceCatalog, examples: any UsageExampleProvider,
                skillInstallers: [SkillTarget: any SkillInstaller],
                clock: any Clock, logger: any Logger) {
        self.settingsStore = settingsStore
        self.listener = listener
        self.synthesizer = synthesizer
        self.queue = queue
        self.reassembler = reassembler
        self.parser = parser
        self.catalog = catalog
        self.examples = examples
        self.skillInstallers = skillInstallers
        self.clock = clock
        self.logger = logger
        var settings = settingsStore.load()
        if catalog.voice(id: settings.voice) == nil { settings.voice = SpeechSettings.defaults.voice }
        settings.speed = settings.speed.clamped(to: SpeechSettings.speedRange)
        settings.queueDelay = settings.queueDelay.clamped(to: SpeechSettings.queueDelayRange, fallback: SpeechSettings.defaults.queueDelay)
        self.settings = settings
        refreshSkillStatus()
    }

    public convenience init(settingsStore: any SettingsStore, listener: any DatagramListener,
                            synthesizer: any SpeechSynthesizer, queue: any SpeechQueue,
                            reassembler: any PacketReassembler, parser: any MessageParser,
                            catalog: any VoiceCatalog, examples: any UsageExampleProvider,
                            skillInstaller: any SkillInstaller,
                            clock: any Clock, logger: any Logger) {
        self.init(
            settingsStore: settingsStore, listener: listener, synthesizer: synthesizer, queue: queue,
            reassembler: reassembler, parser: parser, catalog: catalog, examples: examples,
            skillInstallers: [.claudeCode: skillInstaller], clock: clock, logger: logger
        )
    }

    public var voiceGroups: [VoiceGroup] { catalog.groups }

    public var usageExamples: [UsageExample] { examples.examples(port: settings.port) }

    public var skillTargets: [SkillTarget] {
        SkillTarget.allCases.filter { skillInstallers[$0] != nil }
    }

    public var skillStatus: SkillStatus {
        skillStatus(for: .claudeCode)
    }

    public var skillDirectory: URL {
        skillDirectory(for: .claudeCode)
    }

    public func skillStatus(for target: SkillTarget) -> SkillStatus {
        skillStatuses[target] ?? .notInstalled
    }

    public func skillDirectory(for target: SkillTarget) -> URL {
        skillInstallers[target]?.skillDirectory ?? URL(fileURLWithPath: "/")
    }

    public func start() async {
        await queue.setInterMessageDelay(settings.queueDelay)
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

    public func setQueueDelay(_ delay: Double) async {
        settings.queueDelay = delay.clamped(to: SpeechSettings.queueDelayRange, fallback: SpeechSettings.defaults.queueDelay)
        settingsStore.save(settings)
        await queue.setInterMessageDelay(settings.queueDelay)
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

    // MARK: - Agent skills

    public func refreshSkillStatus() {
        var updated: [SkillTarget: SkillStatus] = [:]
        for target in skillTargets {
            guard let installer = skillInstallers[target] else { continue }
            do {
                updated[target] = try installer.status(port: settings.port)
            } catch {
                logger.log(.error, "skill status failed target=\(target.rawValue): \(error.localizedDescription)")
                updated[target] = .error(error.localizedDescription)
            }
        }
        skillStatuses = updated
    }

    public func installSkill(for target: SkillTarget) {
        guard let installer = skillInstallers[target] else { return }
        do {
            try installer.install(port: settings.port)
            logger.log(.info, "skill installed target=\(target.rawValue) path=\(installer.skillDirectory.path)")
        } catch {
            logger.log(.error, "skill install failed target=\(target.rawValue): \(error.localizedDescription)")
        }
        refreshSkillStatus()
    }

    public func uninstallSkill(for target: SkillTarget) {
        guard let installer = skillInstallers[target] else { return }
        do {
            try installer.uninstall()
            logger.log(.info, "skill uninstalled target=\(target.rawValue) path=\(installer.skillDirectory.path)")
        } catch {
            logger.log(.error, "skill uninstall failed target=\(target.rawValue): \(error.localizedDescription)")
        }
        refreshSkillStatus()
    }

    public func installSkill() {
        installSkill(for: .claudeCode)
    }

    public func uninstallSkill() {
        uninstallSkill(for: .claudeCode)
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
        await reassembler.reset()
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
        inflight[id] = Task { [reassembler, parser] in
            if let assembled = await reassembler.ingest(data) {
                await self.handle(parser.parse(assembled))
            }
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
            recordSpeechLog(text: request.text, voice: voice, speed: speed)
            await queue.enqueue(SpeechJob(text: request.text, voice: voice, speed: speed))
        case .stop:
            await queue.stop()
        case .ignored(let reason):
            logger.log(.debug, "datagram ignored reason=\(reason)")
        }
    }

    private func recordSpeechLog(text: String, voice: String, speed: Double) {
        let entry = SpeechLogEntry(timestamp: clock.now(), text: text, voice: voice, speed: speed)
        speechLog.insert(entry, at: 0)
        if speechLog.count > Self.maxSpeechLogEntries {
            speechLog.removeLast(speechLog.count - Self.maxSpeechLogEntries)
        }
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>, fallback: Double = 1.0) -> Double {
        isFinite ? Swift.min(Swift.max(self, range.lowerBound), range.upperBound) : fallback
    }
}
