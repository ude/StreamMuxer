import SwiftUI
import AppKit

@main
struct StreamMuxerApp: App {
    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
        Task { @MainActor in
            SnapshotSupport.runIfRequested()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 960, minHeight: 620)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 900, height: 600)
    }
}
