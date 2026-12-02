import Foundation
import PedalMacOSTTSInterfaces

/// Splits each job into chunks and speaks them in order. While one chunk plays, the next is synthesized, so
/// there is no gap waiting for the model between sentences. Synthesis itself is never run in parallel.
/// When multiple messages are queued, inserts a configurable pause between consecutive messages.
public actor DefaultSpeechQueue: SpeechQueue {
    private struct QueuedChunk {
        let job: SpeechJob
        let startsNewMessage: Bool
    }

    private let synthesizer: any SpeechSynthesizer
    private let output: any AudioOutput
    private let chunker: any TextChunker
    private let sleeper: any Sleeper
    private let logger: any Logger

    private var pending: [QueuedChunk] = []
    private var interMessageDelay: Double
    private var worker: Task<Void, Never>?
    /// Bumped by `stop()`, so a worker that was cancelled mid-await does not play stale audio.
    private var generation = 0

    public init(
        synthesizer: any SpeechSynthesizer,
        output: any AudioOutput,
        chunker: any TextChunker,
        sleeper: any Sleeper,
        logger: any Logger,
        interMessageDelay: Double = 0.0
    ) {
        self.synthesizer = synthesizer
        self.output = output
        self.chunker = chunker
        self.sleeper = sleeper
        self.logger = logger
        self.interMessageDelay = max(0.0, interMessageDelay)
    }

    public func setInterMessageDelay(_ seconds: Double) {
        interMessageDelay = seconds.isFinite ? max(0.0, seconds) : 0.0
    }

    public func enqueue(_ job: SpeechJob) {
        let chunks = chunker.chunks(job.text)
        for (offset, chunkText) in chunks.enumerated() {
            pending.append(QueuedChunk(
                job: SpeechJob(text: chunkText, voice: job.voice, speed: job.speed),
                startsNewMessage: offset == 0
            ))
        }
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
        var hasSpokenAny = false
        var current = popNext().map { ($0, synthesisTask($0.job)) }
        while let (item, task) = current {
            let clip = await task.value
            guard generation == self.generation else { return }

            let upcoming = popNext().map { ($0, synthesisTask($0.job)) }

            if let clip {
                if item.startsNewMessage, hasSpokenAny, interMessageDelay > 0 {
                    do {
                        try await sleeper.sleep(for: .seconds(interMessageDelay))
                    } catch {
                        upcoming?.1.cancel()
                        return
                    }
                    guard generation == self.generation else {
                        upcoming?.1.cancel()
                        return
                    }
                }
                logger.log(.info, "speaking seconds=\(String(format: "%.1f", clip.durationSeconds)) queued=\(pending.count)")
                await output.play(clip)
                hasSpokenAny = true
            }

            guard generation == self.generation else {
                upcoming?.1.cancel()
                return
            }

            if let upcoming {
                current = upcoming
            } else {
                current = popNext().map { ($0, synthesisTask($0.job)) }
            }
        }
        worker = nil
    }

    private func popNext() -> QueuedChunk? {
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
