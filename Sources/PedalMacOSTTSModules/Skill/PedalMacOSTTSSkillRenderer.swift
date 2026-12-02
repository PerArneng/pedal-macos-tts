import PedalMacOSTTSInterfaces

/// The Claude Code skill shipped with the app, rendered for the server's port.
///
/// Includes `SKILL.md` and the bundled Python 3 CLI (`scripts/speak.py`) that builds JSON payloads and splits
/// long messages (> 1024 bytes) into `msg_<hex>-num_<index>_<total>:` UDP packets sent in parallel.
/// Changing any rendered file changes the bundle digest, so installed copies show "differs" and offer an update.
public struct PedalMacOSTTSSkillRenderer: SkillRenderer {
    public let skillName = "pedal-macos-tts"

    public init() {}

    public func render(port: UInt16, skillDirectory: String) -> String {
        Self.skillTemplate
            .replacingOccurrences(of: "{{PORT}}", with: String(port))
            .replacingOccurrences(of: "{{SKILL_DIR}}", with: skillDirectory)
    }

    public func renderFiles(port: UInt16, skillDirectory: String) -> [SkillFile] {
        [
            SkillFile(relativePath: "SKILL.md", content: render(port: port, skillDirectory: skillDirectory), executable: false),
            SkillFile(
                relativePath: "scripts/speak.py",
                content: Self.scriptTemplate.replacingOccurrences(of: "{{PORT}}", with: String(port)),
                executable: true
            ),
        ]
    }

    private static let skillTemplate = #"""
    ---
    name: pedal-macos-tts
    description: Speak text out loud on this Mac through the local Pedal macOS TTS menu bar server (Kokoro voices, UDP on 127.0.0.1:{{PORT}}). Use when the user asks you to say, speak, read aloud, announce or tell them something by voice, asks to be told out loud when a task finishes or needs their input, asks for spoken status updates, or asks which voices are available. Installed and kept up to date by the Pedal macOS TTS app.
    ---

    # Speak out loud with Pedal macOS TTS

    The Pedal macOS TTS menu bar app listens on UDP `127.0.0.1:{{PORT}}` and speaks what it receives. Sending is
    fire-and-forget: there is no reply. If the server is off, nothing happens. That is not an error: do not retry,
    check the port, or troubleshoot unless the user asks.

    ## Send text (recommended: bundled Python CLI)

    Use the bundled `scripts/speak.py` helper (zero external dependencies, Python 3 stdlib only). It builds valid JSON
    and automatically splits messages longer than 1024 bytes into numbered UDP packets (`msg_<hex>-num_<index>_<total>:`)
    sent in parallel, which the server reassembles in order:

    ```bash
    python3 {{SKILL_DIR}}/scripts/speak.py "The build finished and all tests pass."
    ```

    Choose a voice or speed (`0.5` to `2.0`) for one message:

    ```bash
    python3 {{SKILL_DIR}}/scripts/speak.py --voice bf_emma --speed 1.1 "Deployment is done."
    ```

    Pipe long text via stdin (automatically split into packets and reassembled by the server):

    ```bash
    printf '%s' "A long paragraph..." | python3 {{SKILL_DIR}}/scripts/speak.py
    ```

    Stop speaking and drop everything queued:

    ```bash
    python3 {{SKILL_DIR}}/scripts/speak.py --stop
    ```

    ## Raw UDP protocol

    For short one-liners without the script, you can send UTF-8 plain text or JSON directly to `127.0.0.1:{{PORT}}`:

    ```bash
    printf '%s' '{"text": "Deployment is done.", "voice": "bf_emma", "speed": 1.1}' | nc -u -w0 127.0.0.1 {{PORT}}
    ```

    Messages over 1024 bytes must be split with the prefix `msg_<hex>-num_<index>_<total>:` (1-based index; all parts
    must arrive within 3 seconds or the message is discarded). Always prefer `scripts/speak.py` for long messages or
    text containing quotes.

    ## When to speak

    - When the user asks for it: "say", "tell me out loud", "read this to me", "announce when done".
    - When the user asked to be told by voice when a long task finishes, or when you are blocked waiting for them.
    - Spoken status updates only if the user asked for them, in this session or in their agent instructions.
    - Not on every step, and not as a replacement for your written answer. The written answer still comes too.

    ## What to say

    - Short: one or two sentences, under about 40 words, unless the user specifically asks you to read something longer.
    - Written for the ear: no markdown, code, file paths, URLs, hashes or long numbers. Say "the config file", not
      `src/config/settings.yaml`; say "three tests failed", not the test names, unless the user wants them read.
    - Lead with the outcome: "Done. All 38 tests pass." rather than describing the steps you took.
    - The text must be in the voice's language. Plain text uses the user's chosen voice, so only pass `--voice` when
      the user asks for one, or for text in another language.

