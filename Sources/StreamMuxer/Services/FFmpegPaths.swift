import Foundation

enum FFmpegPaths {
    private static let bundle = Bundle.main
    private static let commonBinDirectories: [String] = [
        "/opt/homebrew/bin",   // Apple Silicon Homebrew default
        "/usr/local/bin",      // Intel Homebrew default
        "/opt/homebrew/opt/ffmpeg/bin",
        "/usr/local/opt/ffmpeg/bin"
    ]
    
    private static func findInBundle(name: String) -> String? {
        if let url = bundle.url(forResource: name, withExtension: nil, subdirectory: "Resources/bin")
            ?? bundle.url(forResource: name, withExtension: nil, subdirectory: "MacOS")
            ?? bundle.url(forResource: name, withExtension: nil) {
            return url.path
        }
        let execDir = bundle.bundlePath.hasSuffix(".app")
            ? bundle.bundleURL.appending(path: "Contents/MacOS").path
            : (bundle.executableURL?.deletingLastPathComponent().path ?? "")
        let nextToExec = execDir.isEmpty ? nil : URL(fileURLWithPath: execDir).appending(path: name).path
        if let p = nextToExec, FileManager.default.fileExists(atPath: p) {
            return p
        }
        return nil
    }
    
    static var ffprobePath: String? {
        findInBundle(name: "ffprobe")
            ?? findInCommonBinDirs(name: "ffprobe")
            ?? which("ffprobe")
    }
    
    static var ffmpegPath: String? {
        findInBundle(name: "ffmpeg")
            ?? findInCommonBinDirs(name: "ffmpeg")
            ?? which("ffmpeg")
    }

    private static func findInCommonBinDirs(name: String) -> String? {
        for dir in commonBinDirectories {
            let candidate = URL(fileURLWithPath: dir).appending(path: name).path
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }
    
    private static func which(_ name: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = [name]
        var env = ProcessInfo.processInfo.environment
        let existingPath = env["PATH"] ?? ""
        let brewPaths = commonBinDirectories.joined(separator: ":")
        env["PATH"] = existingPath.isEmpty ? brewPaths : "\(existingPath):\(brewPaths)"
        process.environment = env
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
