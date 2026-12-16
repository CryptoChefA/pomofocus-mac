import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

let now = Date(timeIntervalSince1970: 1_790_000_000)
func host(_ block: String?, _ phase: TimerPhase = .focus, _ state: GroupTimer.State = .running,
          planned: Int = 1500, elapsed: Double = 300, sentAgo: Double = 1) -> GroupTimer {
    GroupTimer(blockID: block, phase: phase, state: state, planned: planned, elapsed: elapsed,
               sentAt: now.addingTimeInterval(-sentAgo), hostName: "Sam", members: ["Sam", "Alex"])
}
func local(_ block: String?, _ phase: TimerPhase = .focus, _ state: GroupTimer.State = .running,
           planned: Int = 1500, elapsed: Double = 301) -> GroupSync.Local {
    GroupSync.Local(followingBlock: block, phase: phase, state: state, planned: planned, elapsed: elapsed)
}

// Joining mid-block starts the host's block partway through, counting the message's travel.
check(GroupSync.action(local: local(nil, .focus, .idle, elapsed: 0), host: host("b1"), now: now)
      == .start(blockID: "b1", phase: .focus, planned: 1500, elapsed: 301, paused: false),
      "a friend joining mid-block starts at the host's point")
// In step: nothing to do.
check(GroupSync.action(local: local("b1"), host: host("b1"), now: now) == .none, "in step within tolerance")
// Drifted by more than two seconds: line up.
check(GroupSync.action(local: local("b1", elapsed: 290), host: host("b1"), now: now) == .align(planned: 1500, elapsed: 301),
      "drift is corrected")
// The host pauses, then resumes.
check(GroupSync.action(local: local("b1"), host: host("b1", .focus, .paused, elapsed: 301, sentAgo: 30), now: now) == .pause,
      "pausing follows the host")
check(GroupSync.action(local: local("b1", .focus, .paused), host: host("b1"), now: now) == .resume(elapsed: 301),
      "resuming follows the host")
// The host moves to a break: a new block, so the friend's focus block finishes and the break starts.
check(GroupSync.action(local: local("b1"), host: host("b2", .shortBreak, elapsed: 2, sentAgo: 0), now: now)
      == .start(blockID: "b2", phase: .shortBreak, planned: 1500, elapsed: 2, paused: false),
      "breaks start together")
// The host's block ends and nothing is running: stop and wait on the host's next phase.
check(GroupSync.action(local: local("b2", .shortBreak), host: host(nil, .focus, .idle, elapsed: 0), now: now) == .stop(nextPhase: .focus),
      "when the host stops, the friend stops")
check(GroupSync.action(local: local(nil, .focus, .idle, elapsed: 0), host: host(nil, .shortBreak, .idle, elapsed: 0), now: now) == .select(.shortBreak),
      "idle friends follow the host's tab")
// A paused host block isn't counted on while it waits.
check(host("b1", .focus, .paused, elapsed: 100, sentAgo: 60).elapsed(at: now) == 100, "paused time doesn't count")
// Breathing together: the host's opening breaths start the friend's, in step.
var breathing = host(nil, .focus, .idle, elapsed: 0); breathing.breathingLeft = 24
check(GroupSync.action(local: local(nil, .focus, .idle, elapsed: 0), host: breathing, now: now)
      == .breathe(phase: .focus, remaining: 24), "a host's breaths start the friend's")
var inStep = local(nil, .focus, .idle, elapsed: 0); inStep.breathingLeft = 23.6
check(GroupSync.action(local: inStep, host: breathing, now: now) == .none, "breaths within a second are in step")
inStep.breathingLeft = 21
check(GroupSync.action(local: inStep, host: breathing, now: now) == .breathe(phase: .focus, remaining: 24), "drifting breaths line up")
var lastSecond = breathing; lastSecond.breathingLeft = 0.4
check(GroupSync.action(local: local(nil, .focus, .idle, elapsed: 0), host: lastSecond, now: now) == .none,
      "no breaths started in the last second")
inStep.breathingLeft = 0.6
check(GroupSync.action(local: inStep, host: lastSecond, now: now) == .none, "the last breath isn't cut short")
check(GroupSync.action(local: inStep, host: host(nil, .focus, .idle, elapsed: 0), now: now) == .stopBreathing,
      "the host cancelling the breaths cancels the friend's")
// Older hosts don't send breaths; their messages still read.
let old = #"{"blockID":null,"phase":"focus","state":"idle","planned":1500,"elapsed":0,"sentAt":0,"hostName":"Sam","members":["Sam"]}"#
check((try? JSONDecoder().decode(GroupTimer.self, from: Data(old.utf8)))?.breathingLeft == nil, "messages without breaths still decode")

