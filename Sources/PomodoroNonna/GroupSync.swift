import Foundation

/// The timer, as a study group's host shares it. Only what's needed to keep everyone's timer
/// in step: no tasks, notes, ratings or history ever go into it.
struct GroupTimer: Codable, Equatable, Sendable {
    enum State: String, Codable, Sendable {
        /// Nothing timing: before a block, between them, or in the breathing ritual.
        case idle
        case running
        case paused
    }

    /// Identifies the host's current block, so a new block is told apart from the same one.
    var blockID: String?
    var phase: TimerPhase
    var state: State
    /// The block's planned length, in seconds.
    var planned: Int
    /// Seconds of the block done when this was sent.
    var elapsed: Double
    var sentAt: Date
    var hostName: String
    /// First names of everyone in the group, host first.
    var members: [String]
    /// Seconds left in the host's opening breaths, while they breathe (`state` is then idle).
    /// Older versions leave it out, and ignore it.
    var breathingLeft: Double? = nil
    /// The group's shared goal in minutes of focus, everyone's added together; nil or 0 is none.
    /// Older versions leave both out.
    var goalMinutes: Int? = nil
    /// Seconds of focus the group has done toward it so far, everyone's added together.
    var groupFocus: Int? = nil

    /// The block's progress now, counting on from when it was sent while it runs.
    func elapsed(at now: Date) -> Double {
        state == .running ? elapsed + max(0, now.timeIntervalSince(sentAt)) : elapsed
    }
}

/// A message between Macs in a group.
struct GroupMessage: Codable, Sendable {
    /// `ended`: the host ended the sitting, so friends end theirs too and see its summary.
    /// A stopped timer alone looks the same as a block ending at the bell.
    /// `bye`: someone left an online group (the host leaving closes it). Online only.
    enum Kind: String, Codable, Sendable { case hello, timer, ended, bye }
    var kind: Kind
    /// With `hello`: the first name someone joins as.
    var name: String?
    var timer: GroupTimer?
    /// With `hello`: seconds this friend has focused since joining, for the shared goal.
    var focus: Int? = nil
    /// With `hello`: the friend's Pomofocus version. Versions before 0.26.2 leave it out.
    var version: String? = nil
}

/// A group's shared goal: minutes of focus, everyone's added together.
enum GroupGoal {
    /// What the host can pick, in minutes; 0 is no goal.
    static let choices = [0, 60, 120, 180, 240, 300, 360, 480, 600]

    /// The next choice up or down from `minutes`.
    static func step(_ minutes: Int, up: Bool) -> Int {
        if up { return choices.first { $0 > minutes } ?? choices.last! }
        return choices.last { $0 < minutes } ?? 0
    }

    /// 0 to 1.
    static func progress(focus seconds: Int, goalMinutes: Int) -> Double {
        guard goalMinutes > 0 else { return 0 }
        return min(1, max(0, Double(seconds) / Double(goalMinutes * 60)))
    }

    /// "1h 20m", "45m", "4h".
    static func label(seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest)m" }
        return rest == 0 ? "\(hours)h" : "\(hours)h \(rest)m"
    }

    /// A focus block, as far as the goal needs it.
    struct Block {
        /// When it ended, or now for the block on the timer.
        var endedAt: Date
        var focused: Int
        /// The stretches it was really running. Blocks saved by old versions have none.
        var intervals: [ActivityInterval]?
    }

    /// Seconds focused since joining a group. Only the running stretches after that moment
    /// count: a block paused before you joined adds nothing, however long it stays paused.
    static func focusSeconds(since joined: Date, blocks: [Block]) -> Int {
        blocks.reduce(0) { total, block in
            guard block.endedAt > joined else { return total }
            var after = block.endedAt.timeIntervalSince(joined)
            if let intervals = block.intervals, !intervals.isEmpty {
                after = intervals.reduce(0) { sum, interval in
                    let end = min(interval.endedAt ?? block.endedAt, block.endedAt)
                    return sum + max(0, end.timeIntervalSince(max(interval.startedAt, joined)))
                }
            }
            return total + max(0, min(block.focused, Int(after)))
        }
    }
}

