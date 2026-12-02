/// The meaning of one received datagram.
public enum ParsedMessage: Sendable, Equatable {
    case speak(SpeechRequest)
    case stop
    case ignored(reason: String)
}
