import PedalMacOSTTSInterfaces
import SwiftUI

@main
struct PedalMacOSTTSApp: App {
    @State private var container = Container()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(engine: container.engine)
        } label: {
            Image(systemName: container.engine.status.symbolName)
                .accessibilityLabel(container.engine.status.title)
        }

        Window("Live View", id: LiveView.windowID) {
            LiveView(engine: container.engine)
        }
        .defaultSize(width: 620, height: 420)

        Window("Pedal macOS TTS Settings", id: SettingsView.windowID) {
            SettingsView(engine: container.engine)
        }
        .windowResizability(.contentSize)
    }
}
