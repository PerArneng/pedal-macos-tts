import Foundation
import PedalMacOSTTSInterfaces

/// Deterministic sleeper for tests. By default returns immediately and records durations;
/// set `hold: true` to suspend sleepers until `resumeAll()` or cancellation.
actor RecordingSleeper: Sleeper {
    private(set) var durations: [Duration] = []
    private let hold: Bool
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Void, Error>)] = []

    init(hold: Bool = false) {
        self.hold = hold
    }

    func sleep(for duration: Duration) async throws {
        durations.append(duration)
        guard hold else { return }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await self.suspendWaiter(id: id)
        } onCancel: {
            Task { await self.cancelWaiter(id: id) }
        }
    }

    func waitForSleeps(_ count: Int) async {
        for _ in 0..<200 where durations.count < count {
            await Task.yield()
        }
    }

    func resumeAll() {
        let current = waiters
        waiters.removeAll()
        for waiter in current {
            waiter.continuation.resume()
        }
    }

    private func suspendWaiter(id: UUID) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            if Task.isCancelled {
                continuation.resume(throwing: CancellationError())
            } else {
                waiters.append((id, continuation))
            }
        }
    }

    private func cancelWaiter(id: UUID) {
        guard let index = waiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = waiters.remove(at: index)
        waiter.continuation.resume(throwing: CancellationError())
    }
}
