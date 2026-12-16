import CryptoKit
import Foundation
@preconcurrency import MultipeerConnectivity
import os

/// Group events, in Console under org.pomodorononna.app. Names stay private.
private let groupLog = Logger(subsystem: "org.pomodorononna.app", category: "StudyGroup")

/// Studying together with friends in the same room, or anywhere online. One Mac hosts a
/// group; friends join it, and their timers follow the host's: the same block, breaks at the
/// same moment.
///
/// Online groups go through Pomofocus's relay (see `RelayConnection`) instead, found by a
/// code. Every message is sealed with a key made from the code before it leaves the Mac, so
/// the relay passes along only what it can't read (see `GroupCode`).
///
/// It uses Apple's Multipeer Connectivity, which finds Macs nearby over Bluetooth and
/// peer-to-peer Wi-Fi, the way AirDrop does, so it needs no internet, account or server and
/// works on library Wi-Fi that keeps devices apart. The connection is encrypted. Only the
/// timer is shared (see `GroupTimer`), with a first name if you give one; tasks, notes and
/// history never leave this Mac.
@MainActor
@Observable
final class StudyGroup: NSObject {
    static let shared = StudyGroup()

    enum Role: Equatable {
        case none
        case hosting
        case joining(String)
        case following(host: String)
    }

    struct NearbyGroup: Identifiable, Equatable {
        let peer: MCPeerID
        let hostName: String
        var id: MCPeerID { peer }
    }

    private(set) var role: Role = .none {
        // The crew sees which session you're in, so they can join it.
        didSet { if role != oldValue { CrewLink.shared.timerChanged() } }
    }
    /// Groups found nearby while looking.
    private(set) var nearby: [NearbyGroup] = []
    /// First names of everyone in the group, host first.
    private(set) var members: [String] = []
    private(set) var lastProblem: String?
    /// While following: the host's timer as last heard, and when, for the sheet.
    private(set) var hostTimer: GroupTimer?
    private(set) var lastHeard: Date?

    var isInGroup: Bool { role != .none }
    /// Everyone in the group but you, for History.
    var friends: [String] {
        guard role == .hosting || isFollowing else { return [] }
        var others = members
        if let mine = others.firstIndex(of: myName) { others.remove(at: mine) }
        return others
    }
    var isFollowing: Bool { if case .following = role { return true } else { return false } }

    /// Up to eight Macs can share a session; Multipeer Connectivity's own limit.
    static let maximumMembers = 8
    private static let serviceType = "pomofocus-grp"

    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var me: MCPeerID?
    @ObservationIgnored private var session: MCSession?
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?
    @ObservationIgnored private var heartbeat: Timer?
    @ObservationIgnored private var hostPeer: MCPeerID?
    /// The host block this Mac is following.
    @ObservationIgnored private var followingBlock: String?
    @ObservationIgnored private var names: [MCPeerID: String] = [:]
    @ObservationIgnored private var lastSent: GroupTimer?

    /// The group's shared goal in minutes (0 is none): the host's pick, or what the host sent.
    private(set) var goalMinutes = 0 { didSet { checkGoal() } }
    /// Seconds of focus the group has done toward the goal, everyone's added together.
    private(set) var groupFocusSeconds = 0 { didSet { checkGoal() } }
    /// The goal already celebrated in this group, so reaching it gives Team Goal once.
    @ObservationIgnored private var celebratedGoal = 0
    var goalReached: Bool { goalMinutes > 0 && groupFocusSeconds >= goalMinutes * 60 }

    /// Team Goal, for everyone who put focus toward the goal.
    private func checkGoal() {
        guard goalReached, celebratedGoal != goalMinutes, let joinedAt, let model,
              model.focusSeconds(since: joinedAt) > 0 else { return }
        celebratedGoal = goalMinutes
        model.recordTeamGoal()
    }
    /// A code from a join link, waiting for a click on Join.
    private(set) var pendingCode: String?
    /// When this Mac joined or started the group: focus counts toward the goal from here.
    @ObservationIgnored private var joinedAt: Date?
    /// Friends' focus since they joined, the ones who have left included.
    @ObservationIgnored private var tally = GroupTally()
    /// Nearby friends who have said hello.
    @ObservationIgnored private var greeted: Set<MCPeerID> = []

