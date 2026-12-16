import AppKit
import SwiftUI

/// Finds a newer Pomofocus on GitHub and installs it in place, so updating is one click.
/// The only request is to the public releases page; nothing about you or your data is sent.
@MainActor
@Observable
final class Updater {
    static let shared = Updater()

    struct Release: Equatable, Codable {
        let version: String
        let notes: String
        let downloadURL: URL
        var downloadSize: Int64?
        /// The small update: everything except the sounds that haven't changed.
        var smallURL: URL?
        var smallSize: Int64?
    }

    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case downloading
        case installing
        case failed(String)
    }

    var phase: Phase = .idle
    /// How far the download has got.
    var downloaded = DownloadAmount(received: 0, total: 0)
    @ObservationIgnored private var installTask: Task<Void, Never>?
    var showsSheet = false
    /// A newer version waiting to be installed: shows the red dot on Settings and the
    /// banner. Remembered across launches until it's installed.
    private(set) var available: Release?
    var showsWhatsNew = false
    /// Saves the user's data before the app quits to update. Set by the app at launch.
    @ObservationIgnored var prepareToQuit: (() async -> Bool)?
    /// Whether a block is running, so the update can say the timer carries on through it.
    @ObservationIgnored var timerIsRunning: (() -> Bool)?
    /// What's going on in the app, for deciding whether an update may install itself.
    @ObservationIgnored var quietState: (() -> QuietUpdate)?
    @ObservationIgnored private var schedule: Timer?
    /// The install under way started on its own, so it stays out of sight.
    @ObservationIgnored private var isQuietInstall = false

    static let releasesPage = URL(string: "https://github.com/CryptoChefA/pomofocus-mac/releases/latest")!
    private static let latestAPI = URL(string: "https://api.github.com/repos/CryptoChefA/pomofocus-mac/releases/latest")!
    static let autoCheckKey = "checkForUpdatesAutomatically"
    static let autoInstallKey = "installUpdatesAutomatically"
    /// The version that last failed to install itself, and when.
    private static let failedVersionKey = "autoUpdateFailedVersion"
    private static let failedAtKey = "autoUpdateFailedAt"
    private static let lastCheckKey = "lastUpdateCheck"
    private static let availableKey = "availableUpdate"

    var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    private init() {
        // Bring back an update found earlier, if it's still newer than this copy.
        if let data = UserDefaults.standard.data(forKey: Self.availableKey),
           let release = try? JSONDecoder().decode(Release.self, from: data),
           Self.isVersion(release.version, newerThan: currentVersion) {
            available = release
        } else {
            UserDefaults.standard.removeObject(forKey: Self.availableKey)
        }
    }

    private func remember(_ release: Release?) {
        available = release
        if let release, let data = try? JSONEncoder().encode(release) {
            UserDefaults.standard.set(data, forKey: Self.availableKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.availableKey)
        }
    }

    /// The banner's Update now: opens the progress sheet and installs straight away.
    func installAvailable() {
        guard let release = available else { return }
        showsSheet = true
        startInstall(release)
    }

    func startInstall(_ release: Release) {
        guard phase != .downloading, phase != .installing else { return }
        isQuietInstall = false
        phase = .downloading
        installTask = Task { await install(release) }
    }

    /// Stops the download. Nothing has been changed yet, and the update stays available.
    func cancelDownload() {
        guard phase == .downloading else { return }
        installTask?.cancel()
        installTask = nil
        phase = .idle
        showsSheet = false
    }

    // MARK: On its own

    /// Looks for an update at launch and then through the day, however long the app stays
    /// open, and installs it once nobody is using the Mac if that's switched on.
    func startSchedule() {
        guard schedule == nil else { return }
        Task { await look() }
    }

    private func look() async {
        await checkAutomaticallyIfDue()
        installQuietlyIfPossible()
        let waiting = available != nil && UserDefaults.standard.bool(forKey: Self.autoInstallKey)
        let wait = QuietUpdate.nextLook(waiting: waiting)
        let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { () -> Void in Task { await self?.look() } }
        }
        // Nobody is waiting on this, so let the Mac wake up for it when it's awake anyway.
        timer.tolerance = wait / 4
        RunLoop.main.add(timer, forMode: .common)
        schedule = timer
    }

    private var isQuietEnough: Bool {
        guard var state = quietState?(), let release = available else { return false }
        let defaults = UserDefaults.standard
        state.isOn = defaults.bool(forKey: Self.autoInstallKey)
        state.inFront = NSApp.isActive
        // What's new can sit open for days after an update nobody was there for; the next
        // one may replace it. Any other sheet is something you were in the middle of.
        if showsSheet || (!showsWhatsNew && NSApp.windows.contains { $0.attachedSheet != nil }) { state.inUse = true }
        if defaults.string(forKey: Self.failedVersionKey) == release.version {
            state.lastFailure = defaults.object(forKey: Self.failedAtKey) as? Date
        }
        return state.mayInstall(now: Date())
    }

    private func installQuietlyIfPossible() {
        guard phase == .idle, let release = available, isQuietEnough else { return }
        // Where macOS would ask for a password, or the app can't be replaced, leave it to
        // Update now: a password prompt out of nowhere looks like something else.
        let target = Self.originalLocation(of: Bundle.main.bundleURL)
        guard !target.path.contains("/AppTranslocation/"),
              FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path) else { return }
        isQuietInstall = true
        phase = .downloading
        installTask = Task { await install(release) }
    }

    /// At most once a day, quietly; only speaks up when there's something new.
    func checkAutomaticallyIfDue() async {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: Self.autoCheckKey) as? Bool ?? true else { return }
        if let last = defaults.object(forKey: Self.lastCheckKey) as? Date, Date().timeIntervalSince(last) < 86_400 { return }
        await check(userInitiated: false)
    }

    func check(userInitiated: Bool) async {
        if userInitiated, phase == .downloading || phase == .installing { showsSheet = true }
        guard phase != .checking, phase != .downloading, phase != .installing else { return }
        if userInitiated { showsSheet = true }
        phase = .checking
        do {
            var request = URLRequest(url: Self.latestAPI, timeoutInterval: 20)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("Pomofocus/\(currentVersion)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.unreachable }
            let release = try Self.parse(data)
            UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
            if Self.isVersion(release.version, newerThan: currentVersion) {
                remember(release)
                // Asked for: answer with the sheet. Found on the daily check: just the red dot
                // on Settings and the banner there, no pop-up.
                phase = userInitiated ? .available(release) : .idle
            } else {
                remember(nil)
                phase = userInitiated ? .upToDate : .idle
            }
        } catch {
            phase = userInitiated ? .failed("Couldn't reach GitHub. Check your connection and try again.") : .idle
        }
    }

    /// Downloads the new version, checks it's really Pomofocus, swaps it in and reopens.
    private func install(_ release: Release) async {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("PomofocusUpdate-\(UUID().uuidString)")
        do {
            let newApp = try await fetchApp(release, into: work)
            // You came back while it downloaded: leave it for later, unless you've since
            // pressed Update now and are watching it.
            let quiet = isQuietInstall && !showsSheet
            if quiet, !isQuietEnough {
                try? FileManager.default.removeItem(at: work)
                phase = .idle
                return
            }

            let target = Self.originalLocation(of: Bundle.main.bundleURL)
            guard !target.path.contains("/AppTranslocation/") else { throw UpdateError.translocated }
            let writable = FileManager.default.isWritableFile(atPath: target.deletingLastPathComponent().path)
            // Never quit to update if the user's data didn't save.
            guard await prepareToQuit?() ?? true else { throw UpdateError.notSaved }
            if writable {
                try launchSwap(newApp: newApp, target: target, quietly: quiet)
            } else {
                // A folder this account can't write to, such as Applications on a standard
                // account: macOS asks for an administrator's password and swaps the app
                // in place, then the new version opens once this one has quit.
                try await Self.swapAsAdministrator(newApp: newApp, target: target)
                try launchReopen(target: target)
            }
            // An open sheet makes macOS refuse to quit, so close them first.
            for window in NSApp.windows {
                if let sheet = window.attachedSheet { window.endSheet(sheet) }
            }
            NSApp.terminate(nil)
            // Data is already saved; if something still holds the app open, leave anyway.
            try? await Task.sleep(for: .seconds(3))
            exit(0)
        } catch {
            try? FileManager.default.removeItem(at: work)
            // Cancelled: the window is already closed, and another try may have started.
            guard !Task.isCancelled else { return }
            if isQuietInstall, !showsSheet {
                // Tried on its own: say nothing, and leave this version alone for a day.
                UserDefaults.standard.set(release.version, forKey: Self.failedVersionKey)
                UserDefaults.standard.set(Date(), forKey: Self.failedAtKey)
                phase = .idle
                return
            }
            phase = .failed((error as? UpdateError)?.message ?? "The download didn't finish. Try again, or download it from the website.")
        }
    }

    /// The new app, unpacked and checked. Tries the small update first; if it can't be
    /// completed from this copy's sounds, downloads the full one.
    private func fetchApp(_ release: Release, into work: URL) async throws -> URL {
        if let url = release.smallURL {
            do {
                return try await fetchApp(from: url, size: release.smallSize, into: work.appendingPathComponent("small"), reusingSounds: true)
            } catch let error where error is UpdateError || error is UpdateDownload.BadStatus {
                try Task.checkCancellation()
                phase = .downloading
            }
        }
        return try await fetchApp(from: release.downloadURL, size: release.downloadSize, into: work.appendingPathComponent("full"), reusingSounds: false)
    }

    private func fetchApp(from url: URL, size: Int64?, into folder: URL, reusingSounds: Bool) async throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let zip = folder.appendingPathComponent("Pomofocus.zip")
        try await UpdateDownload.fetch(url, size: size ?? 0, to: zip) { [weak self] in self?.downloaded = $0 }
        phase = .installing
        try await Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
        let newApp = folder.appendingPathComponent("Pomofocus.app")
        if reusingSounds {
            let installed = Bundle.main.bundleURL
            guard await Task.detached(operation: { SmallUpdate.restoreSounds(in: newApp, from: installed) }).value else { throw UpdateError.notPomofocus }
        }
        // Only ever install a bundle that is this app, newer, and intact.
        guard let bundle = Bundle(url: newApp),
              bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
              let version = bundle.infoDictionary?["CFBundleShortVersionString"] as? String,
              Self.isVersion(version, newerThan: currentVersion) else { throw UpdateError.notPomofocus }
        try await Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", newApp.path])
        return newApp
    }

    /// A tiny script that waits for Pomofocus to quit, replaces it, and opens the new one.
    /// If anything fails, the old app is put back.
    /// Quietly, it reopens behind your other windows, or hidden if its window was closed.
    private func launchSwap(newApp: URL, target: URL, quietly: Bool) throws {
        let hasWindow = NSApp.windows.contains { $0.isVisible && $0.canBecomeMain }
        let how = !quietly || NSApp.isActive ? "" : hasWindow ? "-g " : "-g -j "
        let backup = target.path + ".previous"
        let script = """
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
        rm -rf "$3"
        if mv "$2" "$3" && /usr/bin/ditto "$1" "$2"; then
          rm -rf "$3"
        else
          rm -rf "$2"; mv "$3" "$2"
        fi
        /usr/bin/xattr -dr com.apple.quarantine "$2" 2>/dev/null
        /usr/bin/open \(how)"$2"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "pomofocus-update", newApp.path, target.path, backup]
        try process.run()
    }

    /// Swaps the new app in with an administrator's password. The running copy can be
    /// replaced underneath itself; it quits straight after. If anything fails, the old app
    /// is put back and nothing changes.
    private static func swapAsAdministrator(newApp: URL, target: URL) async throws {
        let script = """
        owner=$(/usr/bin/stat -f %u:%g "$2")
        rm -rf "$3"
        if mv "$2" "$3" && /usr/bin/ditto "$1" "$2"; then
          /usr/sbin/chown -R "$owner" "$2"
          /usr/bin/xattr -dr com.apple.quarantine "$2" 2>/dev/null
          rm -rf "$3"
        else
          rm -rf "$2"; mv "$3" "$2"; exit 1
        fi
        """
        // Every value is passed as a quoted argument, never pasted into the command.
        try await run("/usr/bin/osascript", [
            "-e", "on run argv",
            "-e", "do shell script \"/bin/sh -c \" & quoted form of item 1 of argv & \" pomofocus-update \" & quoted form of item 2 of argv & \" \" & quoted form of item 3 of argv & \" \" & quoted form of item 4 of argv with administrator privileges",
            "-e", "end run",
            script, newApp.path, target.path, target.path + ".previous",
        ], failure: .noPermission)
    }

    /// Waits for Pomofocus to quit, then opens the copy that was just put in place.
    private func launchReopen(target: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", """
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done
        /usr/bin/open "$1"
        """, "pomofocus-update", target.path]
        try process.run()
    }

    /// Where the app really is. Opened straight from Downloads without being moved,
    /// macOS runs it from a hidden read-only copy ("App Translocation") that can't be
    /// replaced; the original it came from can.
    private static func originalLocation(of url: URL) -> URL {
        guard url.path.contains("/AppTranslocation/"),
              let security = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY),
              let symbol = dlsym(security, "SecTranslocateCreateOriginalPathForURL") else { return url }
        typealias OriginalPath = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
        let originalPath = unsafeBitCast(symbol, to: OriginalPath.self)
        return originalPath(url as CFURL, nil)?.takeRetainedValue() as URL? ?? url
    }

    private static func run(_ tool: String, _ arguments: [String], failure: UpdateError = .notPomofocus) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.terminationHandler = { finished in
                if finished.terminationStatus == 0 {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: failure)
                }
            }
            do { try process.run() } catch { continuation.resume(throwing: error) }
        }
    }

    // MARK: - Parsing

    static func parse(_ data: Data) throws -> Release {
        struct Payload: Decodable {
            struct Asset: Decodable {
                let name: String
                let browser_download_url: URL
                let size: Int64?
            }
            let tag_name: String
            let body: String?
            let assets: [Asset]
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        func asset(_ name: String) -> Payload.Asset? {
            payload.assets.first {
                $0.name == name && $0.browser_download_url.scheme == "https" && $0.browser_download_url.host == "github.com"
                    && $0.browser_download_url.path.hasPrefix("/CryptoChefA/pomofocus-mac/releases/download/")
            }
        }
        guard let full = asset("Pomofocus.zip") else { throw UpdateError.unreachable }
        let small = asset("Pomofocus-update.zip")
        let version = payload.tag_name.hasPrefix("v") ? String(payload.tag_name.dropFirst()) : payload.tag_name
        return Release(version: version, notes: payload.body ?? "", downloadURL: full.browser_download_url, downloadSize: full.size,
                       smallURL: small?.browser_download_url, smallSize: small?.size)
    }

    /// "0.23.0" is newer than "0.22.1"; missing parts count as 0.
    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let (x, y) = (index < a.count ? a[index] : 0, index < b.count ? b[index] : 0)
            if x != y { return x > y }
        }
        return false
    }

    enum UpdateError: Error {
        case unreachable, notPomofocus, noPermission, translocated, notSaved

        var message: String {
            switch self {
            case .unreachable: "Couldn't reach GitHub. Check your connection and try again."
            case .notPomofocus: "The download failed its check, so nothing was changed. Try again later."
            case .noPermission: "Pomofocus needs your Mac's password to update here. Try again and enter it, or download the new version from the website."
            case .translocated: "Pomofocus can't update itself from Downloads. Drag it into Applications, open it from there and try again."
            case .notSaved: "Your latest changes couldn't be saved, so Pomofocus didn't update."
            }
        }
    }
}

/// The "a new version is ready" sheet, also used for Check for Updates.
struct UpdateSheet: View {
    @Bindable var updater = Updater.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch updater.phase {
            case .available(let release):
                header("Pomofocus \(release.version) is ready", updater.timerIsRunning?() == true
                       ? "You have \(updater.currentVersion). Your timer keeps running, and your sessions, tasks and settings are kept."
                       : "You have \(updater.currentVersion). Your sessions, tasks and settings are kept.")
                if !release.notes.isEmpty {
                    ScrollView {
                        Text(Self.markdown(release.notes))
                            .font(.system(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 220)
                    .padding(12)
                    .background(NonnaTheme.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                buttons {
                    Button("Later") { updater.showsSheet = false }
                        .buttonStyle(NonnaButtonStyle(prominent: false))
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Update now") { updater.startInstall(release) }
                        .buttonStyle(NonnaButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            case .checking:
                header("Checking for updates…", nil)
                ProgressView().controlSize(.small)
            case .downloading:
                header("Downloading the update", closingNote)
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: updater.downloaded.fraction)
                        .tint(NonnaTheme.terracotta)
                        .accessibilityLabel("Download")
                    Text(updater.downloaded.label)
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
                buttons {
                    Button("Cancel") { updater.cancelDownload() }
                        .buttonStyle(NonnaButtonStyle(prominent: false))
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                }
            case .installing:
                header("Installing…", closingNote)
                ProgressView().controlSize(.small)
            case .upToDate:
                header("You're up to date", "Pomofocus \(updater.currentVersion) is the newest version.")
                buttons { Spacer(); okButton }
            case .failed(let message):
                header("Update didn't work", message)
                buttons {
                    Button("Open download page") { NSWorkspace.shared.open(Updater.releasesPage) }
                        .buttonStyle(NonnaButtonStyle(prominent: false))
                    Spacer()
                    okButton
                }
            case .idle:
                EmptyView()
            }
        }
        .padding(28)
        .frame(width: 460, alignment: .leading)
        .background(NonnaTheme.cream)
        .foregroundStyle(NonnaTheme.ink)
        .preferredColorScheme(NonnaTheme.colorScheme)
        .interactiveDismissDisabled(updater.phase == .downloading || updater.phase == .installing)
    }

    private var closingNote: String {
        updater.timerIsRunning?() == true
            ? "Pomofocus closes and reopens when it's done. Your timer keeps counting."
            : "Pomofocus closes and reopens when it's done."
    }

    private var okButton: some View {
        Button("OK") { updater.showsSheet = false }
            .buttonStyle(NonnaButtonStyle())
            .keyboardShortcut(.defaultAction)
    }

    private func header(_ title: String, _ detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 22, weight: .regular, design: .serif))
            if let detail {
                Text(detail)
                    .font(.system(size: 12))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func buttons<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack { content() }
    }

    private static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

/// Settings card: current version, a check button, and the automatic-check switch.
struct UpdateSettingsCard: View {
    @Bindable var updater = Updater.shared
    @AppStorage(Updater.autoCheckKey) private var automatic = true
    @AppStorage(Updater.autoInstallKey) private var installs = false

    var body: some View {
        SettingsCard(title: "Updates", icon: "arrow.down.circle") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("You're on version \(updater.currentVersion)")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Updating keeps all your sessions, tasks and settings.")
                        .font(.system(size: 10))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
                Spacer()
                Button("What's new") { updater.showsWhatsNew = true }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                Button(updater.available == nil ? "Update Pomofocus" : "Update now") {
                    if updater.available != nil { updater.installAvailable() } else { Task { await updater.check(userInitiated: true) } }
                }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                    .disabled(updater.phase == .checking)
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check automatically")
                        .font(.system(size: 12, weight: .medium))
                    Text("Asks GitHub for the newest version number once a day")
                        .font(.system(size: 10))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
                Spacer()
                Toggle("Check automatically", isOn: $automatic)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Install updates automatically")
                        .font(.system(size: 12, weight: .medium))
                    Text("Closes and reopens Pomofocus when no block, break or group session is going and you're away from the Mac")
                        .font(.system(size: 10))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("Install updates automatically", isOn: $installs)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            .disabled(!automatic)
            .opacity(automatic ? 1 : 0.5)
            DisclosureGroup("Sound credits") {
                Text(AmbientSound.credits)
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.top, 4)
            }
            .font(.system(size: 11))
        }
    }
}


/// "Pomofocus 0.22.2 is ready", across the top of Settings, with Update now.
struct UpdateBanner: View {
    @Bindable var updater = Updater.shared

    var body: some View {
        if let release = updater.available {
            HStack(spacing: 14) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(NonnaTheme.terracotta)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pomofocus \(release.version) is ready")
                        .font(.system(size: 14, weight: .semibold))
                    Text(Self.summary(release.notes))
                        .font(.system(size: 12))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                Button("What's in it") {
                    updater.showsSheet = true
                    // Already on its way by itself: show how far it's got instead.
                    if updater.phase != .downloading, updater.phase != .installing { updater.phase = .available(release) }
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NonnaTheme.secondaryInk)
                Button("Update now") { updater.installAvailable() }
                    .buttonStyle(NonnaButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(NonnaTheme.raisedPaper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(NonnaTheme.terracotta.opacity(0.5), lineWidth: 1)
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    /// The first plain sentence of the release notes, without markdown.
    static func summary(_ notes: String) -> String {
        let plain = notes.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "#", with: "")
        let line = plain.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
        return line.isEmpty ? "Your sessions and settings are kept." : line
    }
}
