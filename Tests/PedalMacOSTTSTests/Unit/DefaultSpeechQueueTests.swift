import PedalMacOSTTSInterfaces
import PedalMacOSTTSModules
import Testing

struct DefaultSpeechQueueTests {
    @Test func speaksChunksInOrderWithTheJobsVoiceAndSpeed() async {
        let synth = FakeSpeechSynthesizer()
        let output = RecordingAudioOutput()
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: PipeTextChunker(),
                                       sleeper: RecordingSleeper(), logger: RecordingLogger())
        await queue.enqueue(SpeechJob(text: "a|bb|ccc", voice: "bf_emma", speed: 1.5))
        await queue.enqueue(SpeechJob(text: "dddd", voice: "am_adam", speed: 0.8))
        await queue.waitUntilIdle()

        #expect(await output.played.map(\.samples.count) == [1, 2, 3, 4])
        #expect(await synth.calls == [
            .init(text: "a", voice: "bf_emma", speed: 1.5),
            .init(text: "bb", voice: "bf_emma", speed: 1.5),
            .init(text: "ccc", voice: "bf_emma", speed: 1.5),
            .init(text: "dddd", voice: "am_adam", speed: 0.8),
        ])
    }

    @Test func synthesizesTheNextChunkWhileTheCurrentOnePlays() async {
        let synth = FakeSpeechSynthesizer()
        let output = RecordingAudioOutput(holdPlayback: true)
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: PipeTextChunker(),
                                       sleeper: RecordingSleeper(), logger: RecordingLogger())
        await queue.enqueue(SpeechJob(text: "first|second", voice: "af_heart", speed: 1))
        await output.waitForPlays(1)
        // "first" is still playing; "second" must already be synthesized (or in progress).
        for _ in 0..<100 where await synth.calls.count < 2 { await Task.yield() }
        #expect(await synth.calls.map(\.text) == ["first", "second"])
        #expect(await output.played.count == 1)
        await output.finishCurrent()
        await output.waitForPlays(2)
        await output.finishCurrent()
        await queue.waitUntilIdle()
        #expect(await output.played.map(\.samples.count) == [5, 6])
    }

    @Test func insertsDelayBetweenMessagesButNotBetweenChunksOfOneMessage() async {
        let synth = FakeSpeechSynthesizer()
        let output = RecordingAudioOutput()
        let sleeper = RecordingSleeper()
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: PipeTextChunker(),
                                       sleeper: sleeper, logger: RecordingLogger(), interMessageDelay: 0.75)
        await queue.enqueue(SpeechJob(text: "a|bb", voice: "af_heart", speed: 1))
        await queue.enqueue(SpeechJob(text: "ccc", voice: "af_heart", speed: 1))
        await queue.enqueue(SpeechJob(text: "dddd", voice: "af_heart", speed: 1))
        await queue.waitUntilIdle()

        #expect(await output.played.map(\.samples.count) == [1, 2, 3, 4])
        #expect(await sleeper.durations == [.seconds(0.75), .seconds(0.75)])
    }

    @Test func stopCancelsPendingInterMessageDelay() async {
        let synth = FakeSpeechSynthesizer()
        let output = RecordingAudioOutput()
        let sleeper = RecordingSleeper(hold: true)
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: PipeTextChunker(),
                                       sleeper: sleeper, logger: RecordingLogger(), interMessageDelay: 2.0)
        await queue.enqueue(SpeechJob(text: "one", voice: "af_heart", speed: 1))
        await queue.enqueue(SpeechJob(text: "two", voice: "af_heart", speed: 1))
        await sleeper.waitForSleeps(1)
        #expect(await output.played.count == 1)

        await queue.stop()
        await queue.waitUntilIdle()
        #expect(await output.played.count == 1)
    }

    @Test func stopDropsEverythingQueued() async {
        let synth = FakeSpeechSynthesizer()
        let output = RecordingAudioOutput(holdPlayback: true)
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: PipeTextChunker(),
                                       sleeper: RecordingSleeper(), logger: RecordingLogger())
        await queue.enqueue(SpeechJob(text: "one|two|three|four", voice: "af_heart", speed: 1))
        await output.waitForPlays(1)
        await queue.stop()
        await queue.waitUntilIdle()
        #expect(await output.played.count == 1)
        #expect(await output.stopCount == 1)

        // The queue keeps working after a stop.
        await queue.enqueue(SpeechJob(text: "again", voice: "af_heart", speed: 1))
        await output.waitForPlays(2)
        await output.finishAll()
        await queue.waitUntilIdle()
        #expect(await output.played.last?.samples.count == 5)
    }

    @Test func aFailedChunkIsSkippedAndLogged() async {
        let synth = FakeSpeechSynthesizer()
        await synth.failOn("bad")
        let output = RecordingAudioOutput()
        let logger = RecordingLogger()
        let queue = DefaultSpeechQueue(synthesizer: synth, output: output, chunker: PipeTextChunker(),
                                       sleeper: RecordingSleeper(), logger: logger)
        await queue.enqueue(SpeechJob(text: "ok|bad|fine", voice: "af_heart", speed: 1))
        await queue.waitUntilIdle()
        #expect(await output.played.map(\.samples.count) == [2, 4])
        #expect(logger.lines.contains { $0.hasPrefix("ERROR synthesis failed") })
    }
}