// Messages survive the trip.
let message = GroupMessage(kind: .timer, name: nil, timer: host("b1"))
let decoded = try! JSONDecoder().decode(GroupMessage.self, from: JSONEncoder().encode(message))
check(decoded.timer == message.timer && decoded.kind == .timer, "messages encode and decode")

let ended = try! JSONDecoder().decode(GroupMessage.self, from: JSONEncoder().encode(GroupMessage(kind: .ended)))
check(ended.kind == .ended && ended.timer == nil, "the session-ended message encodes and decodes")

// Online messages carry who sent them.
let envelope = OnlineEnvelope(from: "abc", message: GroupMessage(kind: .bye))
let openedEnvelope = try! JSONDecoder().decode(OnlineEnvelope.self, from: JSONEncoder().encode(envelope))
check(openedEnvelope.from == "abc" && openedEnvelope.message.kind == .bye, "online envelopes encode and decode")

// The shared goal.
check(GroupGoal.step(0, up: true) == 60 && GroupGoal.step(60, up: false) == 0, "the goal steps from off to an hour and back")
check(GroupGoal.step(600, up: true) == 600 && GroupGoal.step(0, up: false) == 0, "the goal stops at its ends")
check(GroupGoal.step(90, up: true) == 120 && GroupGoal.step(90, up: false) == 60, "an odd goal steps to its neighbours")
check(GroupGoal.label(seconds: 4800) == "1h 20m" && GroupGoal.label(seconds: 2700) == "45m" && GroupGoal.label(seconds: 14400) == "4h", "goal times read plainly")
check(GroupGoal.progress(focus: 3600, goalMinutes: 240) == 0.25, "an hour of a 4 hour goal is a quarter")
check(GroupGoal.progress(focus: 99999, goalMinutes: 60) == 1 && GroupGoal.progress(focus: 10, goalMinutes: 0) == 0, "progress stays between 0 and 1")

let joined = Date(timeIntervalSince1970: 10_000)
let later = joined.addingTimeInterval(3600)
func span(_ from: TimeInterval, _ to: TimeInterval?) -> ActivityInterval {
    ActivityInterval(startedAt: joined.addingTimeInterval(from), endedAt: to.map { joined.addingTimeInterval($0) })
}
func goalFocus(_ blocks: GroupGoal.Block...) -> Int { GroupGoal.focusSeconds(since: joined, blocks: blocks) }
check(goalFocus(.init(endedAt: joined.addingTimeInterval(-60), focused: 1500),
                .init(endedAt: joined.addingTimeInterval(600), focused: 1500),
                .init(endedAt: joined.addingTimeInterval(2400), focused: 1500)) == 600 + 1500,
      "only focus after joining counts, for blocks saved without their stretches")
check(goalFocus(.init(endedAt: joined.addingTimeInterval(120), focused: 900, intervals: [span(-780, nil)])) == 120,
      "joining a block partway counts from the moment you joined")
check(goalFocus(.init(endedAt: later, focused: 300, intervals: [span(3300, nil)])) == 300, "a block started in the group counts in full")
check(goalFocus(.init(endedAt: later, focused: 1260, intervals: [span(-1500, -240)])) == 0,
      "a block paused before joining adds nothing while it stays paused")
check(goalFocus(.init(endedAt: later, focused: 1560, intervals: [span(-1500, -240), span(3000, 3300)])) == 300,
      "only the part after resuming in the group counts")

// Friends' focus. Going quiet and coming back used to add a friend's whole total again.
var tally = GroupTally()
for _ in 0..<10 { tally.report(1260, from: "theo") }
check(tally.total == 1260, "a friend who drops out ten times counts once")
tally.report(1500, from: "theo")
tally.report(600, from: "hana")
tally.report(nil, from: "hana")
check(tally.total == 2100, "a newer total replaces the last, and a hello without one changes nothing")
tally.leave("hana")
check(tally.total == 2100, "a friend who leaves keeps their focus in the goal")
tally.report(60, from: "hana")
check(tally.total == 2160, "and counts from zero when they come back")

let withGoal = GroupMessage(kind: .hello, name: "Theo", timer: nil, focus: 420)
check((try! JSONDecoder().decode(GroupMessage.self, from: JSONEncoder().encode(withGoal))).focus == 420, "hello carries focus")
check((try? JSONDecoder().decode(GroupTimer.self, from: Data(old.utf8)))?.goalMinutes == nil, "older hosts send no goal")

print("Group checks passed")
