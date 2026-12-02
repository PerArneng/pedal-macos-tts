import PedalMacOSTTSInterfaces

/// Records every clip. With `holdPlayback`, each play waits until the test calls `finishCurrent()`.
actor RecordingAudioOutput: AudioOutput {
    private(set) var played: [AudioClip] = []
    private(set) var stopCount = 0
    private let holdPlayback: Bool
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var startWaiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []

    init(holdPlayback: Bool = false) {
        self.holdPlayback = holdPlayback
    }

    func play(_ clip: AudioClip) async {
        played.append(clip)
        resumeStartWaiters()
        guard holdPlayback else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func stop() async {
        stopCount += 1
        finishAll()
    }

    /// Returns once `count` clips have started playing.
    func waitForPlays(_ count: Int) async {
        if played.count >= count { return }
        await withCheckedContinuation { startWaiters.append((count, $0)) }
    }

    func finishCurrent() {
        if !waiting.isEmpty { waiting.removeFirst().resume() }
    }

    func finishAll() {
        waiting.forEach { $0.resume() }
        waiting.removeAll()
    }

    private func resumeStartWaiters() {
        let ready = startWaiters.filter { $0.count <= played.count }
        startWaiters.removeAll { $0.count <= played.count }
        ready.forEach { $0.continuation.resume() }
    }
}
