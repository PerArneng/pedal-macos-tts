import Foundation
import PedalMacOSTTSInterfaces
import PedalMacOSTTSModules
import Testing

struct DefaultPacketReassemblerTests {
    @Test func unprefixedDatagramPassesThroughImmediately() async {
        let reassembler = DefaultPacketReassembler(
            clock: FrozenClock(),
            sleeper: RecordingSleeper(hold: true),
            logger: RecordingLogger()
        )
        let data = Data("Hello world".utf8)
        let result = await reassembler.ingest(data)
        #expect(result == data)
    }

    @Test func plainTextStartingWithMsgButNotValidHeaderPassesThrough() async {
        let reassembler = DefaultPacketReassembler(
            clock: FrozenClock(),
            sleeper: RecordingSleeper(hold: true),
            logger: RecordingLogger()
        )
        let data = Data("msg_hello there".utf8)
        let result = await reassembler.ingest(data)
        #expect(result == data)
    }

    @Test func reassemblesOutOfOrderPacketsIntoCompletePayload() async {
        let reassembler = DefaultPacketReassembler(
            clock: FrozenClock(),
            sleeper: RecordingSleeper(hold: true),
            logger: RecordingLogger()
        )
        #expect(await reassembler.ingest(Data("msg_afc1b-num_3_3:world!\"}".utf8)) == nil)
        #expect(await reassembler.ingest(Data("msg_afc1b-num_1_3:{\"text\": \"".utf8)) == nil)
        let assembled = await reassembler.ingest(Data("msg_afc1b-num_2_3:Hello ".utf8))
        #expect(assembled == Data("{\"text\": \"Hello world!\"}".utf8))
        #expect(await reassembler.pendingMessageCount == 0)
    }

    @Test func reassemblesMultiByteUTF8SplitAcrossPackets() async {
        let reassembler = DefaultPacketReassembler(
            clock: FrozenClock(),
            sleeper: RecordingSleeper(hold: true),
            logger: RecordingLogger()
        )
        let full = Data("Hej åäö!".utf8)
        let splitAt = 5 // cuts inside the two-byte UTF-8 sequence for 'å'
        let part1 = Data("msg_deadbeef-num_1_2:".utf8) + full.subdata(in: 0..<splitAt)
        let part2 = Data("msg_deadbeef-num_2_2:".utf8) + full.subdata(in: splitAt..<full.count)
        #expect(await reassembler.ingest(part2) == nil)
        let assembled = await reassembler.ingest(part1)
        #expect(assembled == full)
        #expect(assembled.flatMap { String(data: $0, encoding: .utf8) } == "Hej åäö!")
    }

    @Test func discardsIncompleteMessageAfterThreeSecondsByClock() async {
        let clock = FrozenClock()
        let sleeper = RecordingSleeper(hold: true)
        let logger = RecordingLogger()
        let reassembler = DefaultPacketReassembler(clock: clock, sleeper: sleeper, logger: logger)

        #expect(await reassembler.ingest(Data("msg_abc12-num_1_2:first ".utf8)) == nil)
        #expect(await reassembler.pendingMessageCount == 1)

        clock.advance(by: 3.1)
        // Part 2 arrives after 3s: the earlier buffer expired, so part 2 starts a fresh incomplete buffer
        // rather than assembling with the stale part 1.
        #expect(await reassembler.ingest(Data("msg_abc12-num_2_2:second".utf8)) == nil)
        #expect(logger.lines.contains { $0.contains("packet message expired") })
    }

    @Test func discardsIncompleteMessageWhenTimeoutTaskFires() async {
        let clock = FrozenClock()
        let sleeper = RecordingSleeper(hold: true)
        let logger = RecordingLogger()
        let reassembler = DefaultPacketReassembler(clock: clock, sleeper: sleeper, logger: logger)

        #expect(await reassembler.ingest(Data("msg_f00d-num_1_3:part1".utf8)) == nil)
        await sleeper.waitForSleeps(1)
        #expect(await sleeper.durations == [.seconds(3)])
        await sleeper.resumeAll()
        for _ in 0..<100 where await reassembler.pendingMessageCount > 0 {
            await Task.yield()
        }
        #expect(await reassembler.pendingMessageCount == 0)
        #expect(logger.lines.contains { $0.contains("packet message timed out") })
    }

    @Test func ignoresInvalidIndicesAndMismatchedTotals() async {
        let reassembler = DefaultPacketReassembler(
            clock: FrozenClock(),
            sleeper: RecordingSleeper(hold: true),
            logger: RecordingLogger()
        )
        #expect(await reassembler.ingest(Data("msg_aa11-num_0_2:bad".utf8)) == nil)
        #expect(await reassembler.ingest(Data("msg_aa11-num_3_2:bad".utf8)) == nil)
        #expect(await reassembler.ingest(Data("msg_aa11-num_1_2:ok".utf8)) == nil)
        #expect(await reassembler.ingest(Data("msg_aa11-num_2_3:wrong-total".utf8)) == nil)
        #expect(await reassembler.pendingMessageCount == 1)
    }

    @Test func singlePartPrefixedPacketReturnsPayloadImmediately() async {
        let reassembler = DefaultPacketReassembler(
            clock: FrozenClock(),
            sleeper: RecordingSleeper(hold: true),
            logger: RecordingLogger()
        )
        let result = await reassembler.ingest(Data("msg_1a2b-num_1_1:hello".utf8))
        #expect(result == Data("hello".utf8))
        #expect(await reassembler.pendingMessageCount == 0)
    }
}
