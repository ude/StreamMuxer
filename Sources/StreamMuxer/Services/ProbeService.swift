import Foundation

struct ProbeResult {
    let streams: [MediaStream]
    let durationSeconds: Double?
    let formatName: String?
    let sizeBytes: Int64?
    let bitRate: Int?
    let chapterCount: Int
}

struct ProbeService {
    private let fileManager = FileManager.default
    
    func probe(url: URL) async throws -> ProbeResult {
        guard let ffprobe = FFmpegPaths.ffprobePath else {
            throw ProbeError.ffprobeNotFound
        }
        guard fileManager.fileExists(atPath: url.path) else {
            throw ProbeError.fileNotFound(url.path)
        }
        let didStartAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffprobe)
        process.arguments = [
            "-v", "error",
            "-show_format",
            "-show_streams",
            "-show_chapters",
            "-print_format", "json",
            url.path
        ]
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        
        guard process.terminationStatus == 0 else {
            let err = String(data: errData, encoding: .utf8) ?? String(data: outData, encoding: .utf8) ?? "Unknown error"
            throw ProbeError.probeFailed(exitCode: Int(process.terminationStatus), message: err)
        }
        
        guard let json = try? JSONSerialization.jsonObject(with: outData) as? [String: Any],
              let streamsJson = json["streams"] as? [[String: Any]] else {
            throw ProbeError.invalidOutput
        }
        
