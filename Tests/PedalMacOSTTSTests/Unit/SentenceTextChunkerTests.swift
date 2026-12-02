import PedalMacOSTTSModules
import Testing

struct SentenceTextChunkerTests {
    @Test func shortTextIsOneChunk() {
        #expect(SentenceTextChunker().chunks("Hello there.") == ["Hello there."])
    }

    @Test func sentencesArePackedUpToTheLimit() {
        let chunker = SentenceTextChunker(maxLength: 30)
        let chunks = chunker.chunks("One two three. Four five six! Seven eight nine? Ten.")
        #expect(chunks == ["One two three. Four five six!", "Seven eight nine? Ten."])
    }

    @Test func abbreviationsAndDecimalsDoNotSplitInsideWords() {
        let chunker = SentenceTextChunker(maxLength: 20)
        #expect(chunker.chunks("Version 1.5 is out.") == ["Version 1.5 is out."])
    }

    @Test func lineBreaksEndSentences() {
        let chunker = SentenceTextChunker(maxLength: 20)
        #expect(chunker.chunks("First line\nSecond line") == ["First line", "Second line"])
    }

    @Test func closingQuotesStayWithTheirSentence() {
        let chunker = SentenceTextChunker(maxLength: 20)
        #expect(chunker.chunks("He said \"stop.\" Then left.") == ["He said \"stop.\"", "Then left."])
    }

    @Test func overLongSentenceIsSplitUnderTheLimitAtCommas() {
        let chunker = SentenceTextChunker(maxLength: 40)
        let sentence = "When the build finishes, and the tests pass, and the linter is happy, ship it."
        let chunks = chunker.chunks(sentence)
        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.count <= 40 })
        #expect(chunks.joined(separator: " ") == sentence)
    }

    @Test func overLongSentenceWithoutPunctuationSplitsByWords() {
        let chunker = SentenceTextChunker(maxLength: 20)
        let text = Array(repeating: "word", count: 30).joined(separator: " ")
        let chunks = chunker.chunks(text)
        #expect(chunks.allSatisfy { $0.count <= 20 && !$0.isEmpty })
        #expect(chunks.joined(separator: " ") == text)
    }

    @Test func overLongWordIsHardWrapped() {
        let chunker = SentenceTextChunker(maxLength: 20)
        let chunks = chunker.chunks(String(repeating: "x", count: 45))
        #expect(chunks.map(\.count) == [20, 20, 5])
    }

    @Test func noEmptyChunks() {
        #expect(SentenceTextChunker().chunks("  \n\n . \n") == ["."])
        #expect(SentenceTextChunker().chunks("") == [])
    }
}
