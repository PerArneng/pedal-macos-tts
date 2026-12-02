---
name: swift-architecture
description: Interface-first, dependency-injected Swift architecture for SwiftPM packages and macOS apps - protocols and value models in an `Interfaces` target, implementations in a mirroring `Modules` target, heavy third-party edges (MLX, ML models) in their own target, one type per file, IO confined to edge types, everything constructor-injected, fully testable in memory with fakes. Use when adding code to this repo, starting a Swift project, deciding where a new type goes, or reviewing Swift code against this architecture.
---

# Interface-first Swift architecture

This skill is **reference information**: load it, then use it to
scaffold, place a new type, or review code. It optimises for **testability without IO**: every piece of logic can
be exercised in memory, with no filesystem, no clock, no network, no audio device and no GPU, because the few
types that touch the outside world sit behind protocols and are injected in.

## 1. Principles

1. **A protocol in front of every module.** Consumers depend on the protocol, never on a concrete type.
2. **Modules are free from IO.** Only designated *edge* types touch the outside world. Everything else is pure.
3. **Everything is dependency-injected.** No type constructs its own collaborators. No globals, no `static let
   shared`, no service locators. Dependencies arrive through `init`.
4. **Strict concurrency.** Swift 6 language mode. Models are `Sendable` value types; protocols that cross
   isolation domains are `Sendable`; UI-facing state is `@MainActor`.
5. **Testing is a core philosophy.** Pure types are unit-tested with no IO; the whole engine runs in memory
   against fakes.
6. **Frontends are thin.** SwiftUI views, a menu bar item, a CLI: adapters that read state and call the facade.
   Zero business logic in views.
7. **Interfaces and implementations are physically separated** into SwiftPM targets. `Interfaces` holds only
   protocols, models and enums. `Modules` imports `Interfaces`; the reverse is impossible because SwiftPM forbids
   the cycle.
8. **One public type per file.** The file name is the type name: `SettingsStore.swift`,
   `UserDefaultsSettingsStore.swift`. A `private` helper used only by that type may share its file.

## 2. Layout

```
Package.swift
Sources/
  <App>Interfaces/              # protocols + models ONLY. No behaviour, no imports beyond Foundation.
    <Domain>/
      <ProtocolName>.swift      # one protocol
      <ModelName>.swift         # one struct or enum
    Engine/
      Engine.swift              # the facade protocol
  <App>Modules/                 # implementations, mirroring Interfaces/ domain folders
    <Domain>/
      <ImplName>.swift          # one type
    Engine/
      DefaultEngine.swift
  <App><HeavyEdge>/             # an edge with a heavy dependency (MLX, an ML model) in its own target,
    <ImplName>.swift            # so Modules and the tests never compile or link it
  <App>/                        # the executable: SwiftUI app, views, and the composition root
    Container.swift             # the ONLY place concrete types are constructed and wired
Tests/
  <App>Tests/
    Fakes/                      # one fake per file: InMemorySettingsStore, FrozenClock, RecordingAudioOutput
    Unit/                       # per-type, pure, in-memory
    Integration/                # DefaultEngine end-to-end with fakes
```

Folders inside a target are for humans; SwiftPM compiles a target as one module, so a "domain" is a folder, not
an import. **Dependency direction, strictly one way:**

```
App (views, Container)  ->  Modules, HeavyEdge  ->  Interfaces
```

The test target depends on `Interfaces` and `Modules` only. If a test needs the heavy edge, it is the wrong test.

## 3. Naming

- Protocols carry **no prefix or `Protocol` suffix**. The plain noun is the protocol: `Clock`, `SettingsStore`,
  `SpeechSynthesizer`.
- Implementations carry a **qualifying prefix** saying what kind they are: `SystemClock`,
  `UserDefaultsSettingsStore`, `NetworkDatagramListener`, `KokoroSpeechSynthesizer`, `DefaultEngine`; fakes are
  `InMemorySettingsStore`, `FrozenClock`, `RecordingAudioOutput`.
- Mark the public surface `public`; everything else stays `internal` or `private`.

## 4. Edge types

An edge type's whole job is to talk to something outside the process:

