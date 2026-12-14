import AppKit
import CryptoKit
import Foundation
import UserNotifications
import os

private let crewLog = Logger(subsystem: "org.pomodorononna.app", category: "Crew")

/// A cheer that just arrived, shown for a few seconds.
struct CrewCheer: Equatable {
    let name: String
    let at: Date
}

/// Your crew's live line: keeps the code, talks to the relay while the app is open, and
/// remembers each friend's last status so the list isn't empty when they're away.
/// Sends only when your timer changes, plus a status every ten minutes.
@MainActor
@Observable
final class CrewLink {
    static let shared = CrewLink()

    @ObservationIgnored weak var model: AppModel?

    private(set) var code: String?
    private(set) var members: [CrewMember] = []
    private(set) var connected = false
    private(set) var problem: String?
    private(set) var incomingCheer: CrewCheer?
    /// A friend asking you to join their study session.
    private(set) var invite: CrewInvite?
    private(set) var lastCheered: [UUID: Date] = [:]
    /// A code from a crew link, waiting for a click on Join.
    private(set) var pendingCode: String?

    @ObservationIgnored let me: UUID
    @ObservationIgnored private var relay: RelayConnection?
    @ObservationIgnored private var key: SymmetricKey?
    @ObservationIgnored private var heartbeat: Timer?
    @ObservationIgnored private var keepAlive: Timer?
    @ObservationIgnored private var lastSent: CrewStatus?
    @ObservationIgnored private var statusTask: Task<Void, Never>?
    @ObservationIgnored private var cheerTask: Task<Void, Never>?
    @ObservationIgnored private var observing = false

    private static let codeKey = "crewCode"
    private static let idKey = "crewMemberID"
    private static let rosterKey = "crewRoster"
    static let heartbeatSeconds: TimeInterval = 10 * 60

    var isInCrew: Bool { code != nil }

    init() {
        let defaults = UserDefaults.standard
        if let saved = defaults.string(forKey: Self.idKey).flatMap(UUID.init(uuidString:)) {
            me = saved
        } else {
            me = UUID()
            defaults.set(me.uuidString, forKey: Self.idKey)
        }
        code = defaults.string(forKey: Self.codeKey).flatMap(GroupCode.normalize)
        if let data = defaults.data(forKey: Self.rosterKey),
           let saved = try? JSONDecoder().decode([CrewMember].self, from: data) {
            members = saved.map { var member = $0; member.online = false; return member }
        }
    }

