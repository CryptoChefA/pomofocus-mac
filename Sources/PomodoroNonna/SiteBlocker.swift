import AppKit
import Foundation
import os

private let blockLog = Logger(subsystem: "org.pomodorononna.app", category: "SiteBlock")

/// Turns away blocked sites during a focus block. While a block is under way and a browser
/// is in front, it looks at the open tab once a second; a blocked site is replaced with a
/// page saying when the block ends. Nothing runs outside focus blocks or while another app
/// is in front. macOS asks once per browser before Pomofocus can see its tabs.
@MainActor
@Observable
final class SiteBlocker {
    static let shared = SiteBlocker()

    struct Browser: Sendable {
        let id: String
        let name: String
        /// Safari calls the tab "current tab"; Chrome and the browsers built on it, "active tab".
        let tabWord: String
    }

    static let browsers: [Browser] = [
        Browser(id: "com.apple.Safari", name: "Safari", tabWord: "current tab"),
        Browser(id: "com.apple.SafariTechnologyPreview", name: "Safari Technology Preview", tabWord: "current tab"),
        Browser(id: "com.google.Chrome", name: "Chrome", tabWord: "active tab"),
        Browser(id: "company.thebrowser.Browser", name: "Arc", tabWord: "active tab"),
        Browser(id: "com.brave.Browser", name: "Brave", tabWord: "active tab"),
        Browser(id: "com.microsoft.edgemac", name: "Edge", tabWord: "active tab"),
        Browser(id: "com.vivaldi.Vivaldi", name: "Vivaldi", tabWord: "active tab"),
        Browser(id: "org.chromium.Chromium", name: "Chromium", tabWord: "active tab"),
    ]

    private static let enabledKey = "blockSites"
    private static let sitesKey = "blockedSites"
    private static let strictKey = "blockStrict"

    var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: Self.enabledKey)
            refresh()
        }
    }
    private(set) var sites: [String]
    /// Strict: once a focus block starts, blocking can't be turned off and sites can't be
    /// removed until the block ends.
    var strict: Bool {
        didSet { UserDefaults.standard.set(strict, forKey: Self.strictKey) }
    }
    /// Browsers that said no to Pomofocus seeing their tabs.
    private(set) var refused: Set<String> = []
    /// Sites turned away during the current block.
    private(set) var turnedAway = 0

    private(set) var blockActive = false
    @ObservationIgnored private var watching: NSObjectProtocol?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var checking = false
    private let queue = DispatchQueue(label: "org.pomodorononna.siteblock", qos: .userInitiated)

    init() {
        let defaults = UserDefaults.standard
        enabled = defaults.bool(forKey: Self.enabledKey)
        strict = defaults.bool(forKey: Self.strictKey)
        sites = (defaults.stringArray(forKey: Self.sitesKey) ?? []).compactMap(SiteBlocking.normalize)
    }

    // MARK: The list

    /// Adds a site. False if it isn't one.
    @discardableResult
    func add(_ typed: String) -> Bool {
        guard let site = SiteBlocking.normalize(typed) else { return false }
        if !sites.contains(site) {
            sites.append(site)
            save()
        }
        return true
    }

    /// True while strict mode holds the list and switches until the block ends.
    var isLocked: Bool { strict && shouldWatch }

    func setEnabled(_ on: Bool) {
        guard on || !isLocked else { return }
        enabled = on
    }

    func setStrict(_ on: Bool) {
        guard on || !isLocked else { return }
        strict = on
    }

    func remove(_ site: String) {
        guard !isLocked else { return }
        sites.removeAll { $0 == site }
        save()
    }

    private func save() {
        UserDefaults.standard.set(sites, forKey: Self.sitesKey)
        refresh()
    }

    // MARK: Watching

    /// Called when the timer changes.
    func update(active: Bool) {
        if active && !blockActive { turnedAway = 0 }
        blockActive = active
        refresh()
    }

    private var shouldWatch: Bool { blockActive && enabled && !sites.isEmpty }

    private func refresh() {
        if shouldWatch {
            if watching == nil {
                watching = NSWorkspace.shared.notificationCenter.addObserver(
                    forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
                ) { [weak self] _ in
                    MainActor.assumeIsolated { self?.frontChanged() }
                }
            }
        } else if let watching {
            NSWorkspace.shared.notificationCenter.removeObserver(watching)
            self.watching = nil
        }
        frontChanged()
    }

    private var frontBrowser: Browser? {
        guard let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else { return nil }
        return Self.browsers.first { $0.id == id }
    }

    /// Looks at tabs only while a browser is in front.
    private func frontChanged() {
        if shouldWatch, frontBrowser != nil {
            guard timer == nil else { return }
            let tick = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            tick.tolerance = 0.25
            RunLoop.main.add(tick, forMode: .common)
            timer = tick
            check()
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    private func check() {
        guard !checking, shouldWatch, let browser = frontBrowser else { return }
        checking = true
        let sites = self.sites
        let model = AppModel.current
        let until: Date? = model.flatMap { $0.status == .running ? Date().addingTimeInterval(TimeInterval($0.remainingSeconds)) : nil }
        queue.async { [weak self] in
            let outcome = Self.turnAway(in: browser, sites: sites, until: until)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.checking = false
                    switch outcome {
                    case .fine:
                        self.refused.remove(browser.name)
                    case .turnedAway:
                        self.refused.remove(browser.name)
                        self.turnedAway += 1
                    case .refused:
                        self.refused.insert(browser.name)
                    }
                }
            }
        }
    }

    /// Asks each open browser once, so macOS shows its question now rather than mid-block.
    func askForAccess() {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        for browser in Self.browsers where running.contains(browser.id) {
            queue.async { [weak self] in
                let refused = Self.frontURL(in: browser) == .refused
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if refused { self?.refused.insert(browser.name) } else { self?.refused.remove(browser.name) }
                    }
                }
            }
        }
    }

    // MARK: Apple Events (on the blocker's own queue)

    enum Outcome: Sendable { case fine, turnedAway, refused }
    enum Read: Equatable, Sendable { case url(String), none, refused }

    nonisolated private static func frontURL(in browser: Browser) -> Read {
        let source = """
        tell application id "\(browser.id)"
            if (count of windows) is 0 then return ""
            return URL of \(browser.tabWord) of front window
        end tell
        """
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int ?? 0
            // -1743: the person said no in Privacy & Security → Automation.
            if code == -1743 { return .refused }
            blockLog.notice("couldn't read \(browser.name, privacy: .public)'s tab: \(code)")
            return .none
        }
        guard let url = result?.stringValue, !url.isEmpty else { return .none }
        return .url(url)
    }

    nonisolated private static func turnAway(in browser: Browser, sites: [String], until: Date?) -> Outcome {
        switch frontURL(in: browser) {
        case .refused:
            return .refused
        case .none:
            return .fine
        case let .url(string):
            guard let url = URL(string: string), !SiteBlocking.isBlockedPage(url),
                  let site = SiteBlocking.match(url, in: sites) else { return .fine }
            let page = SiteBlocking.blockedPage(site: site, until: until).absoluteString
            let source = """
            tell application id "\(browser.id)"
                set URL of \(browser.tabWord) of front window to "\(page)"
            end tell
            """
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error {
                blockLog.notice("couldn't turn away a tab in \(browser.name, privacy: .public): \(error[NSAppleScript.errorNumber] as? Int ?? 0)")
                return .fine
            }
            return .turnedAway
        }
    }
}
