import Foundation

enum StreamType: String, Codable, CaseIterable {
    case video
    case audio
    case subtitle
    case other
    
    var displayName: String {
        switch self {
        case .video: return "Video"
        case .audio: return "Audio"
        case .subtitle: return "Subtitle"
        case .other: return "Other"
        }
    }
}

struct MediaStream: Identifiable, Hashable {
    let id: String
    let fileId: String
    let index: Int
    let type: StreamType
    let codec: String
    let codecLong: String?
    let language: String?
    let title: String?
    let bitRate: String?
    let maxBitRate: String?
    let resolution: String?  // e.g. "1920x1080"
    let frameRate: String?
    let channels: Int?
    let channelLayout: String?
    let sampleRateHz: Int?
    let bitDepth: Int?
    let pixelFormat: String?
    let profile: String?
    let level: Int?
    let colorSpace: String?
    let colorTransfer: String?
    let colorPrimaries: String?
    let colorRange: String?
    let chromaLocation: String?
    let sampleAspectRatio: String?
    let displayAspectRatio: String?
    let fieldOrder: String?
    let codedWidth: Int?
    let codedHeight: Int?
    let hasBFrames: Int?
    let refs: Int?
    let codecTagString: String?
    var isDefault: Bool = false
    var isForced: Bool = false

    var displayLabel: String {
        var parts: [String] = ["#\(index)", type.displayName, codec]
        if let lang = language, !lang.isEmpty, lang != "und" {
            parts.append("(\(lang))")
        }
        if let res = resolution {
            parts.append(res)
        }
        if let title = title, !title.isEmpty {
            parts.append("- \(title)")
        }
        return parts.joined(separator: " ")
    }

    var detailLine: String {
        switch type {
        case .video:
            var parts: [String] = []
            if let resolution { parts.append(resolution) }
            if let frameRateText = prettyFrameRate { parts.append("\(frameRateText) fps") }
            if let pixelFormat { parts.append(pixelFormat) }
            if let profile { parts.append(profile) }
            if let levelText = prettyLevel { parts.append("L\(levelText)") }
            if let bitrate = prettyBitRate { parts.append("BR \(bitrate)") }
            return parts.joined(separator: " · ")
        case .audio:
            var parts: [String] = []
            if let channels { parts.append("\(channels)ch") }
            if let channelLayout, !channelLayout.isEmpty { parts.append(channelLayout) }
            if let sampleRateHz { parts.append(prettySampleRate(sampleRateHz)) }
            if let bitDepth, bitDepth > 0 { parts.append("\(bitDepth)-bit") }
            if let bitrate = prettyBitRate { parts.append("BR \(bitrate)") }
            return parts.joined(separator: " · ")
        case .subtitle:
            return languageText
        case .other:
            return prettyBitRate ?? ""
        }
    }

    var qualityLine: String {
        guard type == .video else { return "" }
        var parts: [String] = []
        if let colorSpace { parts.append(colorSpace) }
        if let colorTransfer { parts.append(colorTransfer) }
        if let colorPrimaries { parts.append(colorPrimaries) }
        if let colorRange { parts.append(colorRange) }
        return parts.joined(separator: " · ")
    }

    var advancedVideoLine: String {
        guard type == .video else { return "" }
        var parts: [String] = []
        if let sampleAspectRatio, !sampleAspectRatio.isEmpty { parts.append("SAR \(sampleAspectRatio)") }
        if let displayAspectRatio, !displayAspectRatio.isEmpty { parts.append("DAR \(displayAspectRatio)") }
        if let codedWidth, let codedHeight { parts.append("coded \(codedWidth)x\(codedHeight)") }
        if let fieldOrder, !fieldOrder.isEmpty { parts.append(fieldOrder) }
        if let chromaLocation, !chromaLocation.isEmpty { parts.append(chromaLocation) }
        if let hasBFrames { parts.append("B-frames \(hasBFrames)") }
        if let refs { parts.append("refs \(refs)") }
        return parts.joined(separator: " · ")
    }

