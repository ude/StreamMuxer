import Foundation

struct ProcessOutput {
    let stdout: String
    let stderr: String
    let status: Int32
}

/// Small async wrapper around `Process` for short-lived commands
/// (version checks, capability queries). Never blocks the main thread.
enum ProcessRunner {
    static func run(_ executablePath: String, arguments: [String]) async throws -> ProcessOutput {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        let outTask = Task { await readAll(outPipe) }
        let errTask = Task { await readAll(errPipe) }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { _ in continuation.resume() }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }

        let stdout = await outTask.value
        let stderr = await errTask.value
        return ProcessOutput(stdout: stdout, stderr: stderr, status: process.terminationStatus)
    }

    private static func readAll(_ pipe: Pipe) async -> String {
        var text = ""
        do {
            for try await line in pipe.fileHandleForReading.bytes.lines {
                text += line
                text += "\n"
            }
        } catch {
            // Partial output is acceptable for capability probing.
        }
        return text
    }
}
