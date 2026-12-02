import PedalMacOSTTSInterfaces

/// Splits on "|", so queue tests control the chunks exactly.
struct PipeTextChunker: TextChunker {
    func chunks(_ text: String) -> [String] {
        text.split(separator: "|").map(String.init)
    }
}
