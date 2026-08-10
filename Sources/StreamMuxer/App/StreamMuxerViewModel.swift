import Foundation
import SwiftUI

@MainActor
final class StreamMuxerViewModel: ObservableObject {
    @Published var files: [MediaFile] = []
    @Published var streamSettings: [String: StreamSettings] = [:]
    @Published var exportFormat: OutputFormat = .mkv {
        didSet { updateSuggestedOutputURLIfNeeded() }
    }
    @Published var exportOutputURL: URL?
    @Published var isExporting = false
    @Published var exportProgress: TranscodeProgress?
    @Published var exportError: String?
    @Published var showExportError = false
    @Published var statusMessage: String?
    @Published var ffmpegLog: String?
    @Published var showLog = false
    @Published var capabilities: FFmpegCapabilities?
    @Published var capabilitiesError: String?
    @Published var tempDirectoryStatus: TempDirectoryStatus?

    private let probeService = ProbeService()
    private let commandBuilder = FFmpegCommandBuilder()
    private let capabilityScanner = FFmpegCapabilityScanner()
    private var runner: FFmpegRunner?
    private var didUserSetOutputURL = false

    init() {
        Task { await checkEnvironment() }
        // Support `StreamMuxer file1.mkv file2.mp4` from the command line.
        let argumentFiles = CommandLine.arguments.dropFirst()
            .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        if !argumentFiles.isEmpty {
            addFiles(argumentFiles)
        }
    }

    // MARK: - Environment check (temp dir + FFmpeg tools)

    /// Startup environment check: first make sure the temporary directory is
    /// usable (ffmpeg/ffprobe children inherit TMPDIR), then detect the tools
    /// and their capabilities.
    func checkEnvironment() async {
        tempDirectoryStatus = TempDirectoryManager.resolveAndApply()
        capabilitiesError = nil
        do {
            capabilities = try await capabilityScanner.scan()
        } catch {
            capabilities = nil
            capabilitiesError = error.localizedDescription
        }
    }

    func chooseTempDirectory(_ url: URL) {
        tempDirectoryStatus = TempDirectoryManager.setUserDirectory(url)
    }

    func resetTempDirectory() {
        tempDirectoryStatus = TempDirectoryManager.clearUserDirectory()
    }

    // MARK: - Stream settings

    func settings(for stream: MediaStream) -> StreamSettings {
        streamSettings[stream.id] ?? StreamSettings()
    }

    func updateSettings(for streamId: String, _ mutate: (inout StreamSettings) -> Void) {
        var updated = streamSettings[streamId] ?? StreamSettings()
        mutate(&updated)
        streamSettings[streamId] = updated
    }

    func setDisposition(_ disposition: StreamDisposition, for stream: MediaStream) {
        updateSettings(for: stream.id) { settings in
            settings.disposition = disposition
            guard disposition == .transcode, let capabilities else { return }
            if stream.type == .video, settings.video == nil {
                let families = capabilities.availableVideoFamilies
                let family = families.contains(.hevc) ? .hevc : families.first
                if let family, let encoder = capabilities.videoEncoders(for: family).first {
                    settings.video = VideoTranscodeOptions(encoderId: encoder.id)
                }
            }
            if stream.type == .audio, settings.audio == nil {
                let encoder = capabilities.availableAudioEncoders.first { $0.id == "aac" }
                    ?? capabilities.availableAudioEncoders.first
                if let encoder {
                    settings.audio = AudioTranscodeOptions(encoderId: encoder.id, bitrateKbps: encoder.defaultBitrateKbps)
                }
            }
        }
    }

    var includedStreams: [MediaStream] {
        files.flatMap(\.streams).filter { settings(for: $0).disposition != .discard }
    }

    // MARK: - Files

    func addFiles(_ urls: [URL]) {
        for url in urls {
            guard url.isFileURL else { continue }
            let ext = url.pathExtension.lowercased()
            guard ext == "mkv" || ext == "mp4" || ext == "mov" else { continue }
            guard !files.contains(where: { $0.url == url }) else { continue }
            let file = MediaFile(url: url, isProbing: true)
            files.append(file)
            Task {
                do {
                    let probeResult = try await probeService.probe(url: url)
                    applyProbeResult(.success(probeResult), fileId: file.id)
                } catch {
                    applyProbeResult(.failure(error), fileId: file.id)
                }
            }
        }
    }

    private func applyProbeResult(_ result: Result<ProbeResult, Error>, fileId: String) {
        guard let index = files.firstIndex(where: { $0.id == fileId }) else { return }
        var updated = files[index]
        updated.isProbing = false
        switch result {
        case .success(let probe):
            updated.streams = probe.streams
            updated.durationSeconds = probe.durationSeconds
            updated.formatName = probe.formatName
            updated.sizeBytes = probe.sizeBytes
            updated.bitRate = probe.bitRate
            updated.chapterCount = probe.chapterCount
            updated.probeError = probe.streams.isEmpty ? "No supported streams found in this file." : nil
            // Every detected stream defaults to lossless copy (never modify
            // anything the user didn't explicitly change).
            for stream in probe.streams where streamSettings[stream.id] == nil {
                streamSettings[stream.id] = StreamSettings()
            }
        case .failure(let error):
            updated.probeError = error.localizedDescription
        }
        files[index] = updated
        updateSuggestedOutputURLIfNeeded()
    }

