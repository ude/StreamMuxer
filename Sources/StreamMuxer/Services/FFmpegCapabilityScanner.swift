import Foundation

/// Queries the local FFmpeg installation at startup: resolves binaries,
/// reads versions and builds the list of really available encoders.
struct FFmpegCapabilityScanner {
    func scan() async throws -> FFmpegCapabilities {
        guard let ffmpegPath = FFmpegPaths.ffmpegPath else {
            throw CapabilityError.ffmpegNotFound
        }
        guard let ffprobePath = FFmpegPaths.ffprobePath else {
            throw CapabilityError.ffprobeNotFound
        }

        let ffmpegVersion = try await ProcessRunner.run(ffmpegPath, arguments: ["-hide_banner", "-version"])
        guard ffmpegVersion.status == 0, let versionLine = firstLine(of: ffmpegVersion.stdout) else {
            throw CapabilityError.versionCheckFailed(binary: "ffmpeg")
        }
        let ffprobeVersion = try await ProcessRunner.run(ffprobePath, arguments: ["-hide_banner", "-version"])
        guard ffprobeVersion.status == 0, let probeVersionLine = firstLine(of: ffprobeVersion.stdout) else {
            throw CapabilityError.versionCheckFailed(binary: "ffprobe")
        }

        let encodersOutput = try await ProcessRunner.run(ffmpegPath, arguments: ["-hide_banner", "-encoders"])
        guard encodersOutput.status == 0 else {
            throw CapabilityError.encoderQueryFailed
        }
        let encoderNames = Self.parseEncoderNames(from: encodersOutput.stdout)

        return FFmpegCapabilities(
            ffmpegPath: ffmpegPath,
            ffprobePath: ffprobePath,
            ffmpegVersionLine: versionLine,
            ffprobeVersionLine: probeVersionLine,
            encoderNames: encoderNames
        )
    }

    /// Parses `ffmpeg -encoders` output. Encoder lines follow a "------" header:
    /// ` V....D libx264              libx264 H.264 / AVC ...`
    static func parseEncoderNames(from output: String) -> Set<String> {
        var names: Set<String> = []
        var inList = false
        for rawLine in output.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if !inList {
                if line.hasPrefix("------") {
                    inList = true
                }
                continue
            }
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.count >= 2 {
                names.insert(String(parts[1]))
            }
        }
        return names
    }

    private func firstLine(of text: String) -> String? {
        text.split(separator: "\n").first.map(String.init)
    }
}

enum CapabilityError: LocalizedError {
    case ffmpegNotFound
    case ffprobeNotFound
    case versionCheckFailed(binary: String)
    case encoderQueryFailed

    var errorDescription: String? {
        switch self {
        case .ffmpegNotFound:
            return "ffmpeg not found. Install it (e.g. `brew install ffmpeg`) or bundle it with the app."
        case .ffprobeNotFound:
            return "ffprobe not found. Install it (e.g. `brew install ffmpeg`) or bundle it with the app."
        case .versionCheckFailed(let binary):
            return "Could not read \(binary) version. The binary may be broken."
        case .encoderQueryFailed:
            return "Could not query available FFmpeg encoders."
        }
    }
}
