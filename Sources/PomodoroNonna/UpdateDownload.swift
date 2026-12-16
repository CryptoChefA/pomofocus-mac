import CryptoKit
import Foundation

/// Bytes received so far, and how many there are in all (0 while that isn't known).
struct DownloadAmount: Equatable, Sendable {
    var received: Int64
    var total: Int64

    var fraction: Double { total > 0 ? min(1, Double(received) / Double(total)) : 0 }

    /// "8 of 27 MB", or "2.4 of 6.1 MB" for a small one.
    var label: String {
        guard total > 0 else { return Self.megabytes(received, decimals: 1) + " MB" }
        let decimals = total < 10_000_000 ? 1 : 0
        return "\(Self.megabytes(min(received, total), decimals: decimals)) of \(Self.megabytes(total, decimals: decimals)) MB"
    }

    private static func megabytes(_ bytes: Int64, decimals: Int) -> String {
        String(format: "%.\(decimals)f", Double(bytes) / 1_000_000)
    }
}

/// Downloads a file, reports how far it has got, and picks up where it left off when the
/// connection drops. Cancelling the surrounding task stops it.
enum UpdateDownload {
    struct BadStatus: Error { let code: Int }

    /// Moves the finished file to `destination`.
    @MainActor
    static func fetch(_ url: URL, size: Int64, to destination: URL, idleTimeout: TimeInterval = 30, attempts: Int = 4,
                      progress: @escaping @MainActor (DownloadAmount) -> Void) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        // Seconds without any data before a try counts as dropped.
        configuration.timeoutIntervalForRequest = idleTimeout
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        var resume: Data?
        var attempt = 1
        progress(DownloadAmount(received: 0, total: size))
        while true {
            let watcher = Watcher()
            let ticker = Task { @MainActor in
                while !Task.isCancelled {
                    if let amount = watcher.amount(size: size) { progress(amount) }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
            defer { ticker.cancel() }
            do {
                let (file, response) = if let resume {
                    try await session.download(resumeFrom: resume, delegate: watcher)
                } else {
                    try await session.download(from: url, delegate: watcher)
                }
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(code) else {
                    try? FileManager.default.removeItem(at: file)
                    throw BadStatus(code: code)
                }
                try FileManager.default.moveItem(at: file, to: destination)
                try Task.checkCancellation()
                return
            } catch let error as URLError where error.code != .cancelled && attempt < attempts {
                try Task.checkCancellation()
                resume = error.downloadTaskResumeData
                attempt += 1
                try await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Holds on to the download so its byte count can be read while it runs.
    private final class Watcher: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var task: URLSessionTask?

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            lock.withLock { self.task = task }
        }

        func amount(size: Int64) -> DownloadAmount? {
            guard let task = lock.withLock({ task }), task.countOfBytesReceived > 0 else { return nil }
            return DownloadAmount(received: task.countOfBytesReceived, total: size > 0 ? size : max(0, task.countOfBytesExpectedToReceive))
        }
    }
}

/// A small update is the whole app without the sounds that haven't changed. They're copied
/// in from the app that's already installed, so the result is the same as the full download.
enum SmallUpdate {
    /// Fills in the sounds `newApp` was sent without. The new app's own signature lists every
    /// file with its SHA-256, so only an identical copy is used. False when one is missing or
    /// different; the full download is needed then.
    static func restoreSounds(in newApp: URL, from installed: URL) -> Bool {
        let list = newApp.appendingPathComponent("Contents/_CodeSignature/CodeResources")
        guard let data = try? Data(contentsOf: list),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let files = plist["files2"] as? [String: Any] else { return false }
        for (path, entry) in files {
            let parts = path.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, parts[0] == "Resources", path.hasSuffix(".m4a") else { continue }
            let target = newApp.appendingPathComponent("Contents/\(path)")
            if FileManager.default.fileExists(atPath: target.path) { continue }
            guard let expected = (entry as? [String: Any])?["hash2"] as? Data,
                  let sound = try? Data(contentsOf: installed.appendingPathComponent("Contents/\(path)")),
                  Data(SHA256.hash(data: sound)) == expected,
                  (try? sound.write(to: target)) != nil else { return false }
        }
        return true
    }
}

/// When an update may install itself. Pure, so Tests/UpdateCheck can check it.
struct QuietUpdate {
    /// "Install updates automatically" in Settings.
    var isOn: Bool
    /// A block, a pause, the opening breaths, a break, or a finished block still waiting on you.
    var timing: Bool
    var inGroup: Bool
    /// A sheet is open or a timelapse is recording.
    var inUse: Bool
    /// Pomofocus is the app in front, so someone may be reading it.
    var inFront: Bool
    /// Seconds since anyone touched the Mac.
    var untouched: TimeInterval
    /// When this same version last failed to install itself.
    var lastFailure: Date?

    static let untouchedNeeded: TimeInterval = 120
    static let untouchedNeededInFront: TimeInterval = 600

    func mayInstall(now: Date) -> Bool {
        guard isOn, !timing, !inGroup, !inUse,
              untouched >= (inFront ? Self.untouchedNeededInFront : Self.untouchedNeeded) else { return false }
        if let lastFailure, now.timeIntervalSince(lastFailure) < 86_400 { return false }
        return true
    }

    /// How long until the next look: now and then, or every few minutes while one is waiting.
    static func nextLook(waiting: Bool) -> TimeInterval { waiting ? 180 : 1800 }
}
