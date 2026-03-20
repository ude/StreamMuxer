import Foundation

struct MediaFile: Identifiable {
    let id: String
    let url: URL
    let fileName: String
    var streams: [MediaStream]
    var durationSeconds: Double?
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
}
