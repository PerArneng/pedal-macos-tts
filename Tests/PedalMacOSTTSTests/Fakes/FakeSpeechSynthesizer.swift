import Foundation
import PedalMacOSTTSInterfaces

/// Returns one sample per character, so tests can tell clips apart by length.
actor FakeSpeechSynthesizer: SpeechSynthesizer {
    struct Call: Equatable {
        var text: String
        var voice: String
        var speed: Double
    }

    private(set) var calls: [Call] = []
    private(set) var loadCount = 0
    private(set) var unloadCount = 0
    private(set) var isLoaded = false
    private var failLoad = false
    private var failingTexts: Set<String> = []

    func setFailLoad(_ fail: Bool) {
        failLoad = fail
    }

    func failOn(_ text: String) {
        failingTexts.insert(text)
    }

    func load() async throws {
        loadCount += 1
        if failLoad { throw URLError(.fileDoesNotExist) }
        isLoaded = true
    }

    func unload() async {
        unloadCount += 1
        isLoaded = false
    }

    func synthesize(text: String, voice: String, speed: Double) async throws -> AudioClip {
        calls.append(Call(text: text, voice: voice, speed: speed))
        if failingTexts.contains(text) { throw URLError(.badServerResponse) }
        return AudioClip(samples: Array(repeating: 0.1, count: text.count), sampleRate: 24_000)
    }
}
