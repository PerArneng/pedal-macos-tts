/// Turns text into audio. An edge: model weights and the GPU.
public protocol SpeechSynthesizer: Sendable {
    /// Loads the model and warms it up. Idempotent.
    func load() async throws
    /// Frees the model and its memory. Safe to call when not loaded.
    func unload() async
    /// Synthesizes one chunk of text (short enough for the model). Calls are served one at a time.
    func synthesize(text: String, voice: String, speed: Double) async throws -> AudioClip
}
