import Foundation
@preconcurrency import MultipeerConnectivity
import os

/// Group events, in Console under org.pomodorononna.app. Names stay private.
private let groupLog = Logger(subsystem: "org.pomodorononna.app", category: "StudyGroup")

/// Studying together with friends in the same room. One Mac hosts a group; friends nearby
/// join it, and their timers follow the host's: the same block, breaks at the same moment.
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

    private(set) var role: Role = .none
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
        guard role == .hosting, let session, !session.connectedPeers.isEmpty else { return }
        send(GroupMessage(kind: .ended), to: session.connectedPeers, reliable: true)
    }

    private func broadcast(force: Bool) {
        guard role == .hosting, let session, let model, !session.connectedPeers.isEmpty else { return }
        let timer = model.groupTimer(hostName: myName, members: members)
        if !force, let lastSent, lastSent.blockID == timer.blockID, lastSent.state == timer.state,
           lastSent.phase == timer.phase, lastSent.planned == timer.planned,
           (lastSent.breathingLeft == nil) == (timer.breathingLeft == nil) { return }
        lastSent = timer
        send(GroupMessage(kind: .timer, timer: timer), to: session.connectedPeers, reliable: true)
    }

    // MARK: Joining

    /// Looks for groups nearby, for the Study together sheet.
    func startLooking() {
        guard browser == nil, role == .none || (role == .hosting && members.count <= 1) else { return }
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
        browser.invitePeer(group.peer, to: session, withContext: nil, timeout: 15)
    }

    // MARK: Leaving

    /// Leaves the group, or ends it for everyone when hosting. Your own timer carries on.
    func leave() {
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
        switch message.kind {
        case .hello:
            guard role == .hosting else { return }
            names[peer] = message.name.map { String($0.prefix(30)) } ?? peer.displayName
            refreshMembers()
            broadcast(force: true)
        case .ended:
            guard peer == hostPeer, let model else { return }
            groupLog.notice("host ended the session")
            followingBlock = nil
            model.endSession()
        case .timer:
            guard var timer = message.timer, peer == hostPeer, let model else {
                groupLog.notice("ignored a timer message (from host: \(peer == self.hostPeer, privacy: .public), model: \(self.model != nil, privacy: .public))")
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
            if state == .notConnected { names[peer] = nil }
            if state == .connected, names[peer] == nil { names[peer] = peer.displayName }
            if state == .connected { stopLooking() }
            refreshMembers()
            if state == .connected { broadcast(force: true) }
        case .joining, .following:
            guard peer == hostPeer else { return }
            if state == .connected {
                stopLooking()
                send(GroupMessage(kind: .hello, name: myName), to: [peer], reliable: true)
            } else if state == .notConnected {
                // Out of range or the host ended it: keep the timer going on its own.
                lastProblem = isFollowing ? "Lost touch with the group. Your timer carries on." : "Couldn't join that group."
                let problem = lastProblem
                leave()
                lastProblem = problem
            }
        case .none:
            break
        }
    }

    private func refreshMembers() {
        guard let session else { return }
        let others = session.connectedPeers.map { names[$0] ?? $0.displayName }.sorted()
        members = [myName] + others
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
            self.lastProblem = "Couldn't start the group. Allow Pomofocus in System Settings → Privacy & Security → Local Network."
            self.leave()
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
