import PedalMacOSTTSInterfaces

/// Snippets for bash and Python that send text to the server on a given port.
public struct DefaultUsageExampleProvider: UsageExampleProvider {
    public init() {}

    public func examples(port: UInt16) -> [UsageExample] {
        [
            UsageExample(
                title: "Bash (no tools needed)",
                code: "echo \"Build finished\" > /dev/udp/127.0.0.1/\(port)"
            ),
            UsageExample(
                title: "Bash with netcat",
                code: "printf '%s' \"Tests passed\" | nc -u -w1 127.0.0.1 \(port)"
            ),
            UsageExample(
                title: "Bash, choosing voice and speed (JSON)",
                code: """
                printf '%s' '{"text": "Cheerio", "voice": "bm_george", "speed": 1.1}' | nc -u -w1 127.0.0.1 \(port)
                """
            ),
            UsageExample(
                title: "Python",
                code: """
                import json, socket

                def say(text, voice=None, speed=None):
                    message = {"text": text, "voice": voice, "speed": speed}
                    payload = json.dumps({k: v for k, v in message.items() if v is not None})
                    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                        sock.sendto(payload.encode("utf-8"), ("127.0.0.1", \(port)))

                say("Hello from Python")
                """
            ),
            UsageExample(
                title: "Stop speaking",
                code: "printf '%s' '{\"command\": \"stop\"}' | nc -u -w1 127.0.0.1 \(port)"
            ),
        ]
    }
}
