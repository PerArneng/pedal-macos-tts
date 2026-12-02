@preconcurrency import AVFoundation
import PedalMacOSTTSInterfaces

/// Plays mono float clips through an `AVAudioPlayerNode` on the default output device.
public final class AVAudioEngineOutput: AudioOutput, @unchecked Sendable {
    // All AVAudioEngine access happens under `lock`; play waits for playback outside it.
    private let lock = NSLock()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var connectedFormat: AVAudioFormat?

    public init() {
        engine.attach(player)
    }

    public func play(_ clip: AudioClip) async {
        guard !clip.samples.isEmpty, let buffer = prepare(clip) else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            lock.withLock {
                player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in
                    continuation.resume()
                }
                if !player.isPlaying { player.play() }
            }
        }
    }

    public func stop() async {
        lock.withLock {
            // Stopping the node fires the completion of every scheduled buffer, which ends any waiting play().
            player.stop()
        }
    }

    private func prepare(_ clip: AudioClip) -> AVAudioPCMBuffer? {
        lock.withLock {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(clip.sampleRate), channels: 1),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(clip.samples.count)),
                  let channel = buffer.floatChannelData?[0] else {
                return nil
            }
            buffer.frameLength = AVAudioFrameCount(clip.samples.count)
            clip.samples.withUnsafeBufferPointer { source in
                channel.update(from: source.baseAddress!, count: clip.samples.count)
            }
            if connectedFormat != format {
                player.stop()
                engine.disconnectNodeOutput(player)
                engine.connect(player, to: engine.mainMixerNode, format: format)
                connectedFormat = format
            }
            // The engine stops when the output device changes; start it again on the next clip.
            if !engine.isRunning {
                do {
                    try engine.start()
                } catch {
                    return nil
                }
            }
            return buffer
        }
    }
}
