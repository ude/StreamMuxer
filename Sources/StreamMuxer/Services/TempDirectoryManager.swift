import Foundation

struct TempDirectoryStatus {
    enum Source {
        case userChosen
        case environment
        case systemDefault
        case fallback

        var displayName: String {
            switch self {
            case .userChosen: return "chosen by you"
            case .environment: return "from TMPDIR"
            case .systemDefault: return "system default"
            case .fallback: return "fallback"
            }
        }
    }

    let path: String
    let source: Source
    /// Set when the preferred directory was unusable and a fallback applies.
    let warning: String?
}

/// Resolves and applies the temporary directory during the startup
/// environment check, before any tool is run. Foundation and the
/// ffmpeg/ffprobe child processes inherit TMPDIR, so a configured-but-deleted
/// directory (e.g. `TMPDIR=$HOME/.tmp`) would break exports.
///
/// Resolution order:
/// 1. Directory chosen by the user in the app (persisted).
/// 2. TMPDIR from the environment, if it exists.
/// 3. Current working directory as fallback.
enum TempDirectoryManager {
    private static let defaultsKey = "userTempDirectoryPath"

    static var userChosenPath: String? {
        UserDefaults.standard.string(forKey: defaultsKey)
    }

    @discardableResult
    static func setUserDirectory(_ url: URL) -> TempDirectoryStatus {
        UserDefaults.standard.set(url.path, forKey: defaultsKey)
        return resolveAndApply()
    }

    static func clearUserDirectory() -> TempDirectoryStatus {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
        return resolveAndApply()
    }

    /// Validates the preferred directory, applies the effective one via
    /// setenv so child processes inherit it, and reports what happened.
    static func resolveAndApply() -> TempDirectoryStatus {
        if let chosen = userChosenPath, !chosen.isEmpty {
            if isUsable(chosen) {
                apply(chosen)
                return TempDirectoryStatus(path: chosen, source: .userChosen, warning: nil)
            }
            let effective = resolveFromEnvironment(
                warningPrefix: "The temp directory you chose (\(chosen)) is missing or not writable"
            )
            return effective
        }
        return resolveFromEnvironment(warningPrefix: nil)
    }

    private static func resolveFromEnvironment(warningPrefix: String?) -> TempDirectoryStatus {
        let environmentTmp = ProcessInfo.processInfo.environment["TMPDIR"]
        if let environmentTmp, !environmentTmp.isEmpty, isUsable(environmentTmp) {
            let warning = warningPrefix.map { "\($0) — using \(environmentTmp) instead. Pick a new one." }
            return TempDirectoryStatus(path: environmentTmp, source: .environment, warning: warning)
        }

        if environmentTmp == nil || environmentTmp?.isEmpty == true {
            // No override at all: Foundation already uses the per-user system dir.
            let systemDefault = NSTemporaryDirectory()
            let warning = warningPrefix.map { "\($0) — using the system default instead. Pick a new one." }
            return TempDirectoryStatus(path: systemDefault, source: .systemDefault, warning: warning)
        }

        // TMPDIR is set but points to a missing/unusable directory.
        let fallback = FileManager.default.currentDirectoryPath
        apply(fallback)
        let base = warningPrefix ?? "TMPDIR points to \(environmentTmp ?? "?"), which does not exist"
        return TempDirectoryStatus(
            path: fallback,
            source: .fallback,
            warning: "\(base) — using the current directory (\(fallback)). Pick a temp directory."
        )
    }

    private static func apply(_ path: String) {
        setenv("TMPDIR", path, 1)
    }

    static func isUsable(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return false
        }
        return FileManager.default.isWritableFile(atPath: path)
    }
}
