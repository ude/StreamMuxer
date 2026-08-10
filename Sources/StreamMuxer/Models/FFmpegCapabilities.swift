import Foundation

enum VideoCodecFamily: String, CaseIterable, Identifiable, Hashable {
    case h264
    case hevc
    case av1

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .h264: return "H.264"
        case .hevc: return "HEVC"
        case .av1: return "AV1"
        }
    }
}

/// A concrete FFmpeg video encoder the app knows how to configure.
/// Separates the conceptual codec (family) from the encoder implementation,
/// and owns the mapping from the abstract quality level to encoder-specific flags.
struct VideoEncoderInfo: Identifiable, Hashable {
    let id: String
    let family: VideoCodecFamily
    let displayName: String
    let isHardware: Bool
    let supportsSpeedPreset: Bool

    static let knownEncoders: [VideoEncoderInfo] = [
        VideoEncoderInfo(id: "libx264", family: .h264, displayName: "libx264 (software)", isHardware: false, supportsSpeedPreset: true),
        VideoEncoderInfo(id: "h264_videotoolbox", family: .h264, displayName: "VideoToolbox (hardware)", isHardware: true, supportsSpeedPreset: false),
        VideoEncoderInfo(id: "libx265", family: .hevc, displayName: "libx265 (software)", isHardware: false, supportsSpeedPreset: true),
        VideoEncoderInfo(id: "hevc_videotoolbox", family: .hevc, displayName: "VideoToolbox (hardware)", isHardware: true, supportsSpeedPreset: false),
        VideoEncoderInfo(id: "libsvtav1", family: .av1, displayName: "SVT-AV1 (software)", isHardware: false, supportsSpeedPreset: true),
        VideoEncoderInfo(id: "libaom-av1", family: .av1, displayName: "libaom (software)", isHardware: false, supportsSpeedPreset: true)
    ]

    static func known(id: String) -> VideoEncoderInfo? {
        knownEncoders.first { $0.id == id }
    }

    /// Encoder-specific arguments for the abstract quality/speed choice.
    /// `streamSpecifier` is the output stream specifier, e.g. "v:0".
    func qualityArguments(quality: QualityLevel, preset: SpeedPreset, streamSpecifier spec: String) -> [String] {
        switch id {
        case "libx264":
            let crf: String
            switch quality {
            case .higherQuality: crf = "18"
            case .balanced: crf = "22"
            case .smallerFile: crf = "27"
            }
            return ["-crf:\(spec)", crf, "-preset:\(spec)", x26xPreset(preset)]
        case "libx265":
            let crf: String
            switch quality {
            case .higherQuality: crf = "20"
            case .balanced: crf = "24"
            case .smallerFile: crf = "28"
            }
            return ["-crf:\(spec)", crf, "-preset:\(spec)", x26xPreset(preset)]
        case "libsvtav1":
            let crf: String
            switch quality {
            case .higherQuality: crf = "26"
            case .balanced: crf = "32"
            case .smallerFile: crf = "40"
            }
            let svtPreset: String
            switch preset {
            case .faster: svtPreset = "8"
            case .balanced: svtPreset = "6"
            case .slower: svtPreset = "4"
            }
            return ["-crf:\(spec)", crf, "-preset:\(spec)", svtPreset]
        case "libaom-av1":
            let crf: String
            switch quality {
            case .higherQuality: crf = "26"
            case .balanced: crf = "32"
            case .smallerFile: crf = "40"
            }
            let cpuUsed: String
            switch preset {
            case .faster: cpuUsed = "6"
            case .balanced: cpuUsed = "4"
            case .slower: cpuUsed = "2"
            }
            // libaom requires -b 0 for constant-quality mode.
            return ["-crf:\(spec)", crf, "-b:\(spec)", "0", "-cpu-used:\(spec)", cpuUsed]
        case "h264_videotoolbox", "hevc_videotoolbox":
            // VideoToolbox quality scale is 1-100.
            let q: String
            switch quality {
            case .higherQuality: q = "70"
            case .balanced: q = "58"
            case .smallerFile: q = "45"
            }
            return ["-q:\(spec)", q]
        default:
            return []
        }
    }

