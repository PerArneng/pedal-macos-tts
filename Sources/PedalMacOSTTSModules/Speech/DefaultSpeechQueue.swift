import Foundation
import PedalMacOSTTSInterfaces

/// Splits each job into chunks and speaks them in order. While one chunk plays, the next is synthesized, so
/// there is no gap waiting for the model between sentences. Synthesis itself is never run in parallel.
public actor DefaultSpeechQueue: SpeechQueue {
    private let synthesizer: any SpeechSynthesizer
    private let output: any AudioOutput
    private let chunker: any TextChunker
    private let logger: any Logger

    private var pending: [SpeechJob] = []
    private var worker: Task<Void, Never>?
    /// Bumped by `stop()`, so a worker that was cancelled mid-await does not play stale audio.
    private var generation = 0

    public init(synthesizer: any SpeechSynthesizer, output: any AudioOutput, chunker: any TextChunker,
                logger: any Logger) {
        self.synthesizer = synthesizer
        self.output = output
        self.chunker = chunker
        self.logger = logger
    }

    public func enqueue(_ job: SpeechJob) {
        let chunks = chunker.chunks(job.text)
        pending.append(contentsOf: chunks.map { SpeechJob(text: $0, voice: job.voice, speed: job.speed) })
        if worker == nil, !pending.isEmpty {
            let generation = generation
            worker = Task { await self.run(generation: generation) }
        }
    }

    public func stop() async {
        pending.removeAll()
        generation += 1
        worker?.cancel()
        worker = nil
        await output.stop()
    }

    public func waitUntilIdle() async {
        while let worker {
            await worker.value
        }
    }

    private func run(generation: Int) async {
        var next = popNext().map(synthesisTask)
        while let current = next {
            let clip = await current.value
            guard generation == self.generation else { return }
            next = popNext().map(synthesisTask)
            if let clip {
                logger.log(.info, "speaking seconds=\(String(format: "%.1f", clip.durationSeconds)) queued=\(pending.count)")
                await output.play(clip)
            }
            guard generation == self.generation else {
                next?.cancel()
                return
            }
            if next == nil {
                next = popNext().map(synthesisTask)
            }
        }
        worker = nil
    }

    private func popNext() -> SpeechJob? {
        pending.isEmpty ? nil : pending.removeFirst()
    }

    private func synthesisTask(_ chunk: SpeechJob) -> Task<AudioClip?, Never> {
        let synthesizer = synthesizer
        let logger = logger
        return Task {
            do {
                return try await synthesizer.synthesize(text: chunk.text, voice: chunk.voice, speed: chunk.speed)
            } catch {
                logger.log(.error, "synthesis failed: \(error.localizedDescription) text=\(chunk.text.prefix(40))")
                return nil
            }
        }
    }
}
