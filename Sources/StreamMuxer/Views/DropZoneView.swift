import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Foundation

struct DropZoneView: View {
    let onDrop: ([URL]) -> Void
    @State private var isTargeted = false
    
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(isTargeted ? Color.accentColor.opacity(0.15) : Color(nsColor: .quaternaryLabelColor).opacity(0.5))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isTargeted ? Color.accentColor : Color.clear, lineWidth: 2)
                )
            VStack(spacing: 8) {
                Image(systemName: "film.stack")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text("Drag MKV, MP4 or MOV files here")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("Or add more files anytime")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Button("Choose files…") {
                    pickFiles()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
        .dropDestination(for: URL.self) { urls, _ in
            let resolved = resolveDroppedURLs(urls)
            guard !resolved.isEmpty else { return false }
            onDrop(resolved)
            return true
        } isTargeted: { inside in
            isTargeted = inside
        }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.movie, .mpeg4Movie, UTType(filenameExtension: "mkv") ?? .data]
        if panel.runModal() == .OK {
            let resolved = resolveDroppedURLs(panel.urls)
            guard !resolved.isEmpty else { return }
            onDrop(resolved)
        }
    }

    private func resolveDroppedURLs(_ urls: [URL]) -> [URL] {
        urls.flatMap { url -> [URL] in
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                let didStartAccess = url.startAccessingSecurityScopedResource()
                defer {
                    if didStartAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                return (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil))
                    .map { $0.filter { ["mkv", "mp4", "mov"].contains($0.pathExtension.lowercased()) } } ?? []
            }
            return ["mkv", "mp4", "mov"].contains(url.pathExtension.lowercased()) ? [url] : []
        }
    }
}
