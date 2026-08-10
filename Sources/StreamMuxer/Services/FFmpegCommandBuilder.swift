import Foundation

struct BuiltCommand {
    let executablePath: String
    let arguments: [String]

    /// Multi-line shell-style preview for transparency/debugging.
    /// Execution always goes through `Process.arguments`, never a shell.
    var previewText: String {
        var lines: [String] = [(executablePath as NSString).lastPathComponent]
        var current: [String] = []
        func flush() {
            if !current.isEmpty {
                lines.append(current.joined(separator: " "))
                current = []
            }
        }
        for argument in arguments {
            if argument.hasPrefix("-"), !current.isEmpty {
                flush()
            }
            current.append(Self.shellQuoted(argument))
        }
        flush()
        return lines.joined(separator: " \\\n  ")
    }

    private static func shellQuoted(_ value: String) -> String {
        if value.range(of: "[^A-Za-z0-9_/.,:=+@%-]", options: .regularExpression) == nil {
            return value
        }
        return "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

/// Translates an `ExportSession` into ffmpeg arguments.
/// Output stream order is always video -> audio -> subtitle -> other.
struct FFmpegCommandBuilder {
    private static let textSubtitleCodecs: Set<String> = ["subrip", "srt", "ass", "ssa", "webvtt", "mov_text", "text"]

    func build(session: ExportSession) throws -> BuiltCommand {
        guard let ffmpegPath = FFmpegPaths.ffmpegPath else {
            throw CommandBuilderError.ffmpegNotFound
        }

        struct MappedStream {
            let inputIndex: Int
            let stream: MediaStream
            let settings: StreamSettings
            let order: Int
        }

        var inputURLs: [URL] = []
        var mapped: [MappedStream] = []
        for file in session.sourceFiles {
            let includedStreams = file.streams
                .filter { session.settings(for: $0).disposition != .discard }
                .sorted { $0.index < $1.index }
            guard !includedStreams.isEmpty else { continue }
            let inputIndex = inputURLs.count
            inputURLs.append(file.url)
            for stream in includedStreams {
                mapped.append(MappedStream(
                    inputIndex: inputIndex,
                    stream: stream,
                    settings: session.settings(for: stream),
                    order: mapped.count
                ))
            }
        }
        guard !mapped.isEmpty else {
            throw CommandBuilderError.noStreamsSelected
        }

        // ffmpeg -y truncates the output on start: writing onto an input
        // file would destroy it mid-read. Refuse outright.
        let outputPath = session.outputURL.standardizedFileURL.path
        if inputURLs.contains(where: { $0.standardizedFileURL.path == outputPath }) {
            throw CommandBuilderError.outputOverwritesInput(fileName: session.outputURL.lastPathComponent)
        }

        let ordered = mapped.sorted { lhs, rhs in
            let lhsRank = Self.streamTypeRank(lhs.stream.type)
            let rhsRank = Self.streamTypeRank(rhs.stream.type)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            if lhs.stream.index != rhs.stream.index { return lhs.stream.index < rhs.stream.index }
            return lhs.order < rhs.order
        }

        // -nostdin: never wait for keyboard input (belt and braces on top of
        // the null stdin the runner sets).
        var args: [String] = ["-hide_banner", "-nostdin", "-v", "warning"]
        for url in inputURLs {
            args.append(contentsOf: ["-i", url.path])
        }
        for item in ordered {
            args.append(contentsOf: ["-map", "\(item.inputIndex):\(item.stream.index)"])
        }

        var videoIndex = 0
        var audioIndex = 0
        var subtitleIndex = 0
        for item in ordered {
            switch item.stream.type {
            case .video:
                let spec = "v:\(videoIndex)"
                videoIndex += 1
                if item.settings.disposition == .transcode,
                   let options = item.settings.video,
                   let encoder = VideoEncoderInfo.known(id: options.encoderId) {
                    args.append(contentsOf: ["-c:\(spec)", encoder.id])
                    args.append(contentsOf: encoder.qualityArguments(
                        quality: options.quality,
                        preset: options.preset,
                        streamSpecifier: spec
                    ))
                    // hvc1 tag keeps HEVC playable in QuickTime/Apple players.
                    if encoder.family == .hevc, session.outputFormat != .mkv {
                        args.append(contentsOf: ["-tag:\(spec)", "hvc1"])
                    }
                } else {
                    args.append(contentsOf: ["-c:\(spec)", "copy"])
                }
            case .audio:
                let spec = "a:\(audioIndex)"
                audioIndex += 1
                if item.settings.disposition == .transcode,
                   let options = item.settings.audio,
                   let encoder = AudioEncoderInfo.known(id: options.encoderId) {
                    args.append(contentsOf: ["-c:\(spec)", encoder.id])
                    if encoder.supportsBitrate, let kbps = options.bitrateKbps {
                        args.append(contentsOf: ["-b:\(spec)", "\(kbps)k"])
                    }
                } else {
                    args.append(contentsOf: ["-c:\(spec)", "copy"])
                }
            case .subtitle:
                let spec = "s:\(subtitleIndex)"
                subtitleIndex += 1
                args.append(contentsOf: try Self.subtitleCodecArguments(
                    codec: item.stream.codec,
                    format: session.outputFormat,
                    streamSpecifier: spec,
                    streamLabel: item.stream.displayLabel
                ))
            case .other:
                if session.outputFormat != .mkv {
                    throw CommandBuilderError.incompatibleStream(
                        label: item.stream.displayLabel,
                        reason: "Attachment/data streams are not supported in \(session.outputFormat.rawValue). Discard them or choose MKV."
                    )
                }
                // MKV: attachments and data streams are copied via the -map alone.
            }
        }

        args.append(contentsOf: ["-progress", "pipe:1", "-nostats", "-f", session.outputFormat.muxerName, "-y", session.outputURL.path])
        return BuiltCommand(executablePath: ffmpegPath, arguments: args)
    }

    /// Container-aware subtitle handling: copy when compatible, convert text
    /// subtitles when the target container requires a different codec, and
    /// refuse clearly invalid combinations (e.g. PGS into MP4).
    static func subtitleCodecArguments(
        codec: String,
        format: OutputFormat,
        streamSpecifier spec: String,
        streamLabel: String
    ) throws -> [String] {
        switch format {
        case .mp4, .mov:
            if codec == "mov_text" {
                return ["-c:\(spec)", "copy"]
            }
            if textSubtitleCodecs.contains(codec) {
                return ["-c:\(spec)", "mov_text"]
            }
            throw CommandBuilderError.incompatibleStream(
                label: streamLabel,
                reason: "Subtitle codec \"\(codec)\" cannot be stored in \(format.rawValue). Discard it or choose MKV."
            )
        case .mkv:
            if codec == "mov_text" {
                return ["-c:\(spec)", "srt"]
            }
            return ["-c:\(spec)", "copy"]
        }
    }

    /// UI hint for a subtitle/other stream given the selected container.
    /// Returns nil when a plain copy works.
    static func compatibilityNote(for stream: MediaStream, format: OutputFormat) -> String? {
        switch stream.type {
        case .subtitle:
            switch format {
            case .mp4, .mov:
                if stream.codec == "mov_text" { return nil }
                if textSubtitleCodecs.contains(stream.codec) {
                    return "Will be converted to mov_text for \(format.rawValue)."
                }
                return "Not supported in \(format.rawValue) — discard it or choose MKV."
            case .mkv:
                if stream.codec == "mov_text" { return "Will be converted to SRT for MKV." }
                return nil
            }
        case .other:
            if format != .mkv {
                return "Not supported in \(format.rawValue) — discard it or choose MKV."
            }
            return nil
        default:
            return nil
        }
    }

    static func streamTypeRank(_ type: StreamType) -> Int {
        switch type {
        case .video: return 0
        case .audio: return 1
        case .subtitle: return 2
        case .other: return 3
        }
    }
}

enum CommandBuilderError: LocalizedError {
    case ffmpegNotFound
    case noStreamsSelected
    case incompatibleStream(label: String, reason: String)
    case outputOverwritesInput(fileName: String)

    var errorDescription: String? {
        switch self {
        case .ffmpegNotFound:
            return "ffmpeg not found. Install it (e.g. `brew install ffmpeg`) or bundle it with the app."
        case .noStreamsSelected:
            return "No streams selected for export."
        case .incompatibleStream(let label, let reason):
            return "\(label): \(reason)"
        case .outputOverwritesInput(let fileName):
            return "Output would overwrite the input file \"\(fileName)\". Choose a different output name."
        }
    }
}