/// Friends' focus toward the goal. Each friend reports their whole total since joining, so a
/// new report replaces the last one. Going quiet and coming back must never add it again.
struct GroupTally {
    private var latest: [String: Int] = [:]
    /// From friends who left, and would start again from zero if they rejoined.
    private var left = 0

    var total: Int { left + latest.values.reduce(0, +) }

    /// Nil, from a version that doesn't send its focus, changes nothing.
    mutating func report(_ focus: Int?, from friend: String) {
        if let focus { latest[friend] = max(0, focus) }
    }

    /// The friend left for good: keep what they did, and count a return as a fresh start.
    mutating func leave(_ friend: String) {
        left += latest.removeValue(forKey: friend) ?? 0
    }
}

/// A message in an online group, with who sent it. The relay passes every message to everyone
/// in the room, so this is how a Mac tells the host from a friend. `from` is made up fresh
/// each time someone joins, and says nothing about them.
struct OnlineEnvelope: Codable, Sendable {
    var from: String
    var message: GroupMessage
}

/// What a friend's Mac does to follow the host: a pure decision, so it can be checked on its
/// own. The Mac acting on it records its own blocks as usual.
enum GroupSync {
    /// The friend's own timer, as far as following goes.
    struct Local: Equatable {
        /// The host block this timer is following, if any.
        var followingBlock: String?
        var phase: TimerPhase
        /// Idle, running (overtime included) or paused.
        var state: GroupTimer.State
        var planned: Int
        var elapsed: Double
        /// Seconds left in this Mac's opening breaths, or 0.
        var breathingLeft: Double = 0
    }

    enum Action: Equatable {
        case none
        /// The host's block ended: finish this one, and wait on the host's next phase.
        case stop(nextPhase: TimerPhase)
        /// Nothing running here, but the host has moved to another phase.
        case select(TimerPhase)
        /// Start the host's block partway through (finishing this Mac's own block first, if
        /// one is running).
        case start(blockID: String, phase: TimerPhase, planned: Int, elapsed: Double, paused: Bool)
        case pause
        case resume(elapsed: Double)
        /// Same block, but drifted or changed length: line it up again.
        case align(planned: Int, elapsed: Double)
        /// The host is taking the opening breaths: breathe with them, in step.
        case breathe(phase: TimerPhase, remaining: Double)
        /// The host stopped the breaths without starting the block.
        case stopBreathing
    }

    /// Seconds two timers may differ before they're lined up again. Under it, the difference
    /// is the time a message takes; correcting it would make the clock jitter.
    static let tolerance: Double = 2
    /// Breaths are slower to forgive: a second apart and you'd be exhaling as a friend inhales.
    static let breathTolerance: Double = 1

    static func action(local: Local, host: GroupTimer, now: Date) -> Action {
        guard host.state != .idle, let block = host.blockID else {
            if let left = host.breathingLeft {
                if local.breathingLeft > 0 {
                    let inStep = abs(local.breathingLeft - left) <= breathTolerance && local.phase == host.phase
                    return inStep ? .none : .breathe(phase: host.phase, remaining: left)
                }
                // Too late to bother in the last second; the block starts right after.
                return left > 1 ? .breathe(phase: host.phase, remaining: left) : .none
            }
            if local.breathingLeft > 0 { return .stopBreathing }
            if local.state != .idle { return .stop(nextPhase: host.phase) }
            return local.phase == host.phase ? .none : .select(host.phase)
        }
        let hostElapsed = host.elapsed(at: now)
        if local.followingBlock != block || local.state == .idle || local.phase != host.phase {
            return .start(blockID: block, phase: host.phase, planned: host.planned, elapsed: hostElapsed,
                          paused: host.state == .paused)
        }
        if host.state == .paused, local.state == .running { return .pause }
        if host.state == .running, local.state == .paused { return .resume(elapsed: hostElapsed) }
        if abs(local.elapsed - hostElapsed) > tolerance || local.planned != host.planned {
            return .align(planned: host.planned, elapsed: hostElapsed)
        }
        return .none
    }
}
