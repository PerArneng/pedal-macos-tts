import PedalMacOSTTSInterfaces

/// The Claude Code skill shipped with the app, rendered for the server's port.
///
/// Changing this text changes its digest, so every installed copy shows "differs" and offers an update.
public struct PedalMacOSTTSSkillRenderer: SkillRenderer {
    public let skillName = "pedal-macos-tts"

    public init() {}

    public func render(port: UInt16) -> String {
        Self.template.replacingOccurrences(of: "{{PORT}}", with: String(port))
    }

    private static let template = #"""
    ---
    name: pedal-macos-tts
    description: Speak text out loud on this Mac through the local Pedal macOS TTS menu bar server (Kokoro voices, UDP on 127.0.0.1:{{PORT}}). Use when the user asks you to say, speak, read aloud, announce or tell them something by voice, asks to be told out loud when a task finishes or needs their input, asks for spoken status updates, or asks which voices are available. Installed and kept up to date by the Pedal macOS TTS app.
    ---

    # Speak out loud with Pedal macOS TTS

    The Pedal macOS TTS menu bar app listens on UDP `127.0.0.1:{{PORT}}` and speaks what it receives. One datagram is one
    message. Sending is fire-and-forget: there is no reply. If the server is off, nothing happens. That is not an
    error: do not retry, check the port, or troubleshoot unless the user asks.

    ## Send text

    Plain text is spoken with the voice and speed the user picked in the app:

    ```bash
    printf '%s' "The build finished and all tests pass." > /dev/udp/127.0.0.1/{{PORT}}
    ```

    To choose the voice or speed for one message, send a JSON object (`speed` is 0.5 to 2.0):

    ```bash
    printf '%s' '{"text": "Deployment is done.", "voice": "bf_emma", "speed": 1.1}' | nc -u -w1 127.0.0.1 {{PORT}}
    ```

    For text with quotes or other characters that are awkward in shell JSON, build the JSON in Python:

    ```bash
    python3 -c 'import json, socket, sys; socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(json.dumps({"text": sys.argv[1], "voice": sys.argv[2]}).encode(), ("127.0.0.1", {{PORT}}))' "It's done, and it's green." "am_michael"
    ```

    Stop speaking and drop everything queued:

    ```bash
    printf '%s' '{"command": "stop"}' | nc -u -w1 127.0.0.1 {{PORT}}
    ```

    ## When to speak

    - When the user asks for it: "say", "tell me out loud", "read this to me", "announce when done".
    - When the user asked to be told by voice when a long task finishes, or when you are blocked waiting for them.
    - Spoken status updates only if the user asked for them, in this session or in their agent instructions.
    - Not on every step, and not as a replacement for your written answer. The written answer still comes too.

    ## What to say

    - Short: one or two sentences, under about 40 words. Messages queue up, so send one message, not a series.
    - Written for the ear: no markdown, code, file paths, URLs, hashes or long numbers. Say "the config file", not
      `src/config/settings.yaml`; say "three tests failed", not the test names, unless the user wants them read.
    - Lead with the outcome: "Done. All 38 tests pass." rather than describing the steps you took.
    - The text must be in the voice's language. Plain text uses the user's chosen voice, so only pass `voice` when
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
}
