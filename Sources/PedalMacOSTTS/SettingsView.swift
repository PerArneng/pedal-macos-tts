import AppKit
import PedalMacOSTTSInterfaces
import SwiftUI

/// Settings window. Reads engine state and calls engine methods; no logic of its own.
struct SettingsView: View {
    static let windowID = "settings"

    let engine: any Engine
    @State private var portText = ""
    @State private var testText = "Hello! This is how I sound."

    var body: some View {
        Form {
            Section("Server") {
                Toggle("Enabled", isOn: Binding(
                    get: { engine.settings.enabled },
                    set: { enabled in Task { await engine.setEnabled(enabled) } }
                ))
                LabeledContent("Status") {
                    Label(engine.status.title, systemImage: engine.status.symbolName)
                }
                LabeledContent("UDP port") {
                    HStack {
                        TextField("Port", text: $portText)
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                            .onSubmit(applyPort)
                        Button("Apply", action: applyPort)
                            .disabled(parsedPort == nil || parsedPort == engine.settings.port)
                    }
                }
                Text("Listens on 127.0.0.1 only. Ports \(SpeechSettings.portRange.lowerBound)–\(SpeechSettings.portRange.upperBound).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Voice") {
                Picker("Voice", selection: Binding(get: { engine.settings.voice }, set: { engine.setVoice($0) })) {
                    ForEach(engine.voiceGroups) { group in
                        Section(group.language) {
                            ForEach(group.voices) { voice in
                                Text("\(voice.name) (\(voice.isFemale ? "female" : "male"))").tag(voice.id)
                            }
                        }
                    }
                }
                LabeledContent("Speed") {
                    HStack {
                        Slider(
                            value: Binding(get: { engine.settings.speed }, set: { engine.setSpeed($0) }),
                            in: SpeechSettings.speedRange,
                            step: 0.05
                        )
                        Text(String(format: "%.2f×", engine.settings.speed))
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                    }
                }
                HStack {
                    TextField("Text to try", text: $testText)
                    Button("Test Voice") { Task { await engine.speak(testText) } }
                        .disabled(!isListening)
                    Button("Stop") { Task { await engine.stopSpeaking() } }
                }
                if !isListening {
                    Text("Turn the server on to test voices.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Claude Code skill") {
                LabeledContent("Status") {
                    Label(engine.skillStatus.title, systemImage: skillSymbol)
                        .foregroundStyle(engine.skillStatus == .upToDate ? .green : .primary)
                }
                LabeledContent("Location") {
                    Text(engine.skillDirectory.path.replacingOccurrences(
                        of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                }
                HStack {
                    switch engine.skillStatus {
                    case .notInstalled, .error:
                        Button("Install Skill") { engine.installSkill() }
                    case .differs:
                        Button("Update Skill") { engine.installSkill() }
                    case .upToDate:
                        EmptyView()
                    }
                    if engine.skillStatus.isInstalled {
                        Button("Uninstall Skill") { engine.uninstallSkill() }
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting(
                                [engine.skillDirectory.appendingPathComponent("SKILL.md")])
                        }
                    }
                    Spacer()
                    Button("Recheck") { engine.refreshSkillStatus() }
                }
                Text("Teaches Claude Code when and how to speak through this server. It includes the port, so changing the port asks for an update. Compared by MD5 with the bundled version.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Send text from a script") {
                Text("One UDP datagram is one message: plain UTF-8 text, or JSON with \"text\", \"voice\" and \"speed\".")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(engine.usageExamples) { example in
                    CodeSnippet(example: example)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560)
        .frame(minHeight: 600)
        .onAppear {
            portText = String(engine.settings.port)
            engine.refreshSkillStatus()
        }
    }

    private var skillSymbol: String {
        switch engine.skillStatus {
        case .upToDate: "checkmark.circle.fill"
        case .differs: "arrow.triangle.2.circlepath.circle"
        case .notInstalled: "circle.dashed"
        case .error: "exclamationmark.triangle"
        }
    }

    private var isListening: Bool {
        if case .listening = engine.status { return true }
        return false
    }

    private var parsedPort: UInt16? {
        guard let port = UInt16(portText.trimmingCharacters(in: .whitespaces)),
              SpeechSettings.portRange.contains(port) else { return nil }
        return port
    }

    private func applyPort() {
        guard let port = parsedPort else { return }
        Task { await engine.setPort(port) }
    }
}

/// A titled, selectable code block with a copy button.
private struct CodeSnippet: View {
    let example: UsageExample
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(example.title).font(.subheadline.weight(.semibold))
                Spacer()
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(example.code, forType: .string)
                    copied = true
                }
                .controlSize(.small)
            }
            Text(example.code)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        }
        .onChange(of: example.code) { copied = false }
    }
}
