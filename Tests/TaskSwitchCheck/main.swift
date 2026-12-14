import Foundation

// Switching tasks partway through a block: the time so far stays put and the parts add up.
func check(_ condition: Bool, _ message: String) {
    guard condition else { print("FAILED: \(message)"); exit(1) }
}

let start = Date(timeIntervalSince1970: 1_800_000_000)
func at(_ minutes: Double) -> Date { start.addingTimeInterval(minutes * 60) }
let deep = UUID(), school = UUID(), essay = UUID()
let work = TaskSwitch.Work(taskID: deep, taskName: "Deep work", intention: " Essay ", todoID: essay)
let reading = TaskSwitch.Work(taskID: school, taskName: "School", intention: "Reading", todoID: nil)
let readingElsewhere = TaskSwitch.Work(taskID: deep, taskName: "Deep work", intention: "Reading", todoID: nil)
check(work.intention == "Essay", "outer spaces don't make a different task")

func session(_ intervals: [ActivityInterval], on last: TaskSwitch.Work, planned: Int, outcome: SessionOutcome = .completed) -> FocusSession {
    let end = intervals.last!.endedAt!
    let focused = intervals.reduce(0.0) { $0 + $1.duration(through: end) }
    return FocusSession(taskID: last.taskID, taskName: last.taskName, intention: last.intention, note: "notes",
                        startedAt: start, endedAt: end, focusedSeconds: Int(focused),
                        pausedSeconds: Int(end.timeIntervalSince(start) - focused), plannedSeconds: planned,
                        outcome: outcome, focusRating: nil, attachments: nil, activeIntervals: intervals, todoID: last.todoID)
}

// 20 minutes on the essay, then reading, in a 25-minute block.
let running = [ActivityInterval(startedAt: start, endedAt: nil)]
var segments = TaskSwitch.segments([], from: work, to: reading, startedAt: start, intervals: running, now: at(20))
check(segments.count == 1 && segments[0].todoID == essay && segments[0].endsAt == at(20), "the first 20 minutes are kept")
check(TaskSwitch.segments([], from: work, to: work, startedAt: start, intervals: running, now: at(20)).isEmpty, "the same task isn't a switch")
var parts = TaskSwitch.parts(of: session([ActivityInterval(startedAt: start, endedAt: at(25))], on: reading, planned: 1500), segments: segments)
check(parts.map(\.focusedSeconds) == [1200, 300], "20 and 5 minutes, was \(parts.map(\.focusedSeconds))")
check(parts.map(\.intention) == ["Essay", "Reading"] && parts.map(\.taskID) == [deep, school] && parts.map(\.todoID) == [essay, nil], "each under its own task")
check(parts.map(\.plannedSeconds).reduce(0, +) == 1500, "planned time adds up")
check(parts.map(\.note) == ["", "notes"], "the note is kept once")
check(Set(parts.map(\.blockID)).count == 1 && parts[0].blockID != nil, "both parts are one block")
let merged = FocusSession.mergedBlocks(parts)
check(merged.count == 1 && merged[0].focusedSeconds == 1500 && merged[0].outcome == .completed, "it counts as one finished block")

// Only the name changes, on the same list: still two parts.
check(TaskSwitch.segments([], from: TaskSwitch.Work(taskID: deep, taskName: "Deep work", intention: "Essay", todoID: nil),
                          to: readingElsewhere, startedAt: start, intervals: running, now: at(20)).count == 1, "a new name on the same list splits")

// A pause before the switch isn't counted as work.
let paused = [ActivityInterval(startedAt: start, endedAt: at(10)), ActivityInterval(startedAt: at(15), endedAt: nil)]
segments = TaskSwitch.segments([], from: work, to: reading, startedAt: start, intervals: paused, now: at(20))
parts = TaskSwitch.parts(of: session([paused[0], ActivityInterval(startedAt: at(15), endedAt: at(30))], on: reading, planned: 1500), segments: segments)
check(parts.map(\.focusedSeconds) == [900, 600], "15 and 10 minutes around a pause, was \(parts.map(\.focusedSeconds))")
check(parts[0].pausedSeconds == 300 && parts[1].pausedSeconds == 0, "the pause stays with the part it was in")

// Switching while paused, then resuming on the new task.
let stopped = [ActivityInterval(startedAt: start, endedAt: at(10))]
segments = TaskSwitch.segments([], from: work, to: reading, startedAt: start, intervals: stopped, now: at(12))
parts = TaskSwitch.parts(of: session(stopped + [ActivityInterval(startedAt: at(14), endedAt: at(20))], on: reading, planned: 1500), segments: segments)
check(parts.map(\.focusedSeconds) == [600, 360], "switching while paused, was \(parts.map(\.focusedSeconds))")

// Under a minute in, the time moves to the new task.
check(TaskSwitch.segments([], from: work, to: reading, startedAt: start, intervals: running, now: at(0.5)).isEmpty, "30 seconds isn't a part")

// Switching straight back undoes the switch.
segments = TaskSwitch.segments([], from: work, to: reading, startedAt: start, intervals: running, now: at(20))
check(TaskSwitch.segments(segments, from: reading, to: work, startedAt: start, intervals: running, now: at(20.5)).isEmpty, "switching back within a minute undoes it")

// Essay, reading, essay again: three parts, and the essay's time is shown together.
segments = TaskSwitch.segments(segments, from: reading, to: work, startedAt: start, intervals: running, now: at(25))
check(segments.count == 2, "a real stretch on each is kept")
segments = TaskSwitch.segments(segments, from: work, to: reading, startedAt: start, intervals: running, now: at(30))
let earlier = TaskSwitch.earlier(segments, startedAt: start, intervals: running)
check(earlier.map(\.seconds) == [1500, 300] && earlier.map(\.work.title) == ["Essay", "Reading"], "earlier work is joined by task")

// Typing over the name: a fix is a rename, something new is a switch.
for (old, new) in [("Histroy essay", "History essay"), ("reading", "Reading"), ("Chapter 5", "Chapter 5 reading"),
                   ("Essay", "Essay "), ("", "Reading"), ("Café notes", "cafe notes")] {
    check(TaskSwitch.isRename(from: old, to: new), "\(old) to \(new) is a rename")
}
for (old, new) in [("History essay", "Reading"), ("Chapter 4 reading", "Chapter 5 reading"), ("Math", "Bio"),
                   ("Reading", "Writing"), ("Lab report", "Email")] {
    check(!TaskSwitch.isRename(from: old, to: new), "\(old) to \(new) is a switch")
}

// The running block survives the app closing.
let saved = try JSONDecoder().decode([BlockSegment].self, from: JSONEncoder().encode(segments))
check(saved == segments, "parts are saved and read back")

print("Task switch checks passed")