| Domain | Why it is an edge |
|---|---|
| `FileSystem` | reads and writes real files |
| `Clock` | the wall clock is non-deterministic, so `Date()` must be injectable |
| `SettingsStore` | `UserDefaults` is process-global persistent state |
| `DatagramListener` | network sockets (`Network.framework`) |
| `AudioOutput` | the audio device (`AVAudioEngine`) |
| `SpeechSynthesizer` | the GPU and model weights (MLX) |
| `Logger` | the unified log (`os.Logger`) |

**The rule:** no `Date()`, `FileManager`, `UserDefaults`, `print`, `NWListener`, `AVAudioEngine` or `MLX` outside
the edge types. It is greppable; grep for it in review. Edge implementations stay thin: they translate and
delegate. Logic worth testing belongs in a pure type that receives the edge through its protocol.

## 5. Models

Models live in `Interfaces/<Domain>/`, beside the protocol that uses them:

```swift
public struct SpeechSettings: Sendable, Equatable, Codable {
    public var enabled: Bool
    public var voice: String
    public var speed: Double
    public var port: UInt16
}
```

- **Value types.** `struct` and `enum`, `Sendable` and `Equatable`, so they cross actors safely and compare in
  assertions. `Codable` when persisted or parsed.
- **Data only.** No behaviour beyond trivial computed properties, no IO.
- **Prefer Foundation types.** `URL`, `Date`, `Data`, `Duration`. Do not wrap what the standard library names well.
- Enums get their own file, same as structs.

## 6. The facade

One protocol, `Engine`, is the single entry point into the application. Every use case is a method on it. A
SwiftUI app observes it: `DefaultEngine` is `@MainActor @Observable`, so views bind to its state directly and call
its methods, and do nothing else. When a capability is added, it becomes an `Engine` method first; the view only
learns how to invoke it.

`DefaultEngine` takes one `init` parameter per collaborator. When that list gets long, group related capabilities
behind an intermediate service protocol, never a global.

## 7. Dependency injection

Swift needs no DI framework. **Constructor injection plus one composition root:**

```swift
@MainActor
struct Container {
    let engine: DefaultEngine

    init() {
        let logger = OSLogLogger(subsystem: "...")
        let store = UserDefaultsSettingsStore(defaults: .standard)
        engine = DefaultEngine(settingsStore: store, logger: logger, /* ... */)
    }
}
```

- **Exactly one composition root.** The app's `@main` type builds the `Container` once. Nothing else constructs
  concrete edge types.
- **Tests never use the production container.** They construct `DefaultEngine` directly with fakes.

## 8. Testing

- **Swift Testing** (`import Testing`, `@Test`, `#expect`). `@MainActor` on suites that drive the engine.
- **Unit tests** cover pure types with no IO: a parser test asserts on the parsed value, a renderer on the exact
  string.
- **Fakes** in `Tests/<App>Tests/Fakes/`, one per file, the in-memory counterparts of the edges:
  `InMemoryFileSystem` backed by `[String: Data]`, `RecordingAudioOutput` collecting clips, `FrozenClock`,
  `ManualDatagramListener` that the test pushes datagrams into.
- Prefer **fakes over mocks**: a fake with real behaviour catches integration mistakes, and stays readable.
- **Integration tests** drive `DefaultEngine` end-to-end through the fakes.
- Never sleep in a test. Await the work, or expose an `async` "until idle" method on the type under test.

## 9. Tooling

```
swift build                   # compile everything SwiftPM can
swift test                    # unit + integration tests (no GPU, no audio, no network)
scripts/build-app.sh          # xcodebuild (needed for MLX Metal shaders) + assemble the .app bundle
```

- Swift 6 language mode, macOS 14+.
- Treat warnings in our targets as worth fixing; third-party warnings are not ours.

## 10. Checklist for adding a feature

1. Add the protocol in `Interfaces/<Domain>/<Name>.swift`, one public type per file.
2. Add any models as `Sendable` value types in the same domain folder.
3. Implement it in `Modules/<Domain>/<ImplName>.swift` (or the heavy-edge target), dependencies through `init`.
4. Wire it in `Container`.
5. Expose the capability as a method or state on `Engine`, not in a view.
6. Add the thinnest view that reads that state or calls that method.
7. Unit-test the pure type; add an engine integration test with fakes.
8. Grep that no `Date()`, `FileManager`, `UserDefaults` or `print` crept in outside the edges.

## 11. When not to use this

The indirection costs a protocol, an implementation, a container line and a fake per capability. It pays off for
an app that grows and is tested. It does not pay off for a one-off spike or a playground: keep those out of
`Sources/`.
