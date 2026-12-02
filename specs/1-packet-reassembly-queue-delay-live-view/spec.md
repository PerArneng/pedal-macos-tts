---
id: 1
name: packet-reassembly-queue-delay-live-view
description: Multi-packet UDP reassembly with bundled Python CLI in skill, configurable inter-message queue delay, and fading Live View window
---

# 1-packet-reassembly-queue-delay-live-view

## Goal

1. **Multi-packet UDP reassembly & bundled Python CLI:** Support arbitrarily long JSON/text messages over UDP without hitting the 1024-byte `nc -u` chunking limit or macOS's `net.inet.udp.maxdgram` limit.
   - Packets carrying the prefix `msg_<hex>-num_<index>_<total>:` (1-based index) are buffered by message ID, reordered, and assembled once all `<total>` packets arrive.
   - Incomplete message IDs are discarded if all packets do not arrive within **3 seconds**.
   - Packets without the prefix continue to be parsed directly (100% backwards-compatible).
   - The bundled skill installs a zero-dependency Python 3 CLI (`scripts/speak.py`) alongside `SKILL.md`. It builds the JSON payload and, when the payload exceeds `--max-bytes` (default `1024`), splits it into `msg_<hex>-num_<index>_<total>:` packets and sends them in parallel.
2. **Configurable delay between queued messages:** Add a persisted `queueDelay` setting (`0.0`–`5.0` s, default `0.5` s) exposed in Settings that inserts a cancellable pause between separate queued messages (not between sentences of the same message).
3. **Live View window:** Add a **Live View** button in the menu bar menu opening a non-scrolling visualization window listing spoken TTS texts with date and time before each entry, newest at the top, smoothly fading out toward the bottom.

## Background

- `nc -u` on macOS splits stdin at 1024-byte boundaries, breaking JSON payloads mid-object, while Python/bash UDP sends fail with `EMSGSIZE` past ~9216 bytes.
- `DefaultSpeechQueue` already queues multiple messages FIFO, but speaks consecutive messages back-to-back without a configurable pause.
- Users want an ambient, glanceable Live View of recent spoken messages without a scrollable log chrome.

## Approach

### Interfaces (`Sources/PedalMacOSTTSInterfaces`)
- `Clock/Clock.swift`: injectable `now() -> Date` edge protocol.
- `Clock/Sleeper.swift`: injectable `sleep(for: Duration) async throws` edge protocol.
- `Message/PacketReassembler.swift`: actor/protocol accepting `Data`, returning assembled `Data?` once complete (or immediately for unprefixed datagrams), discarding incomplete buffers after 3 seconds.
- `Engine/SpeechLogEntry.swift`: `Sendable, Equatable, Identifiable` struct (`id`, `timestamp`, `text`, `voice`, `speed`).
- `Skill/SkillFile.swift`: `Sendable, Equatable` struct (`relativePath`, `content`, `executable`).
- Extend `SkillRenderer` with `renderFiles(port: UInt16) -> [SkillFile]` (keeping `render(port:)` for compatibility).
- Extend `FileSystem` with `setExecutable(_ url: URL) throws` (with default or explicit implementation).
- Extend `SpeechSettings` with `queueDelay: Double` (default `0.5`, range `0.0...5.0`, backwards-compatible `Codable`).
- Extend `SpeechQueue` with `setInterMessageDelay(_ seconds: Double) async` (or `queueDelay` passed per enqueue/setting).
- Extend `Engine` with `speechLog: [SpeechLogEntry]`, `setQueueDelay(_ delay: Double) async`.

### Modules (`Sources/PedalMacOSTTSModules`)
- `Clock/SystemClock.swift` & `Clock/TaskSleeper.swift`: thin edge implementations.
- `Message/DefaultPacketReassembler.swift`: actor parsing `msg_<hex>-num_<index>_<total>:` headers, buffering raw `Data` chunks in order, expiring incomplete IDs after 3 seconds via `Clock` + scheduled cleanup via `Sleeper`.
- `Speech/DefaultSpeechQueue.swift`: tracks message boundaries so `interMessageDelay` is slept between distinct enqueued messages via `Sleeper`, immediately cancellable on `stop()`.
- `Skill/PedalMacOSTTSSkillRenderer.swift`: renders `SKILL.md` (teaching agents to use `scripts/speak.py`) and `scripts/speak.py` (executable Python 3 stdlib CLI with `--voice`, `--speed`, `--stop`, `--port`, `--max-bytes`, parallel UDP sends).
- `Skill/DefaultSkillInstaller.swift`: installs, hashes (combined MD5 over all rendered files), and uninstalls all files in the skill bundle.
- `Engine/DefaultEngine.swift`: passes datagrams through `PacketReassembler` before `MessageParser`, records `SpeechLogEntry` using `Clock` (newest first, bounded), syncs `queueDelay` to `SpeechQueue`.

