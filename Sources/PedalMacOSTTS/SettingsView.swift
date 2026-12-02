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
                LabeledContent("Queue delay") {
                    HStack {
                        Slider(
                            value: Binding(
                                get: { engine.settings.queueDelay },
                                set: { delay in Task { await engine.setQueueDelay(delay) } }
                            ),
                            in: SpeechSettings.queueDelayRange,
                            step: 0.1
                        )
                        Text(String(format: "%.1f s", engine.settings.queueDelay))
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

            Section("Agent skills") {
                ForEach(engine.skillTargets) { target in
                    let status = engine.skillStatus(for: target)
                    let directory = engine.skillDirectory(for: target)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(target.displayName)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Label(status.title, systemImage: skillSymbol(for: status))
                                .font(.caption)
                                .foregroundStyle(status == .upToDate ? .green : .secondary)
                        }
                        Text(directory.path.replacingOccurrences(
                            of: FileManager.default.homeDirectoryForCurrentUser.path, with: "~"))
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        HStack {
                            switch status {
                            case .notInstalled, .error:
                                Button("Install") { engine.installSkill(for: target) }
                            case .differs:
                                Button("Update") { engine.installSkill(for: target) }
                            case .upToDate:
                                EmptyView()
                            }
                            if status.isInstalled {
                                Button("Uninstall") { engine.uninstallSkill(for: target) }
                                Button("Reveal") {
                                    NSWorkspace.shared.activateFileViewerSelecting(
                                        [directory.appendingPathComponent("SKILL.md")])
                                }
                            }
                        }
                        .controlSize(.small)
                    }
                    .padding(.vertical, 2)
                }
                HStack {
                    Button("Install / Update All") {
                        for target in engine.skillTargets {
                            engine.installSkill(for: target)
                        }
                    }
                    Spacer()
                    Button("Recheck") { engine.refreshSkillStatus() }
                }
                Text("Installs SKILL.md and scripts/speak.py for each agent with the current UDP port. Compared by MD5 with the bundled version.")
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

    private func skillSymbol(for status: SkillStatus) -> String {
        switch status {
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
