# pedal-macos-tts

A macOS menu bar app that runs a local text-to-speech server: Kokoro-82M (4-bit) on MLX Swift via
[mlx-audio-swift](https://github.com/Neywa-Labs/mlx-audio-swift). It speaks UTF-8 text sent as UDP datagrams to
`127.0.0.1:<port>`, and bundles a skill that teaches coding agents to use it.

## Start here

1. `git pull`
2. `.claude/skills/gh-issues-spec-driven/scripts/gh-spec.py list`
3. Read `.claude/skills/swift-architecture/SKILL.md` before adding or moving code.

## Commands

| What | Command |
|---|---|
| Tests (no GPU, audio or network) | `swift test` |
| Build and assemble the app | `scripts/build-app.sh` (output: `build/PedalMacOSTTS.app`) |
| Install to `~/Applications` and launch | `scripts/install-app.sh` |
| Follow the app log | `log stream --predicate 'subsystem == "com.pedal.macos-tts"'` |
| Speak something | `printf 'hello' \| nc -u -w0 127.0.0.1 7499` |
| Spec checks | `.claude/skills/gh-issues-spec-driven/scripts/gh-spec.py check` |

## Architecture

Interface-first, constructor-injected, IO only in edge types: see `.claude/skills/swift-architecture/SKILL.md`.

- `Sources/PedalMacOSTTSInterfaces`: protocols and value models only.
- `Sources/PedalMacOSTTSModules`: pure implementations plus thin edges (UserDefaults, Network.framework,
  AVAudioEngine, FileManager, os.Logger).
- `Sources/PedalMacOSTTSKokoro`: the MLX/Kokoro synthesizer, the only target that imports MLX.
- `Sources/PedalMacOSTTS`: the SwiftUI menu bar app and `Container`, the only composition root.
- `Tests/PedalMacOSTTSTests`: Swift Testing, fakes in `Fakes/`. Never depends on `PedalMacOSTTSKokoro`.

## Gotchas

- MLX needs its Metal shaders compiled, which plain `swift build` cannot do. Build the app with
  `scripts/build-app.sh` (xcodebuild). If it says the Metal Toolchain is missing:
  `xcodebuild -downloadComponent MetalToolchain`.
- Kokoro rejects input over 510 phoneme tokens: text is split into sentences (and long sentences into pieces)
  before synthesis.
- The UDP listener binds to loopback only. Do not widen it without a spec: anyone who can reach the port can make
  the machine talk.

## Spec-driven development

Non-trivial work (a feature, a protocol change, a new edge, a build change) starts as a spec: see
`.claude/skills/gh-issues-spec-driven/SKILL.md`. Verification for a spec means `swift test` passes and the
behaviour is checked in the running app (send a datagram, hear it). Name the spec in commit messages
(`spec #3: ...`), never `Closes #3`. Run `gh-spec.py check` before committing spec changes.

## Definition of done

`swift test` passes, `scripts/build-app.sh` succeeds, the change works in the running app, and the spec's Result
is written.
