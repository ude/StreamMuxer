import Foundation
import SwiftUI

@MainActor
final class StreamMuxerViewModel: ObservableObject {
    @Published var files: [MediaFile] = []
    @Published var selectedStreamIds: Set<String> = []
    @Published var exportFormat: OutputFormat = .mkv
    @Published var exportOutputURL: URL?
    @Published var isExporting = false
    @Published var exportProgress: Double?
    @Published var exportError: String?
    @Published var showExportError = false
    
    private let probeService = ProbeService()
    private let muxService = MuxService()
    private var didUserSetOutputURL = false
    
    var selectedStreams: [MediaStream] {
        let allStreams = files.flatMap(\.streams)
        return allStreams.filter { selectedStreamIds.contains($0.id) }
    }
    
    func addFiles(_ urls: [URL]) {
        for url in urls {
            guard url.isFileURL else { continue }
            let ext = (url.pathExtension).lowercased()
            guard ext == "mkv" || ext == "mp4" || ext == "mov" else { continue }
            guard !files.contains(where: { $0.url == url }) else { continue }
            let file = MediaFile(url: url, isProbing: true)
            files.append(file)
            let fileIndex = files.count - 1
            Task {
                do {
                    let probeResult = try await probeService.probe(url: url)
                    await MainActor.run {
                        if fileIndex < files.count, files[fileIndex].id == file.id {
                            var updated = files[fileIndex]
                            updated.streams = probeResult.streams
                            updated.durationSeconds = probeResult.durationSeconds
                            updated.isProbing = false
                            updated.probeError = probeResult.streams.isEmpty ? "No supported streams found in this file." : nil
                            files[fileIndex] = updated
                        }
                    }
                } catch {
                    await MainActor.run {
                        if fileIndex < files.count, files[fileIndex].id == file.id {
                            var updated = files[fileIndex]
                            updated.isProbing = false
                            updated.probeError = error.localizedDescription
                            files[fileIndex] = updated
                        }
                    }
                }
            }
        }
    }
    
    func removeFile(id: String) {
        files.removeAll { $0.id == id }
        let validIds = Set(files.flatMap(\.streams).map(\.id))
        selectedStreamIds = selectedStreamIds.intersection(validIds)
        updateSuggestedOutputURLIfNeeded()
    }
    
    func toggleStream(id: String) {
        if selectedStreamIds.contains(id) {
            selectedStreamIds.remove(id)
        } else {
            selectedStreamIds.insert(id)
        }
        updateSuggestedOutputURLIfNeeded()
    }

    func setExportOutputURL(_ url: URL?, userInitiated: Bool) {
        exportOutputURL = url
        if userInitiated {
            didUserSetOutputURL = url != nil
        }
    }
    
    func export() {
        guard !selectedStreams.isEmpty else {
            exportError = "Select at least one stream."
            showExportError = true
            return
        }
        guard let outputURL = exportOutputURL else {
            exportError = "Choose an output file."
            showExportError = true
            return
        }
        let session = ExportSession(
            selectedStreams: selectedStreams,
            sourceFiles: files,
            outputFormat: exportFormat,
            outputURL: outputURL
        )
        isExporting = true
        exportProgress = 0
        exportError = nil
        Task {
            do {
                try await muxService.remux(session: session) { [weak self] progress in
                    guard let self else { return }
                    Task { @MainActor in
                        self.exportProgress = progress
                    }
                }
                await MainActor.run {
                    exportProgress = 1
                    isExporting = false
                }
            } catch {
                await MainActor.run {
                    isExporting = false
                    exportProgress = nil
                    exportError = error.localizedDescription
                    showExportError = true
                }
            }
        }
    }

    private func updateSuggestedOutputURLIfNeeded() {
        guard !didUserSetOutputURL else { return }
        guard let sourceFile = preferredSourceFileForOutput() else {
            exportOutputURL = nil
            return
        }

        let directory = sourceFile.url.deletingLastPathComponent()
        let originalExtension = sourceFile.url.pathExtension
        let baseName = sourceFile.url.deletingPathExtension().lastPathComponent
        let suggestedBaseName = baseName.hasSuffix("_conf") ? baseName : "\(baseName)_conf"
        let suggestedFileName: String
        if originalExtension.isEmpty {
            suggestedFileName = suggestedBaseName
        } else {
            suggestedFileName = "\(suggestedBaseName).\(originalExtension)"
        }
        exportOutputURL = directory.appendingPathComponent(suggestedFileName)
    }

    private func preferredSourceFileForOutput() -> MediaFile? {
        for file in files {
            if file.streams.contains(where: { selectedStreamIds.contains($0.id) }) {
                return file
            }
        }
        return nil
    }
}
