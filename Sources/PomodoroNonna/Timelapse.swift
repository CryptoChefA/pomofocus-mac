import AppKit
import AVFoundation
import CoreMediaIO
import CoreText
import Observation
import os
import UserNotifications

/// Study timelapse. While a focus block counts, the camera runs at a low frame rate and
/// size, and one frame every `secondsPerFrame` goes straight into a movie: no frames pile up
/// on disk. A long session is cut to 20 seconds when it ends. Pauses and breaks turn the camera off. Ending
/// the session closes the movie in a private folder in Application Support. Nothing
/// leaves the Mac.
private let timelapseLog = Logger(subsystem: "org.pomodorononna.app", category: "timelapse")

@MainActor
@Observable
final class Timelapse {
    static let shared = Timelapse()
    static let enabledKey = "timelapseEnabled"
    /// Set the first time it's turned on; from then sessions keep the details a video needs.
    static let everOnKey = "timelapseEverOn"
    /// List names on the corner readout and end card; off unless turned on.
    static let listNamesKey = "timelapseListNames"
    /// The time of day on videos; on unless turned off.
    nonisolated static let clockKey = "timelapseClock"
    nonisolated static var showsClock: Bool { UserDefaults.standard.object(forKey: clockKey) as? Bool ?? true }
    /// The small camera preview on the Focus screen; on unless turned off.
    nonisolated static let previewKey = "timelapsePreview"
    /// One kept frame per this many seconds of focus. A 25-minute block plays in 10 seconds;
    /// past 50 minutes, TimelapseShortener keeps it to 20.
    nonisolated static let secondsPerFrame: TimeInterval = 5
    nonisolated static let framesPerSecond = TimelapseShortener.framesPerSecond

    private(set) var enabled: Bool
    private(set) var everOn: Bool
    /// Turned off partway through a filmed session, so the camera button stays to turn it
    /// back on until the session ends.
    private(set) var offMidSession = false
    var showsButton: Bool { enabled || offMidSession }
    /// The camera is on for a focus block right now.
    private(set) var isRecording = false
    private(set) var problem: String?
    private(set) var lastMovie: URL?
    /// The running camera, for the preview on the Focus screen.
    private(set) var camera: CameraSession?
    /// Every saved movie, newest first, for the gallery, and the space they take.
    private(set) var movies: [TimelapseMovie] = []
    private(set) var storageBytes: Int64 = 0
    static let keepDaysKey = "timelapseKeepDays"
    /// Videos older than this many days move to the Trash; 0 keeps them all.
    var keepDays: Int = UserDefaults.standard.object(forKey: Timelapse.keepDaysKey) as? Int ?? 90 {
        didSet {
            UserDefaults.standard.set(keepDays, forKey: Self.keepDaysKey)
            cleanUp()
        }
    }
    /// The movie open in the player.
    var playing: TimelapseMovie?
    /// Somewhere the main window should go: the gallery, or the switch in Settings.
    var goTo: Destination?
    /// The movie of the session that just ended, and whether its screen is up.
    private(set) var sessionMovie: SessionMovie = .none
    var revealing = false
    @ObservationIgnored private var revealPending = false
    /// The session that just ended is about to be rated. Its screen waits behind the rating,
    /// and so does the end of its movie, which shows the rating.
    @ObservationIgnored private var ratingIsComing = false
    @ObservationIgnored private var waitingCard: TimelapseEndCard?
    @ObservationIgnored private var waitLimit: Task<Void, Never>?
    /// How long the movie waits for a rating before it's saved without one.
    private static let longestWait: Duration = .seconds(120)
    /// Turned on at least once, or there are videos to watch.
    var hasBeenUsed: Bool { everOn || !movies.isEmpty }

    enum Destination: Equatable { case gallery, settings }
    enum SessionMovie: Equatable { case none, saving, saved(URL) }

    /// Camera time this session; under a minute makes no movie.
    @ObservationIgnored private var recordedSeconds: TimeInterval = 0
    @ObservationIgnored private var recordingSince: Date?

    @ObservationIgnored private let recorder = TimelapseRecorder()
    /// What the timer last asked for, so turning it on mid-block starts straight away.
    @ObservationIgnored private var blockCounting = false
    @ObservationIgnored private var asking = false