    func removeFile(id: String) {
        guard let file = files.first(where: { $0.id == id }) else { return }
        for stream in file.streams {
            streamSettings.removeValue(forKey: stream.id)
        }
        files.removeAll { $0.id == id }
        updateSuggestedOutputURLIfNeeded()
    }

    // MARK: - Command building / validation

    /// Built lazily from the current configuration; failure carries the
    /// container-compatibility (or other) validation error to show in the UI.
    var builtCommand: Result<BuiltCommand, Error>? {
        guard let outputURL = exportOutputURL else { return nil }
        guard files.contains(where: { !$0.streams.isEmpty }) else { return nil }
        let session = ExportSession(
            sourceFiles: files,
            streamSettings: streamSettings,
            outputFormat: exportFormat,
            outputURL: outputURL
        )
        return Result { try commandBuilder.build(session: session) }
    }

    var configurationIssue: String? {
        if case .failure(let error) = builtCommand {
            return error.localizedDescription
        }
        return nil
    }

    var commandPreview: String? {
        if case .success(let command) = builtCommand {
            return command.previewText
        }
        return nil
    }

    var canExport: Bool {
        guard capabilities != nil, !isExporting else { return false }
        if case .success = builtCommand { return true }
        return false
    }

    // MARK: - Export

    func setExportOutputURL(_ url: URL?, userInitiated: Bool) {
        exportOutputURL = url
        if userInitiated {
            didUserSetOutputURL = url != nil
        }
    }

    func export() {
        guard capabilities != nil else {
            presentError("FFmpeg is not available. Fix the installation and retry.")
            return
        }
        guard let outputURL = exportOutputURL else {
            presentError("Choose an output file.")
            return
        }
        let command: BuiltCommand
        switch builtCommand {
        case .success(let built):
            command = built
        case .failure(let error):
            presentError(error.localizedDescription)
            return
        case nil:
            presentError("Select at least one stream.")
            return
        }

        let contributingFiles = files.filter { file in
            file.streams.contains { settings(for: $0).disposition != .discard }
        }
        let totalDuration = contributingFiles.compactMap(\.durationSeconds).max()
        let accessedURLs = (contributingFiles.map(\.url) + [outputURL])
            .filter { $0.startAccessingSecurityScopedResource() }

        let runner = FFmpegRunner()
        self.runner = runner
        isExporting = true
        exportProgress = TranscodeProgress(fraction: 0, totalDurationSeconds: totalDuration)
        statusMessage = nil
        ffmpegLog = nil
        exportError = nil

        Task {
            do {
                let log = try await runner.run(
                    command: command,
                    totalDurationSeconds: totalDuration
                ) { [weak self] progress in
                    Task { @MainActor in
                        self?.exportProgress = progress
                    }
                }
                ffmpegLog = log.isEmpty ? nil : log
                exportProgress?.fraction = 1
                statusMessage = "Export completed: \(outputURL.lastPathComponent)"
            } catch let error as TranscodeError {
                ffmpegLog = error.log.isEmpty ? nil : error.log
                exportProgress = nil
                if case .cancelled = error {
                    // Remove the partial output; a truncated file is worse than none.
                    try? FileManager.default.removeItem(at: outputURL)
                    statusMessage = "Export cancelled."
                } else {
                    presentError(error.localizedDescription)
                }
            } catch {
                exportProgress = nil
                presentError(error.localizedDescription)
            }
            isExporting = false
            self.runner = nil
            for url in accessedURLs {
                url.stopAccessingSecurityScopedResource()
            }
        }
    }

    func cancelExport() {
        runner?.cancel()
    }

    private func presentError(_ message: String) {
        exportError = message
        showExportError = true
    }

    // MARK: - Output suggestion

    private func updateSuggestedOutputURLIfNeeded() {
        guard !didUserSetOutputURL else { return }
        guard let sourceFile = preferredSourceFileForOutput() else {
            exportOutputURL = nil
            return
        }
        let directory = sourceFile.url.deletingLastPathComponent()
        let baseName = sourceFile.url.deletingPathExtension().lastPathComponent
        let stem = baseName.hasSuffix("_conf") ? baseName : "\(baseName)_conf"
        // Never suggest a path that collides with a loaded input file
        // (e.g. an input already named "*_conf.mkv"): ffmpeg would truncate
        // the input while reading it.
        let inputPaths = Set(files.map { $0.url.standardizedFileURL.path })
        var candidate = directory.appendingPathComponent("\(stem).\(exportFormat.fileExtension)")
        var counter = 2
        while inputPaths.contains(candidate.standardizedFileURL.path) {
            candidate = directory.appendingPathComponent("\(stem)\(counter).\(exportFormat.fileExtension)")
            counter += 1
        }
        exportOutputURL = candidate
    }

    private func preferredSourceFileForOutput() -> MediaFile? {
        files.first { file in
            file.streams.contains { settings(for: $0).disposition != .discard }
        }
    }
}
