import Foundation

/// How long the next break should be, and why. Plain data in, plain data out, checked by
/// Tests/AdaptiveCheck.
struct BreakAdvice: Equatable, Sendable {
    enum Basis: Equatable, Sendable {
        /// A third of the block, where everyone starts.
        case rule
        /// What your own blocks go best after.
        case learned
        /// A slightly different length, tried now and then to compare.
        case trying
        /// The length set in Settings.
        case setting
        case longBreak(every: Int)
    }
    enum Extra: Equatable, Sendable { case tired, rough, ranOver }

    let base: Int
    let basis: Basis
    var extra: Extra?
    let focusMinutes: Int

    static let extraMinutes = 5
    var minutes: Int { base + (extra == nil ? 0 : Self.extraMinutes) }

    /// Why the break is this long. `planned` is what's on the timer, which differs once it's
    /// been changed by hand.
    func reason(planned: Int) -> String {
        guard planned == minutes else { return "You set this break to \(planned) min. The suggestion was \(minutes)." }
        if let extra {
            let why = switch extra {
            case .tired: "you were tired"
            case .rough: "that block was rough"
            case .ranOver: "you worked past the bell"
            }
            return "\(minutes) min: \(base) for the block, \(Self.extraMinutes) extra because \(why)."
        }
        return switch basis {
        case .rule: "\(minutes) min, about a third of a \(focusMinutes)-minute block."
        case .learned: "\(minutes) min. Your blocks go best after breaks this long."
        case .trying: "\(minutes) min this time, to compare with your usual length."
        case .setting: "\(minutes) min, as set in Settings."
        case .longBreak(let every): "\(minutes) min. Every \(every) blocks you get a long one."
        }
    }
}

/// Learns break lengths from what happened after past breaks. Each break is judged by how the
/// next block went and how long it really took to start, never by how often it was taken:
/// a habit of long breaks doesn't make breaks longer unless the blocks after them are better
/// by enough to pay for the time.
enum BreakLearner {
    struct Trial: Equatable, Sendable {
        /// The break's length in minutes, scaled to the block length being planned for.
        let length: Double
        /// 0...1: how good the next block was, times the share of the time that was focus.
        let value: Double
    }

    /// Past breaks needed before anything is learned, and near a length before it can win.
    static let minimumTrials = 12
    static let minimumNear = 4.0
    /// How far ahead a length has to be.
    static let clearLead = 0.03
    /// Every fourth break can try a length there's little to go on for.
    static let tryEvery = 4
    private static let prior = 6.0
    /// A block within this long of the break's start is the one it led to. Later than that,
    /// the break was the end of a sitting.
    private static let sameSitting: TimeInterval = 90 * 60

    /// Each break with the block that followed it, oldest first.
    static func pairs(sessions: [FocusSession], breaks: [BreakSession], days: Int = 60, now: Date = Date(),
                      calendar: Calendar = .current) -> [(rest: BreakSession, next: FocusSession)] {
        let blocks = PeakHours.counted(sessions, days: days + 1, now: now, calendar: calendar)
        let since = calendar.date(byAdding: .day, value: -days, to: now) ?? .distantPast
        return breaks.filter { $0.startedAt >= since && $0.startedAt <= now && $0.restedSeconds >= 60 }
            .sorted { $0.startedAt < $1.startedAt }
            .compactMap { rest in
                blocks.first { $0.startedAt >= rest.endedAt.addingTimeInterval(-60) }.flatMap {
                    $0.startedAt.timeIntervalSince(rest.startedAt) <= sameSitting ? (rest, $0) : nil
                }
            }
    }

    /// Minutes between when a break should have ended and when the next block began.
    static func minutesLate(_ rest: BreakSession, _ next: FocusSession) -> Double {
        max(0, next.startedAt.timeIntervalSince(rest.startedAt) - Double(rest.plannedSeconds + rest.pausedSeconds)) / 60
    }

    /// Your usual lateness over recent breaks, once there are enough to call it usual.
    static func usualMinutesLate(sessions: [FocusSession], breaks: [BreakSession], now: Date = Date(),
                                 calendar: Calendar = .current) -> Int? {
        let late = pairs(sessions: sessions, breaks: breaks, days: 30, now: now, calendar: calendar).suffix(10)
            .map { minutesLate($0.rest, $0.next) }.sorted()
        guard late.count >= 6 else { return nil }
        return Int(late[late.count / 2].rounded())
    }