    private init() {
        let on = UserDefaults.standard.bool(forKey: Self.enabledKey)
        enabled = on
        everOn = on || UserDefaults.standard.bool(forKey: Self.everOnKey)
        recorder.onSaved = { url in
            Task { @MainActor in Timelapse.shared.saved(url) }
        }
        recorder.onDiscarded = {
            Task { @MainActor in
                if Timelapse.shared.sessionMovie == .saving {
                    Timelapse.shared.sessionMovie = .none
                    Timelapse.shared.revealing = false
                }
            }
        }
        recorder.onCamera = { camera in
            Task { @MainActor in Timelapse.shared.camera = camera }
        }
        recorder.onProblem = { message in
            Task { @MainActor in
                Timelapse.shared.problem = message
                Timelapse.shared.isRecording = false
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Timelapse.shared.recorder.finishBeforeQuitting() }
        }
        Self.prepareFolder()
        refreshMovies()
        cleanUp()
        shortenLeftovers()
    }

    /// Closes any movie being recorded, before an update quits the app.
    func closeBeforeQuitting() { recorder.finishBeforeQuitting() }

    /// Movies still to be shortened, by file name, with how many camera frames each has.
    nonisolated private static let unshortenedKey = "timelapseUnshortened"

    nonisolated fileprivate static func setUnshortened(_ url: URL, kept: Int?) {
        var list = UserDefaults.standard.dictionary(forKey: unshortenedKey) ?? [:]
        list[url.lastPathComponent] = kept
        UserDefaults.standard.set(list.isEmpty ? nil : list, forKey: unshortenedKey)
    }

    /// Quitting doesn't wait for a long movie to be shortened, so that happens at the next launch.
    private func shortenLeftovers() {
        for (name, kept) in UserDefaults.standard.dictionary(forKey: Self.unshortenedKey) ?? [:] {
            let url = Self.folder.appendingPathComponent(name)
            TimelapseShortener.shorten(url, kept: kept as? Int ?? 0) { _ in
                Task { @MainActor in
                    Self.setUnshortened(url, kept: nil)
                    TimelapsePoster.forget(url)
                    Timelapse.shared.refreshMovies()
                }
            }
        }
    }

    /// The space the videos take, for Settings and the gallery.
    var storageText: String {
        let count = movies.count == 1 ? "1 video" : "\(movies.count) videos"
        return "\(count), \(ByteCountFormatter.string(fromByteCount: storageBytes, countStyle: .file))"
    }

