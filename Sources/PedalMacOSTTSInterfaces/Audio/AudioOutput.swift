/// Plays audio on the default output device. An edge: the audio hardware.
public protocol AudioOutput: Sendable {
    /// Plays the clip and returns when it has finished playing or was stopped.
    func play(_ clip: AudioClip) async
    /// Stops whatever is playing.
    func stop() async
}