        let fileId = MediaFile.fileId(for: url)
        var result: [MediaStream] = []
        for (idx, streamDict) in streamsJson.enumerated() {
            guard let mediaStream = parseStream(streamDict, fileId: fileId, index: idx) else { continue }
            result.append(mediaStream)
        }
        let formatJson = json["format"] as? [String: Any]
        let durationSeconds = parseDurationSeconds(from: formatJson)
        let formatName = formatJson?["format_name"] as? String
        let sizeBytes = parseInt(formatJson?["size"]).map(Int64.init)
        let bitRate = parseInt(formatJson?["bit_rate"])
        let chapterCount = (json["chapters"] as? [[String: Any]])?.count ?? 0
        return ProbeResult(
            streams: result,
            durationSeconds: durationSeconds,
            formatName: formatName,
            sizeBytes: sizeBytes,
            bitRate: bitRate,
            chapterCount: chapterCount
        )
    }
    
    private func parseStream(_ dict: [String: Any], fileId: String, index: Int) -> MediaStream? {
        guard let codecType = dict["codec_type"] as? String else { return nil }
        let type: StreamType
        switch codecType {
        case "video": type = .video
        case "audio": type = .audio
        case "subtitle": type = .subtitle
        default: type = .other
        }
        let codec = dict["codec_name"] as? String ?? "unknown"
        let codecLong = dict["codec_long_name"] as? String
        let tags = dict["tags"] as? [String: Any]
        let language = tags?["language"] as? String
        let title = tags?["title"] as? String
        let bitRate = parseBitRate(primary: dict["bit_rate"], tags: tags)
        let maxBitRate = parseBitRate(primary: dict["max_bit_rate"], tags: tags, additionalKeys: ["BPS-max", "BPS-max-eng"])
        let width = dict["width"] as? Int
        let height = dict["height"] as? Int
        let resolution: String? = (width != nil && height != nil) ? "\(width!)x\(height!)" : nil
        let frameRate: String? = (dict["avg_frame_rate"] as? String) ?? (dict["r_frame_rate"] as? String)
        let channels = dict["channels"] as? Int
        let channelLayout = dict["channel_layout"] as? String
        let sampleRateHz = parseInt(dict["sample_rate"])
        let bitDepth = (dict["bits_per_raw_sample"] as? Int) ?? (dict["bits_per_sample"] as? Int)
        let pixelFormat = dict["pix_fmt"] as? String
        let profile = dict["profile"] as? String
        let level = dict["level"] as? Int
        let colorSpace = dict["color_space"] as? String
        let colorTransfer = dict["color_transfer"] as? String
        let colorPrimaries = dict["color_primaries"] as? String
        let colorRange = dict["color_range"] as? String
        let chromaLocation = dict["chroma_location"] as? String
        let sampleAspectRatio = dict["sample_aspect_ratio"] as? String
        let displayAspectRatio = dict["display_aspect_ratio"] as? String
        let fieldOrder = dict["field_order"] as? String
        let codedWidth = dict["coded_width"] as? Int
        let codedHeight = dict["coded_height"] as? Int
        let hasBFrames = dict["has_b_frames"] as? Int
        let refs = dict["refs"] as? Int
        let codecTagString = dict["codec_tag_string"] as? String
        let disposition = dict["disposition"] as? [String: Any]
        let isDefault = (disposition?["default"] as? Int) == 1
        let isForced = (disposition?["forced"] as? Int) == 1
        let streamIndex = dict["index"] as? Int ?? index
        let id = "\(fileId)-\(streamIndex)"
        return MediaStream(
            id: id,
            fileId: fileId,
            index: streamIndex,
            type: type,
            codec: codec,
            codecLong: codecLong,
            language: language,
            title: title,
            bitRate: bitRate,
            maxBitRate: maxBitRate,
            resolution: resolution,
            frameRate: frameRate,
            channels: channels,
            channelLayout: channelLayout,
            sampleRateHz: sampleRateHz,
            bitDepth: bitDepth,
            pixelFormat: pixelFormat,
            profile: profile,
            level: level,
            colorSpace: colorSpace,
            colorTransfer: colorTransfer,
            colorPrimaries: colorPrimaries,
            colorRange: colorRange,
            chromaLocation: chromaLocation,
            sampleAspectRatio: sampleAspectRatio,
            displayAspectRatio: displayAspectRatio,
            fieldOrder: fieldOrder,
            codedWidth: codedWidth,
            codedHeight: codedHeight,
            hasBFrames: hasBFrames,
            refs: refs,
            codecTagString: codecTagString,
            isDefault: isDefault,
            isForced: isForced
        )
    }

    private func parseDurationSeconds(from formatJson: [String: Any]?) -> Double? {
        guard let value = formatJson?["duration"] else { return nil }
        if let number = value as? NSNumber {
            return number.doubleValue
        }
        if let text = value as? String {
            return Double(text)
        }
        return nil
    }

    private func parseInt(_ value: Any?) -> Int? {
        if let intValue = value as? Int { return intValue }
        if let stringValue = value as? String { return Int(stringValue) }
        if let numberValue = value as? NSNumber { return numberValue.intValue }
        return nil
    }

    private func parseBitRate(primary: Any?, tags: [String: Any]?, additionalKeys: [String] = []) -> String? {
        if let value = parseNumericString(primary) {
            return value
        }
        let tagKeys = ["BPS", "BPS-eng"] + additionalKeys
        for key in tagKeys {
            if let value = parseNumericString(tags?[key]) {
                return value
            }
        }
        return nil
    }

    private func parseNumericString(_ value: Any?) -> String? {
        if let numberValue = value as? NSNumber {
            return "\(numberValue)"
        }
        if let stringValue = value as? String, !stringValue.isEmpty {
            if let doubleValue = Double(stringValue), doubleValue > 0 {
                return String(Int(doubleValue))
            }
            return stringValue
        }
        return nil
    }
}

enum ProbeError: LocalizedError {
    case ffprobeNotFound
    case fileNotFound(String)
    case probeFailed(exitCode: Int, message: String)
    case invalidOutput
    
    var errorDescription: String? {
        switch self {
        case .ffprobeNotFound:
            return "ffprobe not found. Add ffprobe to the app bundle (Resources/bin) or install via Homebrew."
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .probeFailed(let code, let msg):
            return "Probe failed (exit \(code)): \(msg)"
        case .invalidOutput:
            return "Invalid ffprobe output."
        }
    }
}
