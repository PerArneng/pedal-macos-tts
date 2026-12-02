# pedal-macos-tts

A native macOS menu bar app that runs a local text-to-speech server powered by **Kokoro-82M (4-bit)** on Apple Silicon via [mlx-audio-swift](https://github.com/Neywa-Labs/mlx-audio-swift).

Send UTF-8 text as a UDP datagram to `127.0.0.1:7499` from any script, terminal command, or AI agent and hear it spoken aloud locally—no cloud APIs, no client libraries, and zero GPU memory used when disabled.

## Features

- **Menu bar control**: Toggle the TTS server on/off, switch voices, stop playback, and inspect live status (`listening`, `loading`, `disabled`, `error`).
- **Local & fast**: Runs Kokoro-82M 4-bit natively on Apple Silicon via MLX Swift. Unloads the model and closes the socket when disabled.
- **54 Kokoro voices**: Grouped by language (American English, British English, Spanish, French, Hindi, Italian, Japanese, Brazilian Portuguese, Mandarin Chinese) with adjustable speed (`0.5×`–`2.0×`).
- **Simple UDP protocol**: Fire-and-forget loopback-only (`127.0.0.1`) datagrams supporting plain text, JSON voice/speed overrides, and a `stop` command.
- **Automatic text chunking**: Splits long messages into sentence/clause chunks and prefetches the next chunk while the current one plays.
- **Bundled agent skill**: Install, update (via MD5 check), or uninstall the `pedal-macos-tts` skill directly from Settings so coding agents know when and how to speak to you.

## Requirements

- Apple Silicon Mac (`arm64`)
- macOS 14.0 or later
- Xcode with the Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain` if prompted)

## Quick Start

### Build the app

MLX requires compiled Metal shaders, so build with `xcodebuild` via the provided script:

```bash
scripts/build-app.sh
```

This outputs `build/PedalMacOSTTS.app`.

### Install and launch

To build, install to `~/Applications/PedalMacOSTTS.app`, and launch immediately:

```bash
scripts/install-app.sh
```

## Usage

Once the server is enabled in the menu bar (default port `7499`, configurable in Settings):

### Plain text

Speaks with your currently selected voice and speed:

```bash
printf 'Build finished and all tests pass.' | nc -u -w0 127.0.0.1 7499
```

### JSON overrides

Override `voice` and/or `speed` (`0.5`–`2.0`) for a single message:

```bash
printf '%s' '{"text": "Deployment is done.", "voice": "bf_emma", "speed": 1.1}' | nc -u -w0 127.0.0.1 7499
```

### Python

```python
import json, socket

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
payload = json.dumps({"text": "Hello from Python!", "voice": "am_michael"}).encode()
sock.sendto(payload, ("127.0.0.1", 7499))
```

### Stop speaking

Immediately stops playback and clears any queued chunks:

```bash
printf '%s' '{"command": "stop"}' | nc -u -w0 127.0.0.1 7499
```

## Architecture

The project uses an interface-first, dependency-injected SwiftPM layout so all business logic is tested in memory without GPU, audio, or network dependencies:

- `Sources/PedalMacOSTTSInterfaces` — protocols and `Sendable` value models only.
- `Sources/PedalMacOSTTSModules` — pure implementations and thin IO edges (`UserDefaults`, `Network.framework`, `AVAudioEngine`, `FileManager`, `os.Logger`).
- `Sources/PedalMacOSTTSKokoro` — `KokoroSpeechSynthesizer`, the only target importing MLX.
- `Sources/PedalMacOSTTS` — SwiftUI `MenuBarExtra` app, Settings window, and `Container` composition root.
- `Tests/PedalMacOSTTSTests` — Swift Testing unit and integration tests using in-memory fakes.

## Development

Run the full unit and integration test suite (no GPU, audio device, or network required):

```bash
swift test
```

Stream live application logs:

```bash
log stream --predicate 'subsystem == "com.pedal.macos-tts"'
```

See [AGENTS.md](AGENTS.md) and [specs/README.md](specs/README.md) for development guidelines and feature specifications.
