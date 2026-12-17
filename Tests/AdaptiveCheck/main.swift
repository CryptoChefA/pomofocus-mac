import Foundation

// Checks the parts that adapt: break lengths, reasons for rough blocks, mood, and that bad
// habits are never learned.

func check(_ ok: Bool, _ what: String) {
    if !ok { FileHandle.standardError.write(Data("FAIL: \(what)\n".utf8)); exit(1) }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(secondsFromGMT: 0)!
let now = Date(timeIntervalSince1970: 1_790_000_000)
let today = calendar.startOfDay(for: now)

func block(_ start: Date, planned: Int = 45, done: Int? = nil, rating: Int? = 4, reason: RoughReason? = nil, todo: UUID? = nil) -> FocusSession {
    let seconds = (done ?? planned) * 60
    return FocusSession(taskID: nil, taskName: "Study", intention: "", note: "", startedAt: start, endedAt: start.addingTimeInterval(TimeInterval(seconds)),
                        focusedSeconds: seconds, pausedSeconds: 0, plannedSeconds: planned * 60, outcome: seconds >= planned * 60 ? .completed : .finishedEarly,
                        focusRating: rating, roughReason: reason, todoID: todo)
}
func rest(_ start: Date, planned: Int, taken: Int) -> BreakSession {
    BreakSession(phase: .shortBreak, startedAt: start, endedAt: start.addingTimeInterval(TimeInterval(taken * 60)), restedSeconds: taken * 60,
                 pausedSeconds: 0, plannedSeconds: planned * 60, wasSkipped: taken < planned)
}
/// Days of block, break, block, with the break's length and how the block after it went.
func history(_ days: Int, _ day: (Int) -> (planned: Int, taken: Int, rating: Int, done: Int)) -> (sessions: [FocusSession], breaks: [BreakSession]) {
    var sessions: [FocusSession] = [], breaks: [BreakSession] = []
    for n in 0..<days {
        let start = today.addingTimeInterval(Double(n - days) * 86_400 + 10 * 3600), d = day(n)
        sessions.append(block(start))
        breaks.append(rest(start.addingTimeInterval(45 * 60), planned: d.planned, taken: d.taken))
        sessions.append(block(start.addingTimeInterval(Double(45 + d.taken) * 60), done: d.done, rating: d.rating))
    }
    return (sessions, breaks)
}
func learned(_ h: (sessions: [FocusSession], breaks: [BreakSession]), limits: ClosedRange<Int> = 5...30, mayTry: Bool = false) -> (minutes: Int, basis: BreakAdvice.Basis) {
    BreakLearner.length(rule: 15, focusMinutes: 45, limits: limits,
                        trials: BreakLearner.trials(focusMinutes: 45, sessions: h.sessions, breaks: h.breaks, now: now, calendar: calendar), mayTry: mayTry)
}

// Learning from what works.
check(learned(history(6) { _ in (11, 11, 5, 45) }).minutes == 15, "six breaks aren't enough to learn from")
let shorter = learned(history(30) { $0 % 2 == 0 ? (11, 11, 5, 45) : (15, 15, 2, 25) })
check(shorter.minutes < 15 && shorter.basis == .learned, "shorter breaks with better blocks after them win (got \(shorter))")
let longer = learned(history(30) { $0 % 2 == 0 ? (19, 19, 5, 45) : (15, 15, 2, 25) })
check(longer.minutes > 15 && longer.basis == .learned, "so do longer ones that earn their time (got \(longer))")
check(learned(history(30) { $0 % 2 == 0 ? (11, 11, 5, 45) : (15, 15, 2, 25) }, limits: 14...20).minutes >= 14, "your limits hold")

// Bad habits.
let overrun = learned(history(40) { $0 % 2 == 0 ? (15, 35, 4, 45) : (15, 30, 4, 45) })
check(overrun.minutes == 15, "always running over doesn't make breaks longer (got \(overrun))")
let padded = learned(history(40) { $0 % 2 == 0 ? (19, 30, 3, 45) : (15, 15, 3, 45) })
check(padded.minutes <= 15, "choosing long breaks doesn't either, when the blocks after them are no better (got \(padded))")
check(FocusPlan.breakExtra(after: block(now, done: 12, rating: nil)) == nil, "stopping early earns no extra break")
var paused = block(now)
paused.activeIntervals = (0...5).map { ActivityInterval(startedAt: now.addingTimeInterval(Double($0) * 400), endedAt: now.addingTimeInterval(Double($0) * 400 + 300)) }
check(FocusPlan.breakExtra(after: paused) == nil, "nor does pausing a lot")

// Now and then a nearby length is tried, and only every fourth break.
let steady15 = (12...15).map { learned(history($0) { _ in (15, 15, 4, 45) }, mayTry: true).basis == .trying }
check(steady15 == [false, false, false, true], "every fourth break tries another length (got \(steady15))")

// Reasons.
check(FocusPlan.breakExtra(after: block(now, rating: 2, reason: .tired)) == .tired, "tired earns a longer break")
for reason in [RoughReason.distracted, .tooHard, .interrupted] {
    check(FocusPlan.breakExtra(after: block(now, rating: 2, reason: reason)) == nil, "\(reason) keeps the usual break")
}
check(FocusPlan.breakExtra(after: block(now, done: 60)) == .ranOver, "working well past the bell earns a longer break")
var answers = FocusPlanAnswers()
answers.capacity = .overThirty
answers.targetMinutes = 45
var plan = FocusPlan.build(from: answers, now: now.addingTimeInterval(-40 * 86_400))
plan.levelIndex = plan.levels.count - 1
let noon = today.addingTimeInterval(12 * 3600), ten = today.addingTimeInterval(10 * 3600)
let recent = (1...5).map { block(ten.addingTimeInterval(Double(-$0) * 86_400)) }
func next(_ reason: RoughReason?) -> Int { plan.nextFocusMinutes(sessions: recent + [block(ten, rating: 2, reason: reason)], now: noon, calendar: calendar) }
check(next(.distracted) == 40 && next(.tired) == 40 && next(nil) == 40, "a rough block shortens the next one")
check(next(.tooHard) == 45 && next(.interrupted) == 45, "hard work and interruptions don't")
let cutIn = (0..<6).map { block(ten.addingTimeInterval(Double(-$0) * 86_400), done: 10, rating: 1, reason: .interrupted) }
check(!plan.progress(sessions: cutIn, calendar: calendar).isStruggling, "interruptions never step the plan back")

// Mood: the first block only.
check(plan.nextFocusMinutes(sessions: recent, mood: 1, now: noon, calendar: calendar) == 35, "a very low check-in takes ten minutes off")
check(plan.nextFocusMinutes(sessions: recent, mood: 3, now: noon, calendar: calendar) == 40, "a slightly low one takes five")
check(plan.nextFocusMinutes(sessions: recent, mood: 6, now: noon, calendar: calendar) == 45, "a good one leaves it alone")
check(plan.nextFocusMinutes(sessions: recent + [block(ten)], mood: 1, now: noon, calendar: calendar) == 45, "the second block is back to the usual length")

// The reason shown on the break.
let tired = plan.breakAdvice(sessions: recent + [block(ten, rating: 2, reason: .tired)], breaks: [], learns: true, limits: 5...25, now: noon, calendar: calendar)
check(tired.minutes == 20 && tired.reason(planned: 20) == "20 min: 15 for the block, 5 extra because you were tired.", "the break says why (got \(tired.reason(planned: 20)))")
check(tired.reason(planned: 12) == "You set this break to 12 min. The suggestion was 20.", "and says when you changed it")

// Coming back, and the hardest task at the best hours.
let late = history(10) { _ in (15, 24, 4, 45) }
check(BreakLearner.usualMinutesLate(sessions: late.sessions, breaks: late.breaks, now: now, calendar: calendar) == 9, "nine minutes late, as usual")
let hard = TodoItem(title: "Essay", minutes: 90), easy = TodoItem(title: "Email", minutes: 5)
let mornings = (1...12).map { block(ten.addingTimeInterval(Double(-$0) * 86_400), rating: 5) } + (1...12).map { block(ten.addingTimeInterval(Double(-$0) * 86_400 + 9 * 3600), done: 20, rating: 2) }
check(HardTask.suggestion(todos: [easy, hard], sessions: mornings, now: ten, calendar: calendar)?.title == "Essay", "the hardest task at the best hours")
check(HardTask.suggestion(todos: [easy, hard], sessions: mornings, now: ten.addingTimeInterval(6 * 3600), calendar: calendar) == nil, "nothing outside them")
check(HardTask.suggestion(todos: [easy], sessions: mornings, now: ten, calendar: calendar) == nil, "nothing when no task is hard")
let nights = mornings.map { var s = $0; s.startedAt = s.startedAt.addingTimeInterval(13.5 * 3600); return s }
check(HardTask.suggestion(todos: [hard], sessions: nights, now: ten.addingTimeInterval(13.5 * 3600), calendar: calendar) == nil, "late nights are never recommended")

// Older files have none of this and still open.
let old = #"{"id":"6E0B2C2E-55D0-4B5B-9E57-0C6E1B5A9F10","taskName":"Study","intention":"","note":"","startedAt":0,"endedAt":60,"focusedSeconds":60,"pausedSeconds":0,"plannedSeconds":60,"outcome":"completed"}"#
check((try? JSONDecoder().decode(FocusSession.self, from: Data(old.utf8)))?.roughReason == nil, "older sessions still decode")
check((try? JSONDecoder().decode(NonnaSettings.self, from: Data("{}".utf8)))?.learnsBreaks == true, "older settings still decode")
print("Adaptive checks passed")