### App (`Sources/PedalMacOSTTS`)
- `Container.swift`: wires `SystemClock`, `TaskSleeper`, `DefaultPacketReassembler`.
- `LiveView.swift`: non-scrolling window showing date+time and TTS text, latest on top, fading down smoothly with opacity gradient and bottom fade mask.
- `MenuContent.swift`: adds **Live View** button (`⌘L`).
- `SettingsView.swift`: adds **Delay between messages** slider.
- `PedalMacOSTTSApp.swift`: registers `Window("Live View", id: LiveView.windowID)`.

## Verification

- `swift test` passes with unit tests for `DefaultPacketReassembler` (unprefixed passthrough, in-order/out-of-order reassembly, 3s timeout discard, malformed headers, duplicate/invalid indices), `DefaultSpeechQueue` (inter-message delay between messages, not between sentences, cancelled by stop), `DefaultSkillInstaller` & `PedalMacOSTTSSkillRenderer` (multi-file bundle + Python CLI), and `DefaultEngine` integration tests (multi-packet end-to-end, speechLog recording, queueDelay persistence).
- `scripts/build-app.sh` succeeds and `scripts/install-app.sh` launches the updated app.
- Live verification in running app:
  - Run `scripts/speak.py --max-bytes 35 "Testing parallel multi packet reassembly in Pedal TTS."` so a single sentence splits into many small word-sized packets sent in parallel, and verify it reassembles and speaks cleanly.
  - Send two queued messages and verify the configured inter-message delay is heard.
  - Open **Live View** from the menu bar and verify timestamped entries appear newest-first and fade down without scrolling.

## Out of scope

- Persisting the Live View history across app restarts.
- Acknowledgements or retransmissions over UDP.

## Result

Implemented and verified:
- **Multi-packet UDP reassembly:** Added `PacketReassembler` / `DefaultPacketReassembler` (with injectable `Clock` and `Sleeper` edges) parsing `msg_<hex>-num_<index>_<total>:` headers, reordering raw byte payloads in order, and discarding incomplete messages after 3 seconds. Unprefixed datagrams remain backwards-compatible.
- **Bundled Python CLI & multi-agent skill targets:** Extended `SkillRenderer` / `DefaultSkillInstaller` / `SkillTarget` to bundle and MD5-verify `SKILL.md` + executable `scripts/speak.py` independently across Claude Code (`~/.claude/skills`), Codex (`~/.codex/skills`), and Antigravity CLI (`~/.gemini/config/skills`) from Settings. `speak.py` uses Python 3 stdlib only, builds JSON payloads, splits payloads over `--max-bytes` (default `1024`) with `msg_<hex>-num_<index>_<total>:`, and sends packets in parallel.
- **Configurable queue delay:** Added `SpeechSettings.queueDelay` (`0.0`–`5.0` s, default `0.5` s, backwards-compatible `Codable`), `SpeechQueue.setInterMessageDelay(_:)`, `Engine.setQueueDelay(_:)`, and a `Queue delay` slider in `SettingsView`. Pauses only between distinct queued messages and cancels immediately on `stop()`.
- **Live View window:** Added `SpeechLogEntry`, `Engine.speechLog` (newest first, capped at 20), `LiveView` (non-scrolling window with `yyyy-MM-dd HH:mm:ss` timestamps and smooth downward opacity + bottom gradient fade), and the **Live View** (`⌘L`) menu bar button.
- **Verification:** `swift test --build-system native` passed (65 tests across 10 suites), `scripts/install-app.sh` built and launched `PedalMacOSTTS.app`, and live multi-packet (`speak.py --max-bytes 35`) and 10-message parallel queue tests were verified in the running app.
