import Foundation

enum StreamDisposition: String, CaseIterable, Identifiable, Hashable {
    case copy
    case transcode
    case discard

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .copy: return "Copy"
        case .transcode: return "Transcode"
        case .discard: return "Discard"
        }
    }
}

enum QualityLevel: String, CaseIterable, Identifiable, Hashable {
    case higherQuality
    case balanced
    case smallerFile

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .higherQuality: return "Higher quality"
        case .balanced: return "Balanced"
        case .smallerFile: return "Smaller file"
        }
    }
}

enum SpeedPreset: String, CaseIterable, Identifiable, Hashable {
    case faster
    case balanced
    case slower

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .faster: return "Faster"
        case .balanced: return "Balanced"
        case .slower: return "Slower"
        }
    }
}

struct VideoTranscodeOptions: Hashable {
    var encoderId: String
    var quality: QualityLevel = .balanced
    var preset: SpeedPreset = .balanced
}

struct AudioTranscodeOptions: Hashable {
    var encoderId: String
    var bitrateKbps: Int?
}

/// Per-stream export decision. Defaults to lossless stream copy so no stream
/// is modified unless the user explicitly opts in.
struct StreamSettings: Hashable {
    var disposition: StreamDisposition = .copy
    var video: VideoTranscodeOptions?
    var audio: AudioTranscodeOptions?
}