    /// Moves videos past the keep setting to the Trash.
    func cleanUp() {
        guard keepDays > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(keepDays) * 86_400)
        let old = movies.filter { $0.date < cutoff && $0.date != .distantPast }
        if !old.isEmpty { trash(old) }
    }

    /// Reads the folder: a short listing, done at launch, after a save and when the
    /// gallery opens.
    func refreshMovies() {
        let keys: [URLResourceKey] = [.creationDateKey, .fileSizeKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: keys,
                                                                   options: [.skipsHiddenFiles])) ?? []
        // The name says when it started ("Study 2026-12-11 at 22.04"), and survives a copy;
        // the file's date is for movies renamed by hand.
        let named = DateFormatter()
        named.dateFormat = "yyyy-MM-dd 'at' HH.mm"
        func date(_ url: URL) -> Date {
            let name = url.deletingPathExtension().lastPathComponent
            if name.hasPrefix("Study "), let parsed = named.date(from: String(name.dropFirst(6).prefix(19))) { return parsed }
            return (try? url.resourceValues(forKeys: Set(keys)).creationDate) ?? .distantPast
        }
        let found = files
            .filter { $0.pathExtension.lowercased() == "mov" }
            .map { TimelapseMovie(url: $0, date: date($0)) }
            .sorted { $0.date > $1.date }
        if found != movies { movies = found }
        let bytes = found.reduce(Int64(0)) { $0 + Int64((try? $1.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        if bytes != storageBytes { storageBytes = bytes }
    }

    /// Opens a movie in the player, in the main window.
    func open(_ url: URL) {
        refreshMovies()
        playing = movies.first { $0.url == url } ?? TimelapseMovie(url: url, date: Date())
        goTo = .gallery
        NSApp.activate()
    }

    /// Moves videos to the Trash, where they can still be put back.
    func trash(_ movie: TimelapseMovie) { trash([movie]) }

    func trash(_ list: [TimelapseMovie]) {
        let urls = list.map(\.url)
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.recycle(urls) { _, _ in
            Task { @MainActor in
                urls.forEach(TimelapsePoster.forget)
                Timelapse.shared.refreshMovies()
            }
        }
    }

    func trashAll() { trash(movies) }

    func trash(olderThan days: Int) {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        trash(movies.filter { $0.date < cutoff })
    }

    /// Where the movies go: Pomofocus's own folder in Application Support, not Movies, so
    /// they stay out of the way of other apps, Spotlight and anyone browsing Movies.
    nonisolated static var folder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Pomofocus/Timelapses", isDirectory: true)
    }

    /// Makes the folder readable only by this user, keeps Spotlight out, and moves in any
    /// movies an earlier version saved to Movies/Pomofocus.
    nonisolated static func prepareFolder() {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let noIndex = folder.appendingPathComponent(".metadata_never_index")
        if !fm.fileExists(atPath: noIndex.path) { fm.createFile(atPath: noIndex.path, contents: nil) }
        guard let movies = fm.urls(for: .moviesDirectory, in: .userDomainMask).first else { return }
        let old = movies.appendingPathComponent("Pomofocus", isDirectory: true)
        let files = (try? fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension.lowercased() == "mov" && file.lastPathComponent.hasPrefix("Study ") {
            let target = folder.appendingPathComponent(file.lastPathComponent)
            guard !fm.fileExists(atPath: target.path), (try? fm.moveItem(at: file, to: target)) != nil else { continue }
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
        }
        let left = (try? fm.contentsOfDirectory(atPath: old.path))?.filter { $0 != ".DS_Store" } ?? ["?"]
        if left.isEmpty { try? fm.removeItem(at: old) }
    }

    /// Turning it on asks macOS for the camera the first time.
    func setEnabled(_ on: Bool) async {
        problem = nil
        guard on else {
            enabled = false
            offMidSession = filmedThisSession
            UserDefaults.standard.set(false, forKey: Self.enabledKey)
            // Off mid-session pauses the camera; the movie stays open, so turning it back on
            // carries on in the same one, and ending the session still closes it.
            update(recording: blockCounting)
            return
        }
        guard AVCaptureDevice.default(for: .video) != nil else {
            problem = "No camera found on this Mac."
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                problem = Self.deniedMessage
                return
            }
        default:
            problem = Self.deniedMessage
            return
        }
        enabled = true
        offMidSession = false
        everOn = true
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        UserDefaults.standard.set(true, forKey: Self.everOnKey)
        update(recording: blockCounting)
    }

    static let deniedMessage = "Pomofocus can't use the camera. Turn it on in System Settings, under Privacy & Security, Camera."

    /// Call whenever the timer changes. `recording` is true while a focus block counts;
    /// `live` is what the corner readout shows about it.
    func update(recording: Bool, live: TimelapseLive? = nil) {
        blockCounting = recording
        // The next session started before the last one was rated: finish that movie first.
        if recording { closeWaiting() }
        if let live { recorder.setLive(live) }
        let access = AVCaptureDevice.authorizationStatus(for: .video)
        // Camera access was reset since the switch was turned on: ask again, or say why
        // nothing is being recorded.
        if recording, enabled, !asking {
            if access == .notDetermined {
                asking = true
                Task {
                    let granted = await AVCaptureDevice.requestAccess(for: .video)
                    asking = false
                    if !granted { problem = Self.deniedMessage }
                    update(recording: blockCounting)
                }
            } else if access != .authorized {
                problem = Self.deniedMessage
            }
        }
        let wanted = recording && enabled && access == .authorized
        timelapseLog.info("update: block counting \(recording, privacy: .public), on \(self.enabled, privacy: .public), access \(access.rawValue, privacy: .public), camera \(wanted, privacy: .public)")
        guard wanted != isRecording else { return }
        isRecording = wanted
        if wanted {
            recordingSince = Date()
        } else if let since = recordingSince {
            recordedSeconds += Date().timeIntervalSince(since)
            recordingSince = nil
        }
        if wanted { recorder.startCamera() } else { recorder.stopCamera() }
    }

    /// Shows "Your timelapse" after the session's celebration, or straight away without one.
    func showRevealIfPending() {
        guard revealPending, !ratingIsComing, !CelebrationController.shared.isShowing else { return }
        revealPending = false
        if sessionMovie != .none { revealing = true }
    }

    /// Something was filmed this session, so the end card is worth working out.
    var filmedThisSession: Bool { recordedSeconds > 0 || recordingSince != nil }

    /// The session ended: close the movie, with the session's numbers as its last frame.
    /// `ratingIsComing` holds it open until `rated`, for a couple of minutes at most.
    func finishSession(card: TimelapseEndCard? = nil, ratingIsComing: Bool = false) {
        closeWaiting()
        if let since = recordingSince { recordedSeconds += Date().timeIntervalSince(since) }
        // The summary leaves room for the movie only when there's enough for one.
        sessionMovie = recordedSeconds >= 55 ? .saving : .none
        revealPending = sessionMovie == .saving
        recordedSeconds = 0
        recordingSince = nil
        isRecording = false
        offMidSession = false
        self.ratingIsComing = ratingIsComing
        guard ratingIsComing, let card, sessionMovie == .saving else { return recorder.finish(card: card) }
        waitingCard = card
        recorder.hold(card: card)
        waitLimit = Task {
            try? await Task.sleep(for: Self.longestWait)
            if !Task.isCancelled { closeWaiting() }
        }
    }

    /// The rating was given, or skipped: the movie ends with it, then has its turn on screen.
    func rated(quality: String?) {
        waitingCard?.quality = quality
        closeWaiting()
        ratingIsComing = false
        guard revealPending else { return }
        Task {
            // A window drops a sheet asked for while another is closing.
            try? await Task.sleep(for: .milliseconds(500))
            showRevealIfPending()
        }
    }

    private func closeWaiting() {
        waitLimit?.cancel()
        waitLimit = nil
        guard let card = waitingCard else { return }
        waitingCard = nil
        recorder.finish(card: card)
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    func showFolder() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        if let lastMovie, FileManager.default.fileExists(atPath: lastMovie.path) {
            NSWorkspace.shared.activateFileViewerSelecting([lastMovie])
        } else {
            NSWorkspace.shared.open(Self.folder)
        }
    }

    private func saved(_ url: URL) {
        lastMovie = url
        if sessionMovie == .saving { sessionMovie = .saved(url) }
        refreshMovies()
        cleanUp()
        let content = UNMutableNotificationContent()
        content.title = "Your study timelapse is ready"
        content.body = "Click to watch it."
        content.userInfo = ["timelapse": url.path]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "timelapse.\(url.lastPathComponent)", content: content, trigger: nil))
    }
}

