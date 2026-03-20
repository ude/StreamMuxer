import Foundation

enum OutputFormat: String, CaseIterable {
    case mkv = "MKV"
    case mp4 = "MP4"
    
    var fileExtension: String {
        rawValue.lowercased()
    }
}

struct ExportSession {
    let selectedStreams: [MediaStream]
    let sourceFiles: [MediaFile]  // to resolve file URLs for ffmpeg
    let outputFormat: OutputFormat
    let outputURL: URL
    
    func fileURL(for stream: MediaStream) -> URL? {
        sourceFiles.first { $0.id == stream.fileId }?.url
    }
}
