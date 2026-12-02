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

        Window("Pedal macOS TTS Settings", id: SettingsView.windowID) {
            SettingsView(engine: container.engine)
        }
        .windowResizability(.contentSize)
    }
}