/// The camera and the movie writer. Everything here runs on one serial queue.
/// The capture session, handed to the main thread for the preview layer.
final class CameraSession: @unchecked Sendable, Equatable {
    let session: AVCaptureSession
    /// The preview's layer, attached before the camera starts and then left alone: changing
    /// a running session, even pausing its preview, puts the camera back to full speed.
    let preview: AVCaptureVideoPreviewLayer
    init(_ session: AVCaptureSession, preview: AVCaptureVideoPreviewLayer) {
        self.session = session
        self.preview = preview
    }

    /// Connects the preview, mirrored, if it isn't already.
    func attachPreview() {
        guard preview.session == nil else { return }
        preview.session = session
        if let connection = preview.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
    }
    static func == (a: CameraSession, b: CameraSession) -> Bool { a === b }
}

final class TimelapseRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    var onSaved: (@Sendable (URL) -> Void)?
    var onProblem: (@Sendable (String) -> Void)?
    var onCamera: (@Sendable (CameraSession?) -> Void)?
    var onDiscarded: (@Sendable () -> Void)?

    private let queue = DispatchQueue(label: "pomofocus.timelapse", qos: .utility)
    private var session: AVCaptureSession?
    private var writer: AVAssetWriter?
    private var input: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var frames: Int64 = 0
    private var lastKept: Date?
    private var wantsCamera = false
    private var device: AVCaptureDevice?
    private var lowFormat: AVCaptureDevice.Format?
    private var previewLayer = AVCaptureVideoPreviewLayer()
    /// The corner readout's details, the session's line so far, and a clean copy of the
    /// last frame for the end card.
    private var live: TimelapseLive?
    private var trace = FocusTrace()
    private var firstFocus: TimeInterval = 0
    private var firstFrame: Date?
    private var clean: CVPixelBuffer?
    private var held: TimelapseEndCard?
    /// The end card stays on screen this long.
    private static let endCardFrames: Int64 = 2 * Int64(Timelapse.framesPerSecond)

    /// Under a minute of focus isn't worth a movie.
    private static let minimumFrames: Int64 = 12
    /// After this long with no frame, the next frame starts a new movie, so a session left
    /// open overnight doesn't run into the next day's.
    private static let newMovieGap: TimeInterval = 3 * 3600
    /// The movie's width: 1080p, or the camera's widest if it has no 1080p format.
    private static let width = 1920
    /// The camera's rate while no other app uses it: the slowest a 1080p Mac camera goes.
    private static let cameraFPS = 15.0
    func startCamera() {
        queue.async { [self] in
            wantsCamera = true
            if session == nil, !makeSession() { return }
            guard wantsCamera, let session, !session.isRunning else { return }
            let camera = CameraSession(session, preview: previewLayer)
            if UserDefaults.standard.object(forKey: Timelapse.previewKey) as? Bool ?? true { camera.attachPreview() }
            let shared = device.map { Self.runningSomewhere($0.uniqueID) } ?? true
            session.startRunning()
            timelapseLog.info("camera running: \(session.isRunning, privacy: .public), in use by another app: \(shared, privacy: .public)")
            onCamera?(camera)
            if !shared { slowDown() }
        }
    }

    func stopCamera() {
        queue.async { [self] in
            wantsCamera = false
            session?.stopRunning()
            onCamera?(nil)
        }
    }

    func setLive(_ live: TimelapseLive) {
        queue.async { [self] in self.live = live }
    }

    func finish(card: TimelapseEndCard?) {
        queue.async { [self] in
            letGoOfCamera()
            held = nil
            closeMovie(card: card, completion: nil)
        }
    }

    /// The session is over but its movie stays open for a rating. `card` is what it ends
    /// with if the app quits first.
    func hold(card: TimelapseEndCard) {
        queue.async { [self] in
            letGoOfCamera()
            held = card
        }
    }

    /// Between sessions the camera is let go of entirely.
    private func letGoOfCamera() {
        wantsCamera = false
        session?.stopRunning()
        onCamera?(nil)
        session = nil
        device = nil
    }

    /// On quit, wait a moment for the movie to close so it plays to the end.
    func finishBeforeQuitting() {
        let done = DispatchSemaphore(value: 0)
        queue.async { [self] in
            wantsCamera = false
            session?.stopRunning()
            session = nil
            device = nil
            closeMovie(card: held) { done.signal() }
        }
        _ = done.wait(timeout: .now() + 3)
    }

    // MARK: Camera

    private func makeSession() -> Bool {
        guard let device = AVCaptureDevice.default(for: .video) else {
            timelapseLog.error("no camera")
            onProblem?("No camera found on this Mac.")
            return false
        }
        let deviceInput: AVCaptureDeviceInput
        do {
            deviceInput = try AVCaptureDeviceInput(device: device)
        } catch {
            timelapseLog.error("camera input failed: \(error.localizedDescription, privacy: .public)")
            onProblem?("The camera couldn't start: \(error.localizedDescription)")
            return false
        }
        let session = AVCaptureSession()
        session.beginConfiguration()
        guard session.canAddInput(deviceInput) else {
            session.commitConfiguration()
            onProblem?("The camera is in use by another app.")
            return false
        }
        session.addInput(deviceInput)

        // The smallest format at least as wide as the movie, or the widest there is: the
        // least work for the camera and for the Mac.
        func area(_ format: AVCaptureDevice.Format) -> Int {
            let d = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return Int(d.width) * Int(d.height)
        }
        let wideEnough = device.formats.filter { CMVideoFormatDescriptionGetDimensions($0.formatDescription).width >= Int32(Self.width) }
        let format = wideEnough.min { area($0) < area($1) } ?? device.formats.max { area($0) < area($1) }
        let size = format.map { CMVideoFormatDescriptionGetDimensions($0.formatDescription) } ?? CMVideoDimensions(width: 1280, height: 720)
        let width = min(Self.width, Int(size.width)) / 2 * 2
        let height = max(2, Int((Double(width) * Double(size.height) / Double(max(1, size.width))).rounded() / 2) * 2)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        // The camera's own YUV format at its own size where possible, so the Mac doesn't
        // convert or scale every frame before Pomofocus drops most of them.
        let native = format.map { CMFormatDescriptionGetMediaSubType($0.formatDescription) }
        let yuv: OSType = native == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
            ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        var settings: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: yuv]
        // A fixed size, so frames stay the same if another app changes the camera's format.
        settings[kCVPixelBufferWidthKey as String] = width
        settings[kCVPixelBufferHeightKey as String] = height
        output.videoSettings = settings
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else {
            session.commitConfiguration()
            onProblem?("The camera couldn't start.")
            return false
        }
        session.addOutput(output)
        // Hand Pomofocus one frame a second, not the camera's full rate: it keeps one in
        // five of those anyway. This is Pomofocus's own connection, so other apps are
        // unaffected. The preview has its own connection and stays smooth.
        if let connection = output.connection(with: .video), connection.isVideoMinFrameDurationSupported {
            connection.videoMinFrameDuration = CMTime(value: 1, timescale: 1)
        }
        session.commitConfiguration()
        NotificationCenter.default.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] note in
            let error = note.userInfo?[AVCaptureSessionErrorKey] as? Error
            timelapseLog.error("camera stopped: \(error?.localizedDescription ?? "unknown", privacy: .public)")
            self?.onProblem?("The camera stopped: \(error?.localizedDescription ?? "unknown error")")
        }
        timelapseLog.info("camera \(device.localizedName, privacy: .private), \(size.width, privacy: .public)x\(size.height, privacy: .public), frames \(width, privacy: .public)x\(height, privacy: .public)")
        previewLayer = AVCaptureVideoPreviewLayer()
        self.session = session
        self.device = device
        lowFormat = format
        return true
    }

    /// The small format at a low rate, smooth enough for the preview: about 10% less CPU
    /// than the camera's own 30 frames a second.
    ///
    /// The camera has one format and rate, shared by every app using it, and a video call
    /// that's already running drops to whatever is set here and stays there. So this runs
    /// only as the camera starts, and only if no other app has it. A call that starts later
    /// sets its own rate, and nothing here changes it back. Turning the preview on partway
    /// through a recording puts the camera at full speed until it next starts.
    private func slowDown(retry: Bool = true) {
        guard let device, let format = lowFormat, let range = format.videoSupportedFrameRateRanges
            .max(by: { $0.maxFrameRate < $1.maxFrameRate }), (try? device.lockForConfiguration()) != nil else { return }
        let fps = min(max(Self.cameraFPS, range.minFrameRate), range.maxFrameRate)
        let duration = CMTime(value: 1000, timescale: CMTimeScale(fps * 1000))
        if device.activeFormat != format { device.activeFormat = format }
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        device.unlockForConfiguration()
        let set = device.activeVideoMinFrameDuration
        timelapseLog.info("camera rate: \(set.seconds > 0 ? 1 / set.seconds : 0, privacy: .public) fps")
        // Just after starting, the camera can put its own rate back; one more go settles it.
        if retry, abs(set.seconds - duration.seconds) > 0.001 {
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.session?.isRunning == true else { return }
                self.slowDown(retry: false)
            }
        }
    }

    /// Whether any app has the camera running, asked of CoreMediaIO before Pomofocus starts
    /// it. AVCaptureDevice.isInUseByAnotherApplication stays false even during a FaceTime
    /// call. If it can't be answered, assume yes, so a call is never slowed.
    private static func runningSomewhere(_ uid: String) -> Bool {
        func address(_ selector: Int) -> CMIOObjectPropertyAddress {
            CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(selector),
                                      mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                      mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        }
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var list = address(kCMIOHardwarePropertyDevices)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &list, 0, nil, &size) == 0 else { return true }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        guard CMIOObjectGetPropertyData(system, &list, 0, nil, size, &size, &ids) == 0 else { return true }
        for id in ids {
            var name = address(kCMIODevicePropertyDeviceUID)
            var found: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard CMIOObjectGetPropertyData(id, &name, 0, nil, nameSize, &nameSize, &found) == 0,
                  let found = found?.takeRetainedValue() as String?, found == uid else { continue }
            var state = address(kCMIODevicePropertyDeviceIsRunningSomewhere)
            var running: UInt32 = 0
            var stateSize = UInt32(MemoryLayout<UInt32>.size)
            guard CMIOObjectGetPropertyData(id, &state, 0, nil, stateSize, &stateSize, &running) == 0 else { return true }
            return running != 0
        }
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // Most frames are dropped here, before anything is done with them.
        let now = Date()
        if let lastKept, now.timeIntervalSince(lastKept) < Timelapse.secondsPerFrame { return }
        guard wantsCamera, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if let lastKept, now.timeIntervalSince(lastKept) > Self.newMovieGap, writer != nil {
            closeMovie(card: nil, completion: nil)
        }
        if writer == nil, !openMovie(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer)) {
            // Don't retry on every frame; try again at the next kept frame.
            lastKept = now
            return
        }
        guard let input, let adaptor, input.isReadyForMoreMediaData else { return }
        // A longer gap than a dropped frame or two is a break or a pause: the line runs flat.
        let afterGap = lastKept.map { now.timeIntervalSince($0) > 3 * Timelapse.secondsPerFrame } ?? false
        lastKept = now
        let focused = live?.focused(at: now) ?? Double(frames) * Timelapse.secondsPerFrame
        let start = firstFrame ?? now
        if firstFrame == nil { firstFocus = focused }
        firstFrame = start
        // The line starts from nothing at the first frame, whenever the camera came on.
        trace.add(wall: now.timeIntervalSince(start), focus: max(0, focused - firstFocus), afterGap: afterGap, block: live?.block)
        keepClean(buffer)
        TimelapseOverlay.drawLive(on: buffer, focused: focused, trace: trace, live: live, clock: Timelapse.showsClock ? now : nil)
        if adaptor.append(buffer, withPresentationTime: CMTime(value: frames, timescale: Timelapse.framesPerSecond)) {
            frames += 1
            if frames == 1 || frames % 12 == 0 { timelapseLog.info("frames kept: \(self.frames, privacy: .public)") }
        } else if let error = writer?.error {
            timelapseLog.error("frame not written: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Movie

    private func openMovie(width: Int, height: Int) -> Bool {
        let folder = Timelapse.folder
        Timelapse.prepareFolder()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm"
        var url = folder.appendingPathComponent("Study \(formatter.string(from: Date())).mov")
        var copy = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("Study \(formatter.string(from: Date())) \(copy).mov")
            copy += 1
        }
        let writer: AVAssetWriter
        do {
            writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        } catch {
            timelapseLog.error("movie not created: \(error.localizedDescription, privacy: .public)")
            onProblem?("The timelapse couldn't be saved: \(error.localizedDescription)")
            return false
        }
        // Written in pieces, so a crash, a forced quit or a power cut still leaves a movie
        // that plays. The interval is movie time, not clock time: at one frame every 5 s and
        // 30 frames a second, one second of movie is 2.5 minutes of recording. It was 30 s
        // of movie (75 minutes), so most sessions never wrote a piece before they ended.
        writer.movieFragmentInterval = CMTime(seconds: 1, preferredTimescale: 600)
        let input = TimelapseShortener.videoInput(for: writer, width: width, height: height)
        input.expectsMediaDataInRealTime = true
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        guard writer.canAdd(input) else {
            timelapseLog.error("movie input refused for \(width, privacy: .public)x\(height, privacy: .public)")
            onProblem?("The timelapse couldn't be saved at this camera size.")
            return false
        }
        writer.add(input)
        guard writer.startWriting() else {
            let message = writer.error?.localizedDescription ?? "unknown error"
            timelapseLog.error("movie didn't start: \(message, privacy: .public)")
            onProblem?("The timelapse couldn't be saved: \(message)")
            return false
        }
        // Only this user can open the movie.
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        timelapseLog.info("movie started: \(width, privacy: .public)x\(height, privacy: .public), \(input.outputSettings?[AVVideoCodecKey] as? String ?? "", privacy: .public)")
        writer.startSession(atSourceTime: .zero)
        self.writer = writer
        self.input = input
        self.adaptor = adaptor
        frames = 0
        trace = FocusTrace()
        firstFrame = nil
        return true
    }

    private func closeMovie(card: TimelapseEndCard?, completion: (@Sendable () -> Void)?) {
        guard let writer, let input, let adaptor else { onDiscarded?(); completion?(); return }
        let url = writer.outputURL
        let kept = frames
        let lastClean = clean
        self.writer = nil
        self.input = nil
        self.adaptor = nil
        frames = 0
        lastKept = nil
        clean = nil
        guard kept >= Self.minimumFrames else {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
            onDiscarded?()
            completion?()
            return
        }
        var end = kept
        if let card, let lastClean {
            // The same frame at the start and end of two seconds; the second costs
            // almost nothing to encode, and it holds the card on screen in every player.
            TimelapseOverlay.drawEndCard(on: lastClean, card: card, trace: trace)
            for at in [kept, kept + Self.endCardFrames - 1] {
                for _ in 0..<50 where !input.isReadyForMoreMediaData { usleep(20_000) }
                guard input.isReadyForMoreMediaData,
                      adaptor.append(lastClean, withPresentationTime: CMTime(value: at, timescale: Timelapse.framesPerSecond)) else { break }
                end = at + 1
            }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: end, timescale: Timelapse.framesPerSecond))
        let saved = onSaved
        let discarded = onDiscarded
        nonisolated(unsafe) let finishing = writer
        writer.finishWriting {
            timelapseLog.info("movie closed: \(finishing.status.rawValue, privacy: .public), \(kept, privacy: .public) frames, \(finishing.error?.localizedDescription ?? "no error", privacy: .public)")
            guard finishing.status == .completed else { discarded?(); completion?(); return }
            guard kept > TimelapseShortener.longest else { saved?(url); completion?(); return }
            Timelapse.setUnshortened(url, kept: Int(kept))
            // A completion means the app is quitting: the next launch shortens it.
            if let completion { saved?(url); completion(); return }
            let began = Date()
            TimelapseShortener.shorten(url, kept: Int(kept)) { done in
                timelapseLog.info("movie shortened: \(done, privacy: .public), \(Date().timeIntervalSince(began), privacy: .public) s")
                Timelapse.setUnshortened(url, kept: nil)
                saved?(url)
            }
        }
    }

    /// Copies the frame before anything is drawn on it, so the end card starts clean.
    /// One frame-sized buffer, reused.
    private func keepClean(_ buffer: CVPixelBuffer) {
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        let format = CVPixelBufferGetPixelFormatType(buffer)
        if let c = clean, CVPixelBufferGetWidth(c) != w || CVPixelBufferGetHeight(c) != h || CVPixelBufferGetPixelFormatType(c) != format {
            clean = nil
        }
        if clean == nil {
            var made: CVPixelBuffer?
            CVPixelBufferCreate(nil, w, h, format, [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
            clean = made
        }
        guard let clean else { return }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        CVPixelBufferLockBaseAddress(clean, [])
        defer {
            CVPixelBufferUnlockBaseAddress(clean, [])
            CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        }
        let planes = CVPixelBufferIsPlanar(buffer) ? CVPixelBufferGetPlaneCount(buffer) : 0
        for plane in 0..<max(1, planes) {
            let planar = planes > 0
            guard let from = planar ? CVPixelBufferGetBaseAddressOfPlane(buffer, plane) : CVPixelBufferGetBaseAddress(buffer),
                  let to = planar ? CVPixelBufferGetBaseAddressOfPlane(clean, plane) : CVPixelBufferGetBaseAddress(clean) else { continue }
            let fromRow = planar ? CVPixelBufferGetBytesPerRowOfPlane(buffer, plane) : CVPixelBufferGetBytesPerRow(buffer)
            let toRow = planar ? CVPixelBufferGetBytesPerRowOfPlane(clean, plane) : CVPixelBufferGetBytesPerRow(clean)
            let rows = planar ? CVPixelBufferGetHeightOfPlane(buffer, plane) : h
            if fromRow == toRow {
                memcpy(to, from, fromRow * rows)
            } else {
                for r in 0..<rows { memcpy(to + r * toRow, from + r * fromRow, min(fromRow, toRow)) }
            }
        }
        CVBufferPropagateAttachments(buffer, clean)
    }
}
