import Foundation
import PedalMacOSTTSInterfaces

/// Plain UTF-8 text is spoken as is. A JSON object may carry `text`, `voice`, `speed`, or `"command": "stop"`.
/// Text that starts with `{` but is not a JSON object is spoken as plain text.
public struct DefaultMessageParser: MessageParser {
    public init() {}

    public func parse(_ data: Data) -> ParsedMessage {
        guard let raw = String(data: data, encoding: .utf8) else {
            return .ignored(reason: "not UTF-8")
        }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .ignored(reason: "empty") }

        if text.hasPrefix("{"), let message = try? JSONDecoder().decode(JSONMessage.self, from: Data(text.utf8)) {
            if message.command?.lowercased() == "stop" { return .stop }
            if let command = message.command { return .ignored(reason: "unknown command '\(command)'") }
            let body = (message.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { return .ignored(reason: "JSON without text") }
            let voice = message.voice?.trimmingCharacters(in: .whitespaces)
            return .speak(SpeechRequest(text: body, voice: voice?.isEmpty == true ? nil : voice, speed: message.speed))
        }
        return .speak(SpeechRequest(text: text))
    }
}

private struct JSONMessage: Decodable {
    var text: String?
    var voice: String?
    var speed: Double?
    var command: String?
}
