import AppKit
import PedalMacOSTTSInterfaces
import SwiftUI

/// The status bar menu: on/off, status, a quick voice picker, settings and quit.
struct MenuContent: View {
    let engine: any Engine
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(engine.status.title)

        Toggle("TTS Server Enabled", isOn: Binding(
            get: { engine.settings.enabled },
            set: { enabled in Task { await engine.setEnabled(enabled) } }
        ))

        Divider()

        Picker("Voice", selection: Binding(get: { engine.settings.voice }, set: { engine.setVoice($0) })) {
            ForEach(engine.voiceGroups) { group in
                Section(group.language) {
                    ForEach(group.voices) { voice in
                        Text(voice.name).tag(voice.id)
                    }
                }
            }
        }

        Button("Stop Speaking") { Task { await engine.stopSpeaking() } }

        Divider()

        Button("Live View") {
            openWindow(id: LiveView.windowID)
            NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut("l")

        Button("Settings…") {
            openWindow(id: SettingsView.windowID)
            NSApp.activate(ignoringOtherApps: true)
        }
        .keyboardShortcut(",")

        Button("Quit Pedal macOS TTS") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
