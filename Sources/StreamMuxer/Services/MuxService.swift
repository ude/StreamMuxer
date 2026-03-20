import Foundation

struct MuxService {
    func remux(session: ExportSession, onProgress: @escaping @Sendable (Double) -> Void) async throws {
        guard let ffmpeg = FFmpegPaths.ffmpegPath else {
            throw MuxError.ffmpegNotFound
        }
        
        var inputs: [(URL, [MediaStream])] = []
        for file in session.sourceFiles {
            let streams = session.selectedStreams.filter { $0.fileId == file.id }
            if !streams.isEmpty {
                inputs.append((file.url, streams.sorted(by: { $0.index < $1.index })))
            }
        }
        guard !inputs.isEmpty else {
            throw MuxError.noStreamsSelected
        }
        
        var args: [String] = ["-v", "error"]
        var inputIndex = 0
        var accessedURLs: [URL] = []
        var contributingDurations: [Double] = []
        var mappedStreams: [(spec: String, type: StreamType, streamIndex: Int, order: Int)] = []
        var mappingOrder = 0
        for (url, streams) in inputs {
            if url.startAccessingSecurityScopedResource() {
                accessedURLs.append(url)
            }
            if let duration = session.sourceFiles.first(where: { $0.url == url })?.durationSeconds, duration > 0 {
                contributingDurations.append(duration)
            }
            args.append(contentsOf: ["-i", url.path])
            for stream in streams {
                mappedStreams.append((
                    spec: "\(inputIndex):\(stream.index)",
                    type: stream.type,
                    streamIndex: stream.index,
                    order: mappingOrder
                ))
                mappingOrder += 1
            }
            inputIndex += 1
        }
        defer {
            for url in accessedURLs {
                url.stopAccessingSecurityScopedResource()
            }
        }
        // ffmpeg requires stream mappings after all input declarations.
        // Desired output order: video -> audio -> subtitle -> other.
        let orderedMaps = mappedStreams.sorted { lhs, rhs in
            let lhsRank = streamTypeRank(lhs.type)
            let rhsRank = streamTypeRank(rhs.type)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            if lhs.streamIndex != rhs.streamIndex { return lhs.streamIndex < rhs.streamIndex }
            return lhs.order < rhs.order
        }
        for map in orderedMaps {
            args.append(contentsOf: ["-map", map.spec])
        }

        // Emit machine-readable progress lines to stdout.
        args.append(contentsOf: ["-progress", "pipe:1", "-nostats", "-c", "copy", "-y", session.outputURL.path])
        
        let didStartOutputAccess = session.outputURL.startAccessingSecurityScopedResource()
        defer {
            if didStartOutputAccess {
                session.outputURL.stopAccessingSecurityScopedResource()
            }
        }
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpeg)
        process.arguments = args
        let progressPipe = Pipe()
        process.standardOutput = progressPipe
        let errorPipe = Pipe()
        process.standardError = errorPipe
        let estimatedDurationSeconds = contributingDurations.max()

        let progressReaderTask = Task {
            do {
                for try await line in progressPipe.fileHandleForReading.bytes.lines {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty { continue }
                    if trimmed == "progress=end" {
                        onProgress(1)
                        continue
                    }
                    guard let estimatedDurationSeconds, estimatedDurationSeconds > 0 else { continue }
                    guard trimmed.hasPrefix("out_time_ms=") else { continue }
                    let value = String(trimmed.dropFirst("out_time_ms=".count))
                    guard let outTimeMicroseconds = Double(value) else { continue }
                    let outTimeSeconds = outTimeMicroseconds / 1_000_000
                    let rawProgress = outTimeSeconds / estimatedDurationSeconds
                    let clamped = min(max(rawProgress, 0), 0.999)
                    onProgress(clamped)
                }
            } catch {
                // If we cannot read progress, export can still complete successfully.
            }
        }

        try process.run()
        process.waitUntilExit()
        progressPipe.fileHandleForReading.closeFile()
        _ = await progressReaderTask.result
        
        guard process.terminationStatus == 0 else {
            let data = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let err = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw MuxError.remuxFailed(exitCode: Int(process.terminationStatus), message: err)
        }
    }

    private func streamTypeRank(_ type: StreamType) -> Int {
        switch type {
        case .video: return 0
        case .audio: return 1
        case .subtitle: return 2
        case .other: return 3
        }
    }
}

enum MuxError: LocalizedError {
    case ffmpegNotFound
    case noStreamsSelected
    case remuxFailed(exitCode: Int, message: String)
    
    var errorDescription: String? {
        switch self {
        case .ffmpegNotFound:
            return "ffmpeg not found. Add ffmpeg to the app bundle (Resources/bin) or install via Homebrew."
        case .noStreamsSelected:
            return "No streams selected for export."
        case .remuxFailed(let code, let msg):
            return "Remux failed (exit \(code)): \(msg)"
        }
    }
}