    /// The name shown to friends: your first name from Settings, or "A friend".
    var myName: String {
        let name = (UserDefaults.standard.string(forKey: "displayName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "A friend" : String(name.prefix(CrewRoster.maximumName))
    }

    static func joinLink(for code: String) -> String {
        "https://cryptochefa.github.io/pomofocus-mac/join/#crew-\(code)"
    }

    // MARK: Joining and leaving

    /// Opens the line if you're in a crew. Called once the app's data has loaded.
    func start() {
        observeSystem()
        guard let code, relay == nil else { return }
        problem = nil
        Task {
            let keys = await Task.detached { GroupCode.keys(for: code, purpose: .crew) }.value
            guard self.code == code, self.relay == nil else { return }
            self.key = keys.key
            let relay = RelayConnection(room: keys.room) { [weak self] event in self?.relayEvent(event) }
            self.relay = relay
            relay.start()
        }
    }

    func create() {
        setCode(GroupCode.generate())
    }

    /// Joins with a typed or linked code. False if it isn't a code.
    @discardableResult
    func join(_ typed: String) -> Bool {
        guard let code = GroupCode.normalize(typed) else { return false }
        if code == self.code { pendingCode = nil; return true }
        if isInCrew { leave() }
        setCode(code)
        return true
    }

    func leave() {
        let closing = relay
        if connected, let closing, let sealed = sealed(.bye) {
            closing.send(sealed) { closing.stop() }
        } else {
            closing?.stop()
        }
        relay = nil
        key = nil
        stopTimers()
        connected = false
        code = nil
        members = []
        lastCheered = [:]
        invite = nil
        problem = nil
        UserDefaults.standard.removeObject(forKey: Self.codeKey)
        UserDefaults.standard.removeObject(forKey: Self.rosterKey)
    }

    func openJoinLink(_ url: URL) {
        guard let code = GroupCode.normalize(url.lastPathComponent) else { return }
        pendingCode = code == self.code ? nil : code
    }

    func dismissPendingCode() { pendingCode = nil }

    private func setCode(_ new: String) {
        code = new
        pendingCode = nil
        UserDefaults.standard.set(new, forKey: Self.codeKey)
        members = []
        persistRoster()
        start()
    }

    // MARK: Cheers

    func canCheer(_ member: CrewMember) -> Bool {
        connected && member.online && CrewRoster.canCheer(lastCheer: lastCheered[member.id], now: Date())
    }

    func cheer(_ member: CrewMember) {
        guard canCheer(member) else { return }
        lastCheered[member.id] = Date()
        send(.cheer, to: member.id)
    }

    func dismissCheer() { incomingCheer = nil }

    // MARK: Studying together

    /// Asks the whole crew to join the session you just started.
    func inviteCrew() {
        guard let code = StudyGroup.shared.sessionCode ?? StudyGroup.shared.onlineCode else { return }
        send(.invite, code: code)
    }

    func acceptInvite() {
        guard let invite else { return }
        self.invite = nil
        StudyGroup.shared.joinOnline(code: invite.code)
    }

    func dismissInvite() { invite = nil }

    /// Joins the session a friend is in.
    func joinSession(of member: CrewMember) {
        guard let code = CrewRoster.joinableSession(member, mySession: StudyGroup.shared.sessionCode, now: Date()) else { return }
        if invite?.code == code { invite = nil }
        StudyGroup.shared.joinOnline(code: code)
    }

    private func refreshInvite() {
        guard let open = invite else { return }
        if !CrewRoster.inviteIsOpen(open, members: members, mySession: StudyGroup.shared.sessionCode, now: Date()) { invite = nil }
    }

    // MARK: Your status

    /// Called when your timer starts, pauses, finishes or moves to a break, and when you
    /// join or leave a study session.
    func timerChanged() {
        refreshInvite()
        guard connected else { return }
        statusTask?.cancel()
        statusTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let now = myStatus() else { return }
            if let lastSent, lastSent.kind == now.kind, Self.sameEnd(lastSent.endsAt, now.endsAt),
               lastSent.groupCode == now.groupCode { return }
            send(.status)
        }
    }

    private static func sameEnd(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): abs(a.timeIntervalSince(b)) < 5
        default: false
        }
    }

    var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Calendar.current.startOfDay(for: Date())
    }

    func myStatus() -> CrewStatus? {
        guard let model else { return nil }
        let now = Date()
        let start = weekStart
        let finished = model.data.sessions.filter { $0.startedAt >= start }.reduce(0) { $0 + $1.focusedSeconds }
        let counting = model.phase == .focus && model.status != .idle && !model.isBreathing
        let week = finished + (counting ? model.elapsedSeconds : 0)
        let kind: CrewStatus.Kind
        var ends: Date?
        switch model.status {
        case .idle: kind = .idle
        case .paused: kind = model.phase == .focus ? .paused : .onBreak
        case .running, .overtime:
            kind = model.phase == .focus ? .focusing : .onBreak
            if model.status == .running { ends = now.addingTimeInterval(TimeInterval(model.remainingSeconds)) }
        }
        let session = StudyGroup.shared.sessionCode
        let rank = model.settings.showsRanks ? model.rankStanding.rank?.index : nil
        let look = rank == nil ? nil : model.emblemLook?.id
        if model.isBreathing { return CrewStatus(kind: .idle, endsAt: nil, weekSeconds: week, weekStart: start, groupCode: session, rank: rank, look: look) }
        return CrewStatus(kind: kind, endsAt: ends, weekSeconds: week, weekStart: start, groupCode: session, rank: rank, look: look)
    }

    /// You, as your friends see you, for the list.
    var meAsMember: CrewMember? {
        guard let status = myStatus() else { return nil }
        return CrewMember(id: me, name: myName, status: status, lastHeard: Date(), online: true)
    }

    // MARK: The line

    private func relayEvent(_ event: RelayConnection.Event) {
        switch event {
        case .connected:
            connected = true
            problem = nil
            send(.hello)
            startTimers()
        case let .message(data):
            received(data)
        case .dropped:
            connected = false
        case .full:
            connected = false
            relay = nil
            stopTimers()
            problem = "Your crew already has 8 people online. Try again in a while."
        }
    }

    private func received(_ data: Data) {
        guard let key, let plain = try? GroupCode.open(data, with: key),
              let message = try? JSONDecoder().decode(CrewMessage.self, from: plain) else { return }
        members = CrewRoster.apply(message, to: members, me: me, now: Date())
        persistRoster()
        refreshInvite()
        switch message.kind {
        case .hello:
            send(.status)
        case .cheer where message.to == me:
            let name = members.first { $0.id == message.from }?.name ?? "A friend"
            showCheer(from: name)
        case .invite:
            guard message.from != me, let code = message.code, code != StudyGroup.shared.sessionCode else { return }
            let name = members.first { $0.id == message.from }?.name ?? "A friend"
            showInvite(CrewInvite(from: message.from, name: name, code: code, at: Date()))
        default:
            break
        }
    }

    private func showCheer(from name: String) {
        incomingCheer = CrewCheer(name: name, at: Date())
        cheerTask?.cancel()
        cheerTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            incomingCheer = nil
        }
        if !NSApp.isActive {
            let content = UNMutableNotificationContent()
            content.title = "\(name) cheered you on"
            content.body = "From your crew in Pomofocus."
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    private func showInvite(_ new: CrewInvite) {
        invite = new
        if !NSApp.isActive {
            let content = UNMutableNotificationContent()
            content.title = "\(new.name) wants to study together"
            content.body = "Open Pomofocus to join their session."
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "crew.invite.\(new.code)", content: content, trigger: nil))
        }
    }

    private func sealed(_ kind: CrewMessage.Kind, to: UUID? = nil, code: String? = nil) -> Data? {
        guard let key else { return nil }
        let message = CrewMessage(kind: kind, from: me, name: myName, status: myStatus(), to: to, code: code)
        guard let plain = try? JSONEncoder().encode(message) else { return nil }
        return try? GroupCode.seal(plain, with: key)
    }

    private func send(_ kind: CrewMessage.Kind, to: UUID? = nil, code: String? = nil) {
        guard connected, let relay, let data = sealed(kind, to: to, code: code) else { return }
        if kind != .cheer { lastSent = myStatus() }
        relay.send(data)
    }

    private func persistRoster() {
        if let data = try? JSONEncoder().encode(members) {
            UserDefaults.standard.set(data, forKey: Self.rosterKey)
        }
    }

    private func startTimers() {
        stopTimers()
        let beat = Timer(timeInterval: Self.heartbeatSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.members = CrewRoster.expire(self.members, now: Date())
                self.send(.status)
            }
        }
        beat.tolerance = 60
        RunLoop.main.add(beat, forMode: .common)
        heartbeat = beat
        let alive = Timer(timeInterval: 50, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.relay?.ping() }
        }
        alive.tolerance = 10
        RunLoop.main.add(alive, forMode: .common)
        keepAlive = alive
    }

    private func stopTimers() {
        heartbeat?.invalidate()
        heartbeat = nil
        keepAlive?.invalidate()
        keepAlive = nil
    }

    /// Says bye before the Mac sleeps or the app quits, and comes back after waking.
    private func observeSystem() {
        guard !observing else { return }
        observing = true
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.start() }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
        }
    }

    private func pause() {
        let closing = relay
        if connected, let closing, let data = sealed(.bye) {
            closing.send(data) { closing.stop() }
        } else {
            closing?.stop()
        }
        relay = nil
        connected = false
        stopTimers()
        members = members.map { var member = $0; member.online = false; return member }
    }
}