    static func trials(focusMinutes: Int, sessions: [FocusSession], breaks: [BreakSession], now: Date = Date(),
                       calendar: Calendar = .current) -> [Trial] {
        pairs(sessions: sessions, breaks: breaks, now: now, calendar: calendar).compactMap { rest, next in
            // An interrupted block says nothing about the break before it.
            guard rest.phase == .shortBreak, next.roughReason != .interrupted, next.plannedSeconds >= 300 else { return nil }
            let focus = Double(next.plannedSeconds) / 60
            let gap = min(60, next.startedAt.timeIntervalSince(rest.startedAt) / 60)
            // Cut short, it was really a shorter break.
            let length = Double(min(rest.plannedSeconds, rest.restedSeconds)) / 60
            return Trial(length: length * Double(focusMinutes) / focus,
                         value: PeakHours.quality(of: next) * focus / (focus + gap))
        }
    }

    /// The break length to use for blocks of `focusMinutes`, starting from `rule` and staying
    /// inside `limits`, and never past half the block or under a fifth of it.
    static func length(rule: Int, focusMinutes: Int, limits: ClosedRange<Int>, trials: [Trial],
                       mayTry: Bool = true) -> (minutes: Int, basis: BreakAdvice.Basis) {
        let low = max(limits.lowerBound, 5, Int((Double(focusMinutes) / 5).rounded(.up)))
        let high = max(low, min(limits.upperBound, focusMinutes / 2))
        func clamped(_ minutes: Int) -> Int { min(high, max(low, minutes)) }
        let start = clamped(rule)
        guard trials.count >= minimumTrials else { return (start, .rule) }

        let step = max(2, Int((Double(rule) / 6).rounded()))
        let options = Set([-2, -1, 0, 1, 2].map { clamped(start + $0 * step) }).sorted()
        let average = trials.reduce(0) { $0 + $1.value } / Double(trials.count)
        func near(_ option: Int) -> [(weight: Double, value: Double)] {
            trials.compactMap { trial in
                let weight = 1 - abs(trial.length - Double(option)) / Double(step + 1)
                return weight > 0 ? (weight, trial.value) : nil
            }
        }
        func support(_ option: Int) -> Double { near(option).reduce(0) { $0 + $1.weight } }
        // Pulled toward your average, so a couple of lucky blocks can't decide it.
        func score(_ option: Int) -> Double {
            let found = near(option)
            return (found.reduce(0) { $0 + $1.weight * $1.value } + average * prior) / (found.reduce(0) { $0 + $1.weight } + prior)
        }
        var pick = start
        if let best = options.filter({ support($0) >= minimumNear }).max(by: { score($0) < score($1) }),
           best != start, score(best) - score(start) >= clearLead {
            pick = best
        }
        if mayTry, trials.count % tryEvery == tryEvery - 1,
           let other = [pick - step, pick + step].filter({ options.contains($0) && support($0) < Double(prior) })
               .min(by: { support($0) < support($1) }) {
            return (other, .trying)
        }
        return (pick, pick == start ? .rule : .learned)
    }
}

/// How often each reason was given for a rough block.
struct ReasonCount: Identifiable, Equatable, Sendable {
    let reason: RoughReason
    let count: Int
    var id: String { reason.rawValue }

    static func tally(_ blocks: [FocusSession]) -> [ReasonCount] {
        let counts = Dictionary(grouping: blocks.compactMap(\.roughReason)) { $0 }.mapValues(\.count)
        return RoughReason.allCases.compactMap { reason in counts[reason].map { ReasonCount(reason: reason, count: $0) } }
            .sorted { $0.count > $1.count }
    }
}

/// Points the hardest open task at the hours that go best.
enum HardTask {
    struct Suggestion: Equatable, Sendable {
        let todoID: UUID
        let title: String
        let start: Int
        let end: Int
    }

    /// Shown from an hour before the best hours until they end. Best hours that begin late at
    /// night are left alone: sleeping is worth more than the block.
    static func suggestion(todos: [TodoItem], sessions: [FocusSession], now: Date = Date(),
                           calendar: Calendar = .current) -> Suggestion? {
        guard let window = PeakHours.calculate(sessions: sessions, now: now, calendar: calendar).top,
              (5...21).contains(window.start) else { return nil }
        let hour = calendar.component(.hour, from: now)
        guard hour >= window.start - 1, hour < window.start + 2 else { return nil }
        let blocks = FocusSession.mergedBlocks(sessions)
        func difficulty(_ todo: TodoItem) -> Double {
            let hard = blocks.filter { $0.todoID == todo.id && $0.roughReason == .tooHard }.count
            let soon = todo.due.map { $0.timeIntervalSince(now) < 2 * 86_400 } ?? false
            return Double(hard) * 3 + Double(min(180, todo.minutes ?? 0)) / 45 + (soon ? 1 : 0)
        }
        let open = todos.filter { !$0.isDone }
        guard let hardest = open.max(by: { difficulty($0) < difficulty($1) }), difficulty(hardest) >= 1 else { return nil }
        return Suggestion(todoID: hardest.id, title: hardest.title, start: window.start, end: window.end)
    }
}
