import Foundation

/// Interprets a datagram: plain UTF-8 text, or a JSON object with `text`, `voice`, `speed` or `command`.
public protocol MessageParser: Sendable {
    func parse(_ data: Data) -> ParsedMessage
}