    var qualityEstimationLine: String {
        guard type == .video else { return "" }
        var parts: [String] = []
        if let bpppf = bitsPerPixelPerFrame {
            parts.append(String(format: "bpppf %.3f", bpppf))
        }
        if let codecTagString, !codecTagString.isEmpty {
            parts.append("tag \(codecTagString)")
        }
        if let maxBr = prettyMaxBitRate {
            parts.append("maxBR \(maxBr)")
        }
        return parts.joined(separator: " · ")
    }

    var expandedDetailRows: [String] {
        switch type {
        case .video:
            var rows: [String] = []
            if !qualityLine.isEmpty { rows.append(qualityLine) }
            if !advancedVideoLine.isEmpty { rows.append(advancedVideoLine) }
            if !qualityEstimationLine.isEmpty { rows.append(qualityEstimationLine) }
            if let long = codecLong, long != codec { rows.append(long) }
            return rows
        case .audio:
            var rows: [String] = []
            if let language, !language.isEmpty, language != "und" { rows.append("language \(language)") }
            if let long = codecLong, long != codec { rows.append(long) }
            return rows
        case .subtitle:
            var rows: [String] = []
            if !languageText.isEmpty { rows.append(languageText) }
            if let title, !title.isEmpty { rows.append(title) }
            if isDefault || isForced {
                var flags: [String] = []
                if isDefault { flags.append("default") }
                if isForced { flags.append("forced") }
                rows.append("disposition: \(flags.joined(separator: ", "))")
            }
            return rows
        case .other:
            var rows: [String] = []
            if let long = codecLong, long != codec { rows.append(long) }
            return rows
        }
    }

    private var languageText: String {
        if let language, !language.isEmpty, language != "und" {
            return "lang: \(language)"
        }
        return ""
    }

    private var prettyBitRate: String? {
        guard let bitRate, let bitsPerSecond = Double(bitRate), bitsPerSecond > 0 else { return nil }
        return formatBitRate(bitsPerSecond: bitsPerSecond)
    }

    private var prettyMaxBitRate: String? {
        guard let maxBitRate, let bitsPerSecond = Double(maxBitRate), bitsPerSecond > 0 else { return nil }
        return formatBitRate(bitsPerSecond: bitsPerSecond)
    }

    private var bitsPerPixelPerFrame: Double? {
        guard let bitrateRaw = bitRate ?? maxBitRate,
              let bitsPerSecond = Double(bitrateRaw), bitsPerSecond > 0,
              let resolution,
              let fpsText = prettyFrameRate,
              let fps = Double(fpsText), fps > 0 else { return nil }
        let comps = resolution.split(separator: "x")
        guard comps.count == 2,
              let width = Double(comps[0]),
              let height = Double(comps[1]),
              width > 0, height > 0 else { return nil }
        return bitsPerSecond / (fps * width * height)
    }

    private func formatBitRate(bitsPerSecond: Double) -> String {
        if bitsPerSecond >= 1_000_000 {
            return String(format: "%.2f Mbps", bitsPerSecond / 1_000_000)
        }
        if bitsPerSecond >= 1_000 {
            return String(format: "%.0f kbps", bitsPerSecond / 1_000)
        }
        return "\(Int(bitsPerSecond)) bps"
    }

    private var prettyFrameRate: String? {
        guard let frameRate, !frameRate.isEmpty else { return nil }
        if frameRate.contains("/") {
            let pieces = frameRate.split(separator: "/")
            if pieces.count == 2,
               let numerator = Double(pieces[0]),
               let denominator = Double(pieces[1]),
               denominator != 0 {
                return String(format: "%.3g", numerator / denominator)
            }
            return nil
        }
        if let plain = Double(frameRate), plain > 0 {
            return String(format: "%.3g", plain)
        }
        return nil
    }

    private var prettyLevel: String? {
        guard let level, level > 0 else { return nil }
        return String(format: "%.1f", Double(level) / 10.0)
    }

    private func prettySampleRate(_ hz: Int) -> String {
        if hz >= 1000 {
            return String(format: "%.1f kHz", Double(hz) / 1000.0)
        }
        return "\(hz) Hz"
    }
}
