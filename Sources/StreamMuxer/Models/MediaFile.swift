import Foundation

struct MediaFile: Identifiable {
    let id: String
    let url: URL
    let fileName: String
    var streams: [MediaStream]
    var durationSeconds: Double?
    var formatName: String?
    var sizeBytes: Int64?
    var bitRate: Int?
    var chapterCount: Int = 0
    var isProbing: Bool
    var probeError: String?

    static func fileId(for url: URL) -> String {
        url.lastPathComponent + "-" + url.path.hashValue.description
    }

    init(
        id: String? = nil,
        url: URL,
        streams: [MediaStream] = [],
        durationSeconds: Double? = nil,
        isProbing: Bool = false,
        probeError: String? = nil
    ) {
        self.id = id ?? Self.fileId(for: url)
        self.url = url
        self.fileName = url.lastPathComponent
        self.streams = streams
        self.durationSeconds = durationSeconds
        self.isProbing = isProbing
        self.probeError = probeError
    }

    /// One-line summary for the file header:
    /// "matroska · 1.2 GB · 01:08:02 · 6.1 Mbps · 5 streams · 3 chapters"
    var summaryLine: String {
        var parts: [String] = []
        if let formatName, !formatName.isEmpty {
            parts.append(formatName.split(separator: ",").first.map(String.init) ?? formatName)
        }
        if let sizeBytes {
            parts.append(ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file))
        }
        if let durationSeconds {
            parts.append(TimeFormat.hms(durationSeconds))
        }
        if let bitRate, bitRate > 0 {
            parts.append(String(format: "%.1f Mbps", Double(bitRate) / 1_000_000))
        }
        if !streams.isEmpty {
            parts.append("\(streams.count) stream\(streams.count == 1 ? "" : "s")")
        }
        if chapterCount > 0 {
            parts.append("\(chapterCount) chapter\(chapterCount == 1 ? "" : "s")")
        }
        return parts.joined(separator: " · ")
    }
}

enum TimeFormat {
    /// 4102.5 -> "01:08:22"
    static func hms(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    /// 646 -> "10m 46s", 45 -> "45s"
    static func brief(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        if total >= 3600 {
            return "\(total / 3600)h \((total % 3600) / 60)m"
        }
        if total >= 60 {
            return "\(total / 60)m \(total % 60)s"
        }
        return "\(total)s"
    }
}
