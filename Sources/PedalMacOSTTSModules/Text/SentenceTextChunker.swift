import Foundation
import PedalMacOSTTSInterfaces

/// Packs whole sentences into chunks of at most `maxLength` characters. A sentence longer than that is split at
/// clause punctuation, then between words. Kokoro sounds best on a sentence or two at a time and refuses more
/// than 510 phoneme tokens, which 300 characters stays well under.
public struct SentenceTextChunker: TextChunker {
    public let maxLength: Int

    public init(maxLength: Int = 300) {
        self.maxLength = max(maxLength, 20)
    }

    public func chunks(_ text: String) -> [String] {
        let pieces = sentences(in: text).flatMap { split($0, separators: [",", ";", ":", "—", " – "]) }
        var result: [String] = []
        var current = ""
        for piece in pieces {
            if current.isEmpty {
                current = piece
            } else if current.count + 1 + piece.count <= maxLength {
                current += " " + piece
            } else {
                result.append(current)
                current = piece
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// Sentences: split after . ! ? … (with optional closing quotes or brackets) followed by whitespace, and at
    /// line breaks.
    private func sentences(in text: String) -> [String] {
        var sentences: [String] = []
        for line in text.components(separatedBy: .newlines) {
            var current = ""
            let characters = Array(line)
            var index = 0
            while index < characters.count {
                let character = characters[index]
                current.append(character)
                if ".!?…".contains(character) {
                    var next = index + 1
                    while next < characters.count, "\"'”’)]".contains(characters[next]) {
                        current.append(characters[next])
                        next += 1
                    }
                    if next >= characters.count || characters[next].isWhitespace {
                        appendTrimmed(current, to: &sentences)
                        current = ""
                    }
                    index = next
                    continue
                }
                index += 1
            }
            appendTrimmed(current, to: &sentences)
        }
        return sentences
    }

    /// Splits an over-long piece at the first separator kind that helps, then by words as a last resort.
    private func split(_ piece: String, separators: [String]) -> [String] {
        guard piece.count > maxLength else { return [piece] }
        guard let separator = separators.first else { return splitByWords(piece) }
        let parts = piece.components(separatedBy: separator)
        guard parts.count > 1 else { return split(piece, separators: Array(separators.dropFirst())) }
        var result: [String] = []
        for (offset, part) in parts.enumerated() {
            // Keep the separator on the clause it ends, so the pause stays where it was.
            let clause = offset < parts.count - 1 ? part + separator : part
            let trimmed = clause.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                result.append(contentsOf: split(trimmed, separators: Array(separators.dropFirst())))
            }
        }
        return result
    }

    private func splitByWords(_ piece: String) -> [String] {
        var result: [String] = []
        var current = ""
        for word in piece.split(whereSeparator: \.isWhitespace).map(String.init) {
            for fragment in hardWrap(word) {
                if current.isEmpty {
                    current = fragment
                } else if current.count + 1 + fragment.count <= maxLength {
                    current += " " + fragment
                } else {
                    result.append(current)
                    current = fragment
                }
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// A single "word" longer than the limit (a URL, a hash) is cut into fixed-size pieces.
    private func hardWrap(_ word: String) -> [String] {
        guard word.count > maxLength else { return [word] }
        var pieces: [String] = []
        var rest = Substring(word)
        while !rest.isEmpty {
            pieces.append(String(rest.prefix(maxLength)))
            rest = rest.dropFirst(maxLength)
        }
        return pieces
    }

    private func appendTrimmed(_ sentence: String, to sentences: inout [String]) {
        let trimmed = sentence.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty { sentences.append(trimmed) }
    }
}
