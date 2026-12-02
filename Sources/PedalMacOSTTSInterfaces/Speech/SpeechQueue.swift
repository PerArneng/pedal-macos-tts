/// Speaks jobs one after another, in the order they arrive.
public protocol SpeechQueue: Sendable {
    func enqueue(_ job: SpeechJob) async
    /// Stops the current speech and drops everything queued.
    func stop() async
    /// Returns once nothing is queued, synthesizing or playing.
    func waitUntilIdle() async
}
