import AppKit
import SwiftUI

@main
struct ViceCoastApp: App {
    @State private var engine = ViceGameEngine()

    init() {
        if ScreenshotExporter.exportIfRequested() {
            exit(0)
        }
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup("Vice Coast") {
            MainView(engine: engine)
                .frame(minWidth: 920, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1100, height: 720)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Cruise") {
                    engine.startGame()
                }
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }
}
