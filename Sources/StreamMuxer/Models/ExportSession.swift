import Foundation

enum OutputFormat: String, CaseIterable {
    case mkv = "MKV"
    case mp4 = "MP4"
    case mov = "MOV"

    var fileExtension: String {
        rawValue.lowercased()
    }

    /// FFmpeg muxer name, passed as `-f` so the container always matches the
    /// selection even if the output path has a different extension.
    var muxerName: String {
        switch self {
        case .mkv: return "matroska"
        case .mp4: return "mp4"
        case .mov: return "mov"
        }
    }
}

/// Structured description of an export job: which files, what to do with
/// each stream, and where the result goes. `FFmpegCommandBuilder` turns
/// this into concrete ffmpeg arguments.
struct ExportSession {
    let sourceFiles: [MediaFile]
    let streamSettings: [String: StreamSettings]
    let outputFormat: OutputFormat
    let outputURL: URL

    func settings(for stream: MediaStream) -> StreamSettings {
        streamSettings[stream.id] ?? StreamSettings()
    }
}