    ## Voices

    | Language | Female | Male |
    |---|---|---|
    | American English | af_heart, af_alloy, af_aoede, af_bella, af_jessica, af_kore, af_nicole, af_nova, af_river, af_sarah, af_sky | am_adam, am_echo, am_eric, am_fenrir, am_liam, am_michael, am_onyx, am_puck, am_santa |
    | British English | bf_alice, bf_emma, bf_isabella, bf_lily | bm_daniel, bm_fable, bm_george, bm_lewis |
    | Spanish | ef_dora | em_alex, em_santa |
    | French | ff_siwis | |
    | Hindi | hf_alpha, hf_beta | hm_omega, hm_psi |
    | Italian | if_sara | im_nicola |
    | Japanese | jf_alpha, jf_gongitsune, jf_nezumi, jf_tebukuro | jm_kumo |
    | Portuguese (Brazil) | pf_dora | pm_alex, pm_santa |
    | Chinese (Mandarin) | zf_xiaobei, zf_xiaoni, zf_xiaoxiao, zf_xiaoyi | zm_yunjian, zm_yunxi, zm_yunxia, zm_yunyang |

    An unknown voice falls back to the user's chosen one. The first message in a new language can take a few
    seconds longer while its pronunciation data loads.

    """#

    private static let scriptTemplate = #"""
    #!/usr/bin/env python3
    """Send text or commands to the local Pedal macOS TTS UDP server.

    Builds a JSON payload and, if it exceeds --max-bytes (default 1024), splits it into
    numbered packets prefixed with `msg_<hex>-num_<index>_<total>:` and sends them in
    parallel over UDP to 127.0.0.1:{{PORT}}.
    """

    from __future__ import annotations

    import argparse
    import concurrent.futures
    import json
    import secrets
    import socket
    import sys

    DEFAULT_HOST = "127.0.0.1"
    DEFAULT_PORT = {{PORT}}
    DEFAULT_MAX_BYTES = 1024


    def build_packets(payload: bytes, max_bytes: int, msg_id: str | None = None) -> list[bytes]:
        if len(payload) <= max_bytes:
            return [payload]

        token = msg_id or secrets.token_hex(3)
        # Reserve room for `msg_<token>-num_<idx>_<total>:` header.
        sample_header = f"msg_{token}-num_9999_9999:".encode("ascii")
        chunk_size = max(1, max_bytes - len(sample_header))
        chunks = [payload[i : i + chunk_size] for i in range(0, len(payload), chunk_size)]
        total = len(chunks)
        return [
            f"msg_{token}-num_{index}_{total}:".encode("ascii") + chunk
            for index, chunk in enumerate(chunks, start=1)
        ]


    def send_packets(packets: list[bytes], host: str, port: int) -> None:
        if len(packets) == 1:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                sock.sendto(packets[0], (host, port))
            return

        def _send(packet: bytes) -> None:
            with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                sock.sendto(packet, (host, port))

        workers = min(len(packets), 16)
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(_send, packets))


    def parse_args(argv: list[str]) -> argparse.Namespace:
        parser = argparse.ArgumentParser(
            description="Speak text through the local Pedal macOS TTS UDP server."
        )
        parser.add_argument("text", nargs="?", help="Text to speak (reads stdin if omitted or '-')")
        parser.add_argument("-v", "--voice", help="Voice ID override (e.g. bf_emma)")
        parser.add_argument("-s", "--speed", type=float, help="Speed override (0.5 to 2.0)")
        parser.add_argument("--stop", action="store_true", help="Stop speaking and clear the queue")
        parser.add_argument("--host", default=DEFAULT_HOST, help=f"Server host (default: {DEFAULT_HOST})")
        parser.add_argument("-p", "--port", type=int, default=DEFAULT_PORT, help=f"UDP port (default: {DEFAULT_PORT})")
        parser.add_argument(
            "--max-bytes",
            type=int,
            default=DEFAULT_MAX_BYTES,
            help=f"Maximum UDP datagram size before splitting (default: {DEFAULT_MAX_BYTES})",
        )
        return parser.parse_args(argv)


    def main(argv: list[str]) -> int:
        args = parse_args(argv)
        if args.stop:
            body: dict[str, object] = {"command": "stop"}
        else:
            text = sys.stdin.read() if args.text is None or args.text == "-" else args.text
            text = text.strip()
            if not text:
                return 0
            body = {"text": text}
            if args.voice:
                body["voice"] = args.voice
            if args.speed is not None:
                body["speed"] = args.speed

        payload = json.dumps(body, ensure_ascii=False).encode("utf-8")
        packets = build_packets(payload, max_bytes=max(1, args.max_bytes))
        send_packets(packets, args.host, args.port)
        return 0


    if __name__ == "__main__":
        raise SystemExit(main(sys.argv[1:]))
    """#
}
