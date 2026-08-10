import Foundation

/// Live progress parsed from `ffmpeg -progress pipe:1`.
struct TranscodeProgress: Sendable {
    var fraction: Double?
    var outTimeSeconds: Double?
    var speed: Double?
    var fps: Double?
    var totalDurationSeconds: Double?

    var etaSeconds: Double? {
        guard let total = totalDurationSeconds,
              let out = outTimeSeconds,
              let speed, speed > 0 else { return nil }
        return max(total - out, 0) / speed
    }
}

/// Runs one ffmpeg export. Holds the underlying `Process` so the job can be
/// cancelled, streams structured progress from stdout, and captures the full
/// stderr log for the "Show FFmpeg Log" view.
final class FFmpegRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    var wasCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        cancelled = true
        process?.terminate()
    }

    /// Returns the full ffmpeg stderr log on success; throws `TranscodeError`
    /// (carrying the log) on failure or cancellation.
    @discardableResult
    func run(
        command: BuiltCommand,
        totalDurationSeconds: Double?,
        onProgress: @escaping @Sendable (TranscodeProgress) -> Void
    ) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: command.executablePath)
        process.arguments = command.arguments

        let progressPipe = Pipe()
        let logPipe = Pipe()
        process.standardOutput = progressPipe
        process.standardError = logPipe
        // ffmpeg reads stdin for interactive commands by default; from a GUI
        // app that gets the child SIGTTIN-suspended (state T, frozen at 0%).
        process.standardInput = FileHandle.nullDevice

        lock.lock()
        cancelled = false
        self.process = process
        lock.unlock()

        // NOTE: FileHandle.bytes.lines is NOT suitable here — it fills an
        // internal chunk buffer before yielding, so progress lines only
        // arrive in bulk at EOF. lineStream() delivers lines as ffmpeg
        // writes them.
        let progressTask = Task {
            var snapshot = TranscodeProgress(totalDurationSeconds: totalDurationSeconds)
            for await line in Self.lineStream(from: progressPipe.fileHandleForReading) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard let separator = trimmed.firstIndex(of: "=") else { continue }
                let key = String(trimmed[..<separator])
                let value = String(trimmed[trimmed.index(after: separator)...])
                switch key {
                case "out_time_ms", "out_time_us":
                    // Both keys carry microseconds.
                    if let microseconds = Double(value) {
                        snapshot.outTimeSeconds = microseconds / 1_000_000
                    }
                case "fps":
                    snapshot.fps = Double(value)
                case "speed":
                    let raw = value.hasSuffix("x") ? String(value.dropLast()) : value
                    snapshot.speed = Double(raw.trimmingCharacters(in: .whitespaces))
                case "progress":
                    if value == "end" {
                        snapshot.fraction = 1
                        snapshot.outTimeSeconds = totalDurationSeconds ?? snapshot.outTimeSeconds
                    } else if let total = totalDurationSeconds, total > 0,
                              let out = snapshot.outTimeSeconds {
                        snapshot.fraction = min(max(out / total, 0), 0.999)
                    }
                    onProgress(snapshot)
                default:
                    break
                }
            }
        }

        let logTask = Task { () -> String in
            var log = ""
            for await line in Self.lineStream(from: logPipe.fileHandleForReading) {
                log += line
                log += "\n"
            }
            return log
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }

        let log = await logTask.value
        await progressTask.value

        lock.lock()
        let didCancel = cancelled
        self.process = nil
        lock.unlock()

        if didCancel {
            throw TranscodeError.cancelled(log: log)
        }
        guard process.terminationStatus == 0 else {
            throw TranscodeError.failed(exitCode: process.terminationStatus, log: log)
        }
        return log
    }

    /// Live line stream over a pipe using readabilityHandler, which yields
    /// data as soon as it is written (unlike FileHandle.bytes).
    private static func lineStream(from handle: FileHandle) -> AsyncStream<String> {
        AsyncStream { continuation in
            var buffer = Data()
            handle.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    // EOF: flush any trailing partial line and finish.
                    if !buffer.isEmpty, let tail = String(data: buffer, encoding: .utf8) {
                        continuation.yield(tail)
                    }
                    handle.readabilityHandler = nil
                    continuation.finish()
                    return
                }
                buffer.append(data)
                while let newlineIndex = buffer.firstIndex(of: UInt8(ascii: "\n")) {
                    let lineData = buffer.subdata(in: buffer.startIndex..<newlineIndex)
                    buffer.removeSubrange(buffer.startIndex...newlineIndex)
                    if let line = String(data: lineData, encoding: .utf8) {
                        continuation.yield(line)
                    }
                }
            }
            continuation.onTermination = { _ in
                handle.readabilityHandler = nil
            }
        }
    }
}

enum TranscodeError: LocalizedError {
    case cancelled(log: String)
    case failed(exitCode: Int32, log: String)

    var log: String {
        switch self {
        case .cancelled(let log), .failed(_, let log):
            return log
        }
    }

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Export cancelled."
        case .failed(let exitCode, let log):
            let tail = log
                .split(separator: "\n")
                .suffix(4)
                .joined(separator: "\n")
            return tail.isEmpty
                ? "FFmpeg failed (exit \(exitCode))."
                : "FFmpeg failed (exit \(exitCode)):\n\(tail)"
        }
    }
}
