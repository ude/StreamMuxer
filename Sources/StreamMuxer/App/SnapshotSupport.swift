import AppKit
import SwiftUI

/// Hidden documentation helper: `StreamMuxer file.mkv --snapshot out.png`
/// loads the file, stages a representative configuration, renders the UI
/// into an offscreen window and writes it as a PNG, then quits.
/// Inert unless the flag is passed. Used to generate README screenshots.
enum SnapshotSupport {
    private static var window: NSWindow?

    @MainActor
    static func runIfRequested() {
        guard let index = CommandLine.arguments.firstIndex(of: "--snapshot"),
              index + 1 < CommandLine.arguments.count else { return }
        let outputPath = CommandLine.arguments[index + 1]

        let viewModel = StreamMuxerViewModel()
        let hostingView = NSHostingView(rootView: ContentView(viewModel: viewModel))
        hostingView.frame = NSRect(x: 0, y: 0, width: 1040, height: 700)
        let snapshotWindow = NSWindow(
            contentRect: hostingView.frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        snapshotWindow.title = "StreamMuxer"
        snapshotWindow.contentView = hostingView
        window = snapshotWindow

        // Wait for the capability scan and file probing, stage a
        // representative configuration, then render.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if let file = viewModel.files.first {
                if let video = file.streams.first(where: { $0.type == .video }) {
                    viewModel.setDisposition(.transcode, for: video)
                }
                let audios = file.streams.filter { $0.type == .audio }
                if audios.count > 1, let last = audios.last {
                    viewModel.setDisposition(.transcode, for: last)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                capture(snapshotWindow, to: outputPath)
                exit(0)
            }
        }
    }

    @MainActor
    private static func capture(_ window: NSWindow, to path: String) {
        // The content view's superview (theme frame) includes the title bar.
        guard let view = window.contentView?.superview ?? window.contentView else {
            NSLog("SnapshotSupport: no view to render")
            return
        }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            NSLog("SnapshotSupport: could not create bitmap rep")
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            NSLog("SnapshotSupport: PNG encoding failed")
            return
        }
        do {
            try png.write(to: URL(fileURLWithPath: path))
            NSLog("SnapshotSupport: wrote %@", path)
        } catch {
            NSLog("SnapshotSupport: write failed: %@", error.localizedDescription)
        }
    }
}
