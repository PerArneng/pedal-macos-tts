import Foundation
import MLX
import MLXAudioCore
import MLXAudioTTS
import PedalMacOSTTSInterfaces

/// Kokoro-82M on MLX. Calls are served strictly one at a time: the model must not be used concurrently, and an
/// actor alone would interleave calls at their `await` points.
public actor KokoroSpeechSynthesizer: SpeechSynthesizer {
    private let modelRepo: String
    private let cacheLimitBytes: Int
    private let logger: any PedalMacOSTTSInterfaces.Logger
    private var model: KokoroModel?
    private var tail: Task<Void, Never>?

    public init(modelRepo: String = "mlx-community/Kokoro-82M-4bit", cacheLimitBytes: Int = 64 * 1024 * 1024,
                logger: any PedalMacOSTTSInterfaces.Logger) {
        self.modelRepo = modelRepo
        self.cacheLimitBytes = cacheLimitBytes
        self.logger = logger
    }

    public func load() async throws {
        try await serially { try await self.loadIfNeeded() }
    }

    public func unload() async {
        await serially { await self.unloadNow() }
    }

    public func synthesize(text: String, voice: String, speed: Double) async throws -> AudioClip {
        try await serially { try await self.synthesizeNow(text: text, voice: voice, speed: speed) }
    }

    private func unloadNow() {
        guard model != nil else { return }
        model = nil
        Memory.clearCache()
        logger.log(.info, "model unloaded")
    }

    private func synthesizeNow(text: String, voice: String, speed: Double) async throws -> AudioClip {
        try await loadIfNeeded()
        guard let model else { throw SynthesizerError.notLoaded }
        return try await generate(model: model, text: text, voice: voice, speed: speed)
    }

    private func loadIfNeeded() async throws {
        guard model == nil else { return }
        let started = Date()
        Memory.cacheLimit = cacheLimitBytes
        let loaded = try await TTS.loadModel(modelRepo: modelRepo)
        guard let kokoro = loaded as? KokoroModel else { throw SynthesizerError.notKokoro(String(describing: type(of: loaded))) }
        // The first generation loads the English pronunciation resources; do it now, not on the first request.
        _ = try await generate(model: kokoro, text: "Ready.", voice: "af_heart", speed: 1.0)
        model = kokoro
        logger.log(.info, "model loaded repo=\(modelRepo) seconds=\(String(format: "%.2f", Date().timeIntervalSince(started)))")
    }

    private func generate(model: KokoroModel, text: String, voice: String, speed: Double) async throws -> AudioClip {
        model.speed = Float(speed)
        let audio = try await model.generate(text: text, voice: voice, refAudio: nil, refText: nil, language: nil)
        let samples = audio.asArray(Float.self)
        return AudioClip(samples: samples, sampleRate: model.sampleRate)
    }

    /// Runs `work` after every earlier call has finished.
    private func serially<T: Sendable>(_ work: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = tail
        let task = Task<T, Error> {
            await previous?.value
            return try await work()
        }
        tail = Task { _ = await task.result }
        return try await task.value
    }

    private func serially(_ work: @escaping @Sendable () async -> Void) async {
        _ = try? await serially { () async throws -> Bool in
            await work()
            return true
        }
    }

    public enum SynthesizerError: Error, LocalizedError {
        case notLoaded
        case notKokoro(String)

        public var errorDescription: String? {
            switch self {
            case .notLoaded: "model not loaded"
            case .notKokoro(let type): "expected a Kokoro model, got \(type)"
            }
        }
    }
}
