/// Splits text into pieces short enough for the speech model, at natural boundaries.
public protocol TextChunker: Sendable {
    func chunks(_ text: String) -> [String]
}