    private func x26xPreset(_ preset: SpeedPreset) -> String {
        switch preset {
        case .faster: return "fast"
        case .balanced: return "medium"
        case .slower: return "slow"
        }
    }
}

struct AudioEncoderInfo: Identifiable, Hashable {
    let id: String
    let displayName: String
    let supportsBitrate: Bool
    let defaultBitrateKbps: Int?
    let bitrateOptionsKbps: [Int]

    static let knownEncoders: [AudioEncoderInfo] = [
        AudioEncoderInfo(id: "aac", displayName: "AAC", supportsBitrate: true, defaultBitrateKbps: 192, bitrateOptionsKbps: [96, 128, 160, 192, 256, 320]),
        AudioEncoderInfo(id: "libfdk_aac", displayName: "AAC (libfdk)", supportsBitrate: true, defaultBitrateKbps: 192, bitrateOptionsKbps: [96, 128, 160, 192, 256, 320]),
        AudioEncoderInfo(id: "libopus", displayName: "Opus", supportsBitrate: true, defaultBitrateKbps: 128, bitrateOptionsKbps: [64, 96, 128, 160, 192, 256]),
        AudioEncoderInfo(id: "ac3", displayName: "AC-3", supportsBitrate: true, defaultBitrateKbps: 384, bitrateOptionsKbps: [192, 256, 384, 448, 640]),
        AudioEncoderInfo(id: "eac3", displayName: "E-AC-3", supportsBitrate: true, defaultBitrateKbps: 384, bitrateOptionsKbps: [192, 256, 384, 448, 640, 768]),
        AudioEncoderInfo(id: "flac", displayName: "FLAC (lossless)", supportsBitrate: false, defaultBitrateKbps: nil, bitrateOptionsKbps: []),
        AudioEncoderInfo(id: "alac", displayName: "ALAC (lossless)", supportsBitrate: false, defaultBitrateKbps: nil, bitrateOptionsKbps: [])
    ]

    static func known(id: String) -> AudioEncoderInfo? {
        knownEncoders.first { $0.id == id }
    }
}

/// What the local FFmpeg installation can actually do.
/// Built once at startup by `FFmpegCapabilityScanner`; the UI only offers
/// encoders present here.
struct FFmpegCapabilities {
    let ffmpegPath: String
    let ffprobePath: String
    let ffmpegVersionLine: String
    let ffprobeVersionLine: String
    let encoderNames: Set<String>

    func hasEncoder(_ name: String) -> Bool {
        encoderNames.contains(name)
    }

    var availableVideoEncoders: [VideoEncoderInfo] {
        VideoEncoderInfo.knownEncoders.filter { encoderNames.contains($0.id) }
    }

    var availableAudioEncoders: [AudioEncoderInfo] {
        AudioEncoderInfo.knownEncoders.filter { encoderNames.contains($0.id) }
    }

    var availableVideoFamilies: [VideoCodecFamily] {
        VideoCodecFamily.allCases.filter { family in
            availableVideoEncoders.contains { $0.family == family }
        }
    }

    func videoEncoders(for family: VideoCodecFamily) -> [VideoEncoderInfo] {
        availableVideoEncoders.filter { $0.family == family }
    }

    var hasVideoToolbox: Bool {
        availableVideoEncoders.contains { $0.isHardware }
    }

    /// e.g. "7.1" from "ffmpeg version 7.1 Copyright ..."
    var shortVersion: String {
        let parts = ffmpegVersionLine.split(separator: " ")
        if parts.count >= 3, parts[1] == "version" {
            return String(parts[2])
        }
        return ffmpegVersionLine
    }
}