    /// Tells two nearby friends with the same first name apart.
    private static func tallyID(_ peer: MCPeerID) -> String { "\(peer.displayName)#\(peer.hash)" }
    private static let goalKey = "groupGoalMinutes"

    /// While in an online group: its code, shown so it can be passed on to friends.
    private(set) var onlineCode: String?
    var isOnline: Bool { onlineCode != nil }
    /// The online session you lead or follow, for your crew to join. Nil while joining or offline.
    var sessionCode: String? { role == .hosting || isFollowing ? onlineCode : nil }
    /// Friends in your group whose Pomofocus is too old to send its version, so the group's
    /// awards may not reach them. Shown to the host.
    private(set) var olderFriends: Set<String> = []
    static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
    @ObservationIgnored private var relay: RelayConnection?
    @ObservationIgnored private var groupKey: SymmetricKey?
    @ObservationIgnored private var myOnlineID = ""
    @ObservationIgnored private var hostOnlineID: String?
    /// Friends in an online group the host has heard from, by id: name and when last heard.
    @ObservationIgnored private var onlineFriends: [String: (name: String, heard: Date)] = [:]
    @ObservationIgnored private var joinDeadline: Timer?

    /// The name shown to others: your first name from Settings, or "A friend".
    private var myName: String {
        let name = (UserDefaults.standard.string(forKey: "displayName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "A friend" : String(name.prefix(30))
    }

    /// Multipeer Connectivity only connects a join when the browser that sent the invitation
    /// and the session share one peer ID, so both always use `me`.
    private func makeSession(peer: MCPeerID) -> MCSession {
        me = peer
        let session = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session
        return session
    }

    // MARK: Hosting

    func startHosting() {
        leave()
        let session = makeSession(peer: MCPeerID(displayName: myName))
        let advertiser = MCNearbyServiceAdvertiser(peer: session.myPeerID, discoveryInfo: ["host": myName],
                                                   serviceType: Self.serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser
        role = .hosting
        members = [myName]
        lastProblem = nil
        beginGroup(hosting: true)
        // A heartbeat keeps everyone in step even if a message goes missing.
        let beat = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.broadcast(force: true) }
        }
        RunLoop.main.add(beat, forMode: .common)
        heartbeat = beat
        // Until someone joins, keep an eye out for friends' groups, in case two of you started one.
        startLooking()
    }

    /// Tells the group straight away when the host's timer changes, rather than at the next beat.
    func hostTimerChanged() {
        guard role == .hosting else { return }
        broadcast(force: false)
    }

    /// The host pressed End session: friends end their sitting too, celebration included.
    /// Sent before the host's own timer stops, so it arrives first.
    func hostEndedSession() {
        guard role == .hosting else { return }
        if isOnline {
            if members.count > 1 { sendOnline(GroupMessage(kind: .ended)) }
            return
        }
        guard let session, !session.connectedPeers.isEmpty else { return }
        send(GroupMessage(kind: .ended), to: session.connectedPeers, reliable: true)
    }

    private func broadcast(force: Bool) {
        guard role == .hosting, let model else { return }
        if let joinedAt {
            let total = model.focusSeconds(since: joinedAt) + tally.total
            if total != groupFocusSeconds { groupFocusSeconds = total }
        }
        if isOnline {
            guard members.count > 1 else { return }
        } else {
            guard let session, !session.connectedPeers.isEmpty else { return }
        }
        var timer = model.groupTimer(hostName: myName, members: members)
        timer.goalMinutes = goalMinutes
        timer.groupFocus = groupFocusSeconds
        if !force, let lastSent, lastSent.goalMinutes == timer.goalMinutes, lastSent.blockID == timer.blockID, lastSent.state == timer.state,
           lastSent.phase == timer.phase, lastSent.planned == timer.planned,
           (lastSent.breathingLeft == nil) == (timer.breathingLeft == nil) { return }
        lastSent = timer
        let message = GroupMessage(kind: .timer, timer: timer)
        if isOnline {
            sendOnline(message)
        } else if let session {
            send(message, to: session.connectedPeers, reliable: true)
        }
    }

    // MARK: Joining

    /// Looks for groups nearby, for the Study together sheet.
    func startLooking() {
        guard browser == nil, !isOnline, role == .none || (role == .hosting && members.count <= 1) else { return }
        // Hosting looks with the group's own peer ID; otherwise start fresh with today's name.
        let peer = role == .hosting ? (me ?? MCPeerID(displayName: myName)) : MCPeerID(displayName: myName)
        me = peer
        let browser = MCNearbyServiceBrowser(peer: peer, serviceType: Self.serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser
    }

    func stopLooking() {
        browser?.stopBrowsingForPeers()
        browser = nil
        nearby = []
    }

    func join(_ group: NearbyGroup) {
        guard let browser, let peer = me else { return }
        if role == .hosting {
            // Leaving your own empty group to join a friend's: close it but keep looking.
            heartbeat?.invalidate()
            heartbeat = nil
            advertiser?.stopAdvertisingPeer()
            advertiser = nil
            session?.disconnect()
            names = [:]
            lastSent = nil
        }
        let session = makeSession(peer: peer)
        hostPeer = group.peer
        role = .joining(group.hostName)
        lastProblem = nil
        beginGroup(hosting: false)
        browser.invitePeer(group.peer, to: session, withContext: nil, timeout: 15)
    }

    // MARK: Leaving

    /// Leaves the group, or ends it for everyone when hosting. Your own timer carries on.
    func leave() {
        if let relay {
            // Say goodbye before closing, so the group knows straight away.
            // Friends send their last focus with it, so none of it is lost from the goal.
            let focus = role == .hosting ? nil : joinedAt.map { model?.focusSeconds(since: $0) ?? 0 }
            if role != .none, let data = sealed(GroupMessage(kind: .bye, focus: focus)) {
                relay.send(data) { relay.stop() }
            } else {
                relay.stop()
            }
            self.relay = nil
        }
        joinDeadline?.invalidate()
        joinDeadline = nil
        joinedAt = nil
        tally = GroupTally()
        greeted = []
        goalMinutes = 0
        groupFocusSeconds = 0
        lastProblem = nil
        groupKey = nil
        onlineCode = nil
        hostOnlineID = nil
        onlineFriends = [:]
        heartbeat?.invalidate()
        heartbeat = nil
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        session?.disconnect()
        session = nil
        stopLooking()
        hostPeer = nil
        hostTimer = nil
        lastHeard = nil
        followingBlock = nil
        lastSent = nil
        names = [:]
        members = []
        olderFriends = []
        role = .none
    }

    // MARK: Messages

    private func send(_ message: GroupMessage, to peers: [MCPeerID], reliable: Bool) {
        guard let session, !peers.isEmpty, let data = try? JSONEncoder().encode(message) else { return }
        do {
            try session.send(data, toPeers: peers, with: reliable ? .reliable : .unreliable)
        } catch {
            groupLog.error("send \(message.kind.rawValue, privacy: .public) to \(peers.count) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    fileprivate func received(_ data: Data, from peer: MCPeerID) {
        let message: GroupMessage
        do {
            message = try JSONDecoder().decode(GroupMessage.self, from: data)
        } catch {
            groupLog.error("couldn't read a \(data.count) byte message: \(String(describing: error), privacy: .public)")
            return
        }
        if message.kind == .hello {
            guard role == .hosting else { return }
            // Friends say hello when they join, then now and then with their focus so far.
            let first = greeted.insert(peer).inserted
            names[peer] = message.name.map { String($0.prefix(30)) } ?? peer.displayName
            tally.report(message.focus, from: Self.tallyID(peer))
            noteVersion(of: names[peer] ?? peer.displayName, message.version)
            refreshMembers()
            if first { broadcast(force: true) }
            return
        }
        fromHost(message, isHost: peer == hostPeer)
    }

    /// A message the host sent (or claims to have), by either route.
    private func fromHost(_ message: GroupMessage, isHost: Bool) {
        switch message.kind {
        case .hello, .bye:
            return
        case .ended:
            guard isHost, let model else { return }
            groupLog.notice("host ended the session")
            followingBlock = nil
            model.endSession()
        case .timer:
            guard var timer = message.timer, isHost, let model else {
                groupLog.notice("ignored a timer message (from host: \(isHost, privacy: .public), model: \(self.model != nil, privacy: .public))")
                return
            }
            // Count from when it arrived, not the host's clock: two Macs' clocks can disagree
            // by more than a message takes to cross the room.
            let now = Date()
            timer.sentAt = now
            if case .joining = role { role = .following(host: timer.hostName) }
            members = timer.members
            let changed = hostTimer.map { $0.state != timer.state || $0.phase != timer.phase || $0.blockID != timer.blockID } ?? true
            hostTimer = timer
            lastHeard = now
            if goalMinutes != (timer.goalMinutes ?? 0) { goalMinutes = timer.goalMinutes ?? 0 }
            if groupFocusSeconds != (timer.groupFocus ?? 0) { groupFocusSeconds = timer.groupFocus ?? 0 }
            let local = model.groupLocal(following: followingBlock)
            let action = GroupSync.action(local: local, host: timer, now: now)
            if changed || action != .none {
                groupLog.notice("host \(timer.state.rawValue, privacy: .public) \(timer.phase.rawValue, privacy: .public) block \(timer.blockID ?? "-", privacy: .public) \(Int(timer.elapsed), privacy: .public)/\(timer.planned, privacy: .public)s; here \(local.state.rawValue, privacy: .public) \(local.phase.rawValue, privacy: .public) following \(local.followingBlock ?? "-", privacy: .public); action \(String(describing: action), privacy: .public)")
            }
            if case let .start(blockID, _, _, _, _) = action { followingBlock = blockID }
            if case .stop = action { followingBlock = nil }
            model.applyGroup(action)
        }
    }

    fileprivate func peer(_ peer: MCPeerID, changed state: MCSessionState) {
        groupLog.notice("peer \(state.rawValue, privacy: .public) (0 gone, 1 connecting, 2 connected) while \(String(describing: self.role).prefix(9), privacy: .public)")
        switch role {
        case .hosting:
            if state == .notConnected {
                names[peer] = nil
                // A nearby friend who drops out has left, and rejoins counting from zero.
                greeted.remove(peer)
                tally.leave(Self.tallyID(peer))
            }
            if state == .connected, names[peer] == nil { names[peer] = peer.displayName }
            if state == .connected { stopLooking() }
            refreshMembers()
            if state == .connected { broadcast(force: true) }
        case .joining, .following:
            guard peer == hostPeer else { return }
            if state == .connected {
                stopLooking()
                sendHello()
                if heartbeat == nil { startBeat(every: 15) }
            } else if state == .notConnected {
                // Out of range or the host ended it: keep the timer going on its own.
                lastProblem = isFollowing ? "Lost touch with the session. Your timer carries on." : "Couldn't join that session."
                let problem = lastProblem
                leave()
                lastProblem = problem
            }
        case .none:
            break
        }
    }

    private func refreshMembers() {
        let now: [String]
        if isOnline {
            now = [myName] + onlineFriends.values.map(\.name).sorted()
        } else {
            guard let session else { return }
            now = [myName] + session.connectedPeers.map { names[$0] ?? $0.displayName }.sorted()
        }
        if now != members { members = now }
        let stillHere = olderFriends.intersection(now)
        if stillHere != olderFriends { olderFriends = stillHere }
    }

    private func noteVersion(of name: String, _ version: String?) {
        if version == nil { olderFriends.insert(name) } else { olderFriends.remove(name) }
    }

    fileprivate func found(_ peer: MCPeerID, info: [String: String]?) {
        guard peer != me, !nearby.contains(where: { $0.peer == peer }) else { return }
        nearby.append(NearbyGroup(peer: peer, hostName: info?["host"] ?? peer.displayName))
    }

    fileprivate func lost(_ peer: MCPeerID) {
        nearby.removeAll { $0.peer == peer }
    }

    fileprivate func invited(by peer: MCPeerID, handler: @escaping (Bool, MCSession?) -> Void) {
        guard role == .hosting, let session, session.connectedPeers.count < Self.maximumMembers - 1 else {
            handler(false, nil)
            return
        }
        handler(true, session)
    }
}

// MARK: Online groups

extension StudyGroup {
    private static let reconnecting = "Connection dropped. Reconnecting…"

    /// Starts a group friends anywhere can join with its code.
    func startOnlineHosting() {
        leave()
        openRelay(code: GroupCode.generate())
        role = .hosting
        members = [myName]
        lastProblem = nil
        beginGroup(hosting: true)
        // Online, a slower beat is enough to keep friends in step, and lighter on the relay.
        startBeat(every: 4)
    }

    /// Joins a friend's online group by its code. False if the text can't be a code.
    @discardableResult
    func joinOnline(code typed: String) -> Bool {
        guard let code = GroupCode.normalize(typed) else {
            lastProblem = "A code is 8 letters and numbers, like K7QM-4XRP."
            return false
        }
        leave()
        pendingCode = nil
        openRelay(code: code)
        role = .joining("your friend")
        lastProblem = nil
        beginGroup(hosting: false)
        // Friends say hello now and then, so the host knows who's still there.
        startBeat(every: 15)
        let deadline = Timer(timeInterval: 20, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, case .joining = self.role else { return }
                self.leave()
                self.lastProblem = "No session is open with that code. Check it with your friend."
            }
        }
        RunLoop.main.add(deadline, forMode: .common)
        joinDeadline = deadline
        return true
    }

    private func startBeat(every seconds: TimeInterval) {
        let beat = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.onlineBeat() }
        }
        RunLoop.main.add(beat, forMode: .common)
        heartbeat = beat
    }

    private func openRelay(code: String) {
        let keys = GroupCode.keys(for: code)
        onlineCode = code
        groupKey = keys.key
        myOnlineID = UUID().uuidString
        hostOnlineID = nil
        onlineFriends = [:]
        let relay = RelayConnection(room: keys.room) { [weak self] event in self?.relayEvent(event) }
        self.relay = relay
        relay.start()
    }

    private func onlineBeat() {
        switch role {
        case .hosting:
            // Friends who haven't said hello in a while have gone quiet. Their focus stays in
            // the tally, and their next hello replaces it.
            let cutoff = Date().addingTimeInterval(-45)
            for (id, friend) in onlineFriends where friend.heard <= cutoff {
                onlineFriends[id] = nil
            }
            refreshMembers()
            broadcast(force: true)
        case .joining, .following:
            sendHello()
        case .none:
            break
        }
    }

    private func relayEvent(_ event: RelayConnection.Event) {
        switch event {
        case .connected:
            if lastProblem == Self.reconnecting { lastProblem = nil }
            if role != .hosting { sendHello() }
        case .dropped:
            if role != .none { lastProblem = Self.reconnecting }
        case .full:
            leave()
            lastProblem = "That session is full. It takes up to \(Self.maximumMembers) people."
        case let .message(data):
            guard let groupKey, let plain = try? GroupCode.open(data, with: groupKey),
                  let envelope = try? JSONDecoder().decode(OnlineEnvelope.self, from: plain) else {
                groupLog.error("couldn't open a \(data.count) byte online message")
                return
            }
            receivedOnline(envelope)
        }
    }

    private func receivedOnline(_ envelope: OnlineEnvelope) {
        let from = envelope.from
        guard from != myOnlineID else { return }
        let message = envelope.message
        switch message.kind {
        case .hello:
            guard role == .hosting else { return }
            let isNew = onlineFriends[from] == nil
            let name = String((message.name ?? "A friend").prefix(30))
            onlineFriends[from] = (name, Date())
            tally.report(message.focus, from: from)
            noteVersion(of: name, message.version)
            refreshMembers()
            if isNew { broadcast(force: true) }
        case .bye:
            if role == .hosting {
                // Rejoining online makes a new id, so this total is final.
                tally.report(message.focus, from: from)
                onlineFriends[from] = nil
                refreshMembers()
            } else if from == hostOnlineID {
                let host = hostTimer?.hostName ?? "The host"
                leave()
                lastProblem = "\(host) ended the session."
            }
        case .timer, .ended:
            guard role != .hosting else { return }
            // The first timer heard comes from the host: only the host sends one.
            if hostOnlineID == nil, message.kind == .timer {
                hostOnlineID = from
                joinDeadline?.invalidate()
                joinDeadline = nil
            }
            fromHost(message, isHost: from == hostOnlineID)
        }
    }

    /// Hello, with this Mac's focus since joining, to the host by whichever route.
    private func sendHello() {
        let focus = joinedAt.map { model?.focusSeconds(since: $0) ?? 0 }
        let hello = GroupMessage(kind: .hello, name: myName, focus: focus, version: Self.appVersion)
        if isOnline {
            sendOnline(hello)
        } else if let hostPeer {
            send(hello, to: [hostPeer], reliable: true)
        }
    }

    /// Focus counts toward the goal from now. A host starts with the goal they picked last.
    private func beginGroup(hosting: Bool) {
        joinedAt = Date()
        tally = GroupTally()
        greeted = []
        groupFocusSeconds = 0
        celebratedGoal = 0
        goalMinutes = hosting ? UserDefaults.standard.integer(forKey: Self.goalKey) : 0
    }

    /// The host picks the group's goal; everyone sees it at the next message.
    func setGoal(minutes: Int) {
        guard role == .hosting else { return }
        goalMinutes = max(0, minutes)
        UserDefaults.standard.set(goalMinutes, forKey: Self.goalKey)
        broadcast(force: true)
    }

    /// The link a host sends: a page on the Pomofocus site that opens the app. The code sits
    /// after the #, which browsers never send to the site.
    static func joinLink(for code: String) -> String {
        "https://cryptochefa.github.io/pomofocus-mac/join/#\(code)"
    }

    /// pomofocus://join/K7QM-4XRP, from a join link: waits in Study together for a click on Join.
    func openJoinLink(_ url: URL) {
        guard let code = GroupCode.normalize(url.lastPathComponent) else { return }
        pendingCode = code
        if isInGroup, onlineCode != code {
            lastProblem = "You opened a link to another session. Leave this one to join it."
        }
    }

    func dismissPendingCode() { pendingCode = nil }

    private func sealed(_ message: GroupMessage) -> Data? {
        guard let groupKey,
              let plain = try? JSONEncoder().encode(OnlineEnvelope(from: myOnlineID, message: message)) else { return nil }
        return try? GroupCode.seal(plain, with: groupKey)
    }

    private func sendOnline(_ message: GroupMessage) {
        guard let relay, let data = sealed(message) else { return }
        relay.send(data)
    }
}

// Multipeer Connectivity calls these on its own queues; each hops to the main actor.

extension StudyGroup: MCSessionDelegate {
    nonisolated func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        Task { @MainActor in self.peer(peerID, changed: state) }
    }

    nonisolated func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        Task { @MainActor in self.received(data, from: peerID) }
    }

    nonisolated func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    nonisolated func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    nonisolated func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

extension StudyGroup: MCNearbyServiceAdvertiserDelegate {
    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID,
                                withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        // Called once, on the main actor, to answer this one invitation.
        nonisolated(unsafe) let handler = invitationHandler
        Task { @MainActor in self.invited(by: peerID, handler: handler) }
    }

    nonisolated func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Task { @MainActor in
            self.leave()
            self.lastProblem = "Couldn't start the session. Allow Pomofocus in System Settings → Privacy & Security → Local Network."
        }
    }
}

extension StudyGroup: MCNearbyServiceBrowserDelegate {
    nonisolated func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        Task { @MainActor in self.found(peerID, info: info) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        Task { @MainActor in self.lost(peerID) }
    }

    nonisolated func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Task { @MainActor in
            self.lastProblem = "Couldn't look for groups. Allow Pomofocus in System Settings → Privacy & Security → Local Network."
        }
    }
}
