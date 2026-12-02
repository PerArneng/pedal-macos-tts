---
id: 1
name: menu-bar-udp-tts-server
description: macOS menu bar app that speaks UTF-8 text received as UDP datagrams on a configurable loopback port, using Kokoro-82M 4-bit on MLX Swift, with enable/disable, voice and speed settings
---

# 1-menu-bar-udp-tts-server

## Goal

A native menu bar app that makes "speak this text" a one-liner from any script or agent on this Mac:

```bash
printf 'Build finished' | nc -u -w0 127.0.0.1 7499
```

- A status bar icon whose look says whether the server is on: `waveform` when listening, `waveform.slash` when
  disabled, `hourglass` while the model loads, `waveform.badge.exclamationmark` on error.
- The menu toggles the server on and off, shows the status, opens Settings, and quits.
- Settings: voice picker (all 54 Kokoro voices, grouped by language), speed slider (0.5x–2.0x), UDP port
  (default 7499), a "Test voice" button, and copyable bash and Python examples that use the configured port.
- Disabled means no socket open and the model unloaded, so it costs no GPU memory.
- Speech starts within about 1 s of a datagram arriving once the model is warm.

## Background

Measured on this Mac (M-series, macOS 27) before the spec:

- Python mlx-audio, Kokoro-82M: bf16 and 4-bit sound the same to the user; 4-bit is 13% smaller in weights and
  5–10% faster. The user chose 4-bit.
- Swift spike with mlx-audio-swift (Neywa-Labs, `main`), `mlx-community/Kokoro-82M-4bit`, Release build: model
  load 0.12 s, first generation about 5.5 s (English G2P resources load once), then 3.2 s of audio in 0.42 s and
  6.0 s in 0.48 s (7–12x real time). Peak MLX memory about 2 GB. 54 voices.
- `KokoroModel.generate` throws above 510 phoneme tokens, so the app must split text.
- `KokoroModel.speed` is a mutable property, not a generate parameter.
- MLX needs its Metal shaders compiled: plain `swift build` cannot, `xcodebuild` can (after
  `xcodebuild -downloadComponent MetalToolchain`).
- The user asked for UDP instead of HTTP: fire-and-forget, no client library needed.

## Approach

Architecture per `.claude/skills/swift-architecture/SKILL.md`. One SwiftPM package, four targets:

| Target | Contents |
|---|---|
| `PedalMacOSTTSInterfaces` | protocols and models |
| `PedalMacOSTTSModules` | pure logic and thin edges |
| `PedalMacOSTTSKokoro` | `KokoroSpeechSynthesizer`, the only MLX import |
| `PedalMacOSTTS` | SwiftUI `MenuBarExtra` app, settings window, `Container` |

**Datagram protocol.** One datagram is one request, UTF-8, at most 64 KB:

- Plain text: speak it with the current voice and speed.
- A JSON object: `{"text": "...", "voice": "bf_emma", "speed": 1.2}` overrides voice and speed for that request;
  `{"command": "stop"}` stops current speech and clears the queue.
- Empty, whitespace-only or non-UTF-8 datagrams are ignored and logged.

**Domains** (protocol, then implementation):

| Domain | Protocol | Implementation | Pure? |
|---|---|---|---|
| settings | `SettingsStore` | `UserDefaultsSettingsStore` | edge |
| network | `DatagramListener` | `NetworkDatagramListener` (`NWListener`, loopback only) | edge |
| speech | `SpeechSynthesizer` | `KokoroSpeechSynthesizer` | edge |
| audio | `AudioOutput` | `AVAudioEngineOutput` | edge |
| log | `Logger` | `OSLogLogger` | edge |
| message | `MessageParser` | `DefaultMessageParser` | pure |
| text | `TextChunker` | `SentenceTextChunker` (sentences, then commas, then words; max 300 characters) | pure |
| speech | `SpeechQueue` | `DefaultSpeechQueue` (serial; synthesizes chunk n+1 while chunk n plays) | pure |
| catalog | `VoiceCatalog` | `KokoroVoiceCatalog` (the 54 voices, language groups, display names) | pure |
| engine | `Engine` | `DefaultEngine`, `@MainActor @Observable` | pure |

**Lifecycle.** `setEnabled(true)`: status loading, load the model, warm up with one short generation, start the
listener, status listening. `setEnabled(false)`: stop the listener, stop speech, unload the model, status
disabled. Changing the port while enabled restarts the listener. The enabled flag persists, so the server comes
back on at app start. MLX's buffer cache is capped (64 MB) so memory is returned after each request.

**Build.** `scripts/build-app.sh` runs `xcodebuild` (Release) on the package's `PedalMacOSTTS` scheme, then assembles
`build/PedalMacOSTTS.app` (binary, SwiftPM resource bundles including `mlx-swift_Cmlx.bundle`, an `Info.plist` with
`LSUIElement`), and signs it ad hoc. `scripts/install-app.sh` copies it to `~/Applications` and opens it.

## Verification

- `swift test` passes: parser (plain text, JSON overrides, stop, empty, invalid UTF-8), chunker (short text,
  sentence split, an over-long sentence split under the limit, no empty chunks), voice catalog (54 voices, all
  grouped), speech queue (order, prefetch, stop clears the queue), engine with fakes (enable starts the listener
  on the configured port, disable stops it and unloads, a datagram reaches the audio output with the right
  voice and speed, a port change restarts the listener, a load failure shows an error status).
- In the built app: enabled, `printf 'hello' | nc -u -w0 127.0.0.1 7499` is heard; the Python example from
  Settings is heard; a 5-sentence paragraph plays without errors; disabling makes the icon change and the port
  closed (`lsof -iUDP:7499` empty); a new port in Settings works and the old one is closed.

## Out of scope

- Network access from other machines (loopback only, on purpose).
- Streaming audio back to the sender, or any reply datagram.
- Voice cloning, languages other than what the Kokoro voices cover, other models.
- Launch at login: spec #3. The Claude Code skill: spec #2.

## Result

(Filled in when the spec is done or dropped: what was built, decisions, numbers, follow-ups.)
