import Foundation

/// Your focus in a few plain sentences, for anyone who'd rather read than study charts. Each
/// line is left out until there's enough behind it. Plain data in, plain data out, checked by
/// Tests/AnalyticsCheck.
struct FocusSummary: Equatable {
    struct Line: Identifiable, Equatable {
        enum Kind: String { case time, days, finishing, breaks, next }
        let kind: Kind
        let text: String
        var id: String { kind.rawValue }
    }

    let lines: [Line]
    /// The average focus score of the days you focused in the last week.
    let score: Int?
    /// How blocks felt this week, or over four weeks when too few were rated this week.
    let quality: FocusQuality?

    /// "6 hours 20 minutes". Past ten hours the minutes don't matter.
    static func spoken(_ seconds: Int) -> String {
        func count(_ value: Int, _ unit: String) -> String { "\(value) \(unit)\(value == 1 ? "" : "s")" }
        var minutes = max(1, Int((Double(seconds) / 60).rounded()))
        if minutes >= 600 { minutes = Int((Double(minutes) / 60).rounded()) * 60 }
        if minutes < 60 { return count(minutes, "minute") }
        return count(minutes / 60, "hour") + (minutes % 60 == 0 ? "" : " " + count(minutes % 60, "minute"))
    }

    static func calculate(sessions: [FocusSession], breaks: [BreakSession], goalMinutes: Int, now: Date = Date(),
                          calendar: Calendar = .current) -> FocusSummary {
        let today = calendar.startOfDay(for: now)
        func start(_ days: Int) -> Date { calendar.date(byAdding: .day, value: 1 - days, to: today) ?? today }
        let blocks = PeakHours.counted(sessions, days: 56, now: now, calendar: calendar).filter { $0.outcome != .abandoned || $0.focusedSeconds >= 300 }
        let week = blocks.filter { $0.startedAt >= start(7) }
        let weekBefore = blocks.filter { $0.startedAt >= start(14) && $0.startedAt < start(7) }
        let month = blocks.filter { $0.startedAt >= start(28) }
        let monthBefore = blocks.filter { $0.startedAt < start(28) }
        var lines: [Line] = []

        // How long, against the week before.
        let time = week.reduce(0) { $0 + $1.focusedSeconds }, timeBefore = weekBefore.reduce(0) { $0 + $1.focusedSeconds }
        if time >= 60 {
            var text = "You focused for \(spoken(time)) in the last 7 days"
            let change = time - timeBefore
            if timeBefore >= 60 {
                text += abs(change) < 900 ? ", about the same as the 7 days before"
                    : ", \(spoken(abs(change))) \(change > 0 ? "more" : "less") than the 7 days before"
            }
            lines.append(Line(kind: .time, text: text + "."))
        } else if !month.isEmpty {
            lines.append(Line(kind: .time, text: "You haven't focused in the last 7 days."))
        }

        // How often.
        let activeDays = Set(blocks.filter { $0.startedAt >= start(14) }.map { calendar.startOfDay(for: $0.startedAt) }).count
        if activeDays > 0 { lines.append(Line(kind: .days, text: "You focused on \(activeDays) of the last 14 days.")) }

        // How it went.
        func finishRate(_ blocks: [FocusSession]) -> Double { Double(blocks.filter(PeakHours.isFinished).count) / Double(max(1, blocks.count)) }
        let rate = finishRate(month)
        if month.count >= 5 {
            let share = rate >= 0.9 ? "nearly all" : rate >= 0.7 ? "most" : rate >= 0.5 ? "more than half" : "fewer than half"
            var text = "You finish \(share) of your blocks, \(month.filter(PeakHours.isFinished).count) of \(month.count) in the last 4 weeks"
            if monthBefore.count >= 10 {
                let change = rate - finishRate(monthBefore)
                if abs(change) >= 0.08 { text += ", \(change > 0 ? "up" : "down") from \(Int((finishRate(monthBefore) * 100).rounded()))% to \(Int((rate * 100).rounded()))%" }
            }
            lines.append(Line(kind: .finishing, text: text + "."))
        }

        // Breaks, judged by the typical one, so a single forgotten timer doesn't speak for the rest.
        let rests = breaks.filter { $0.startedAt >= start(28) && $0.startedAt <= now && !$0.wasSkipped && $0.restedSeconds > 0 }
        let over = rests.map(\.overtimeSeconds).sorted()
        let typicalOver = over.isEmpty ? 0 : over[over.count / 2] / 60
        let late = over.filter { $0 > 5 * 60 }.count
        if rests.count >= 5 {
            lines.append(Line(kind: .breaks, text: late == 0 ? "You come back from your breaks on time."
                              : "\(late) of your last \(rests.count) breaks ran more than 5 minutes over."))
        }

        // One thing to try, for whatever is costing the most.
        if month.count >= 5 {
            let length = month.map(\.plannedSeconds).sorted()[month.count / 2] / 60
            let reasons = ReasonCount.tally(month)
            let top = reasons.first.flatMap { $0.count >= 3 && $0.count * 2 >= reasons.reduce(0) { $0 + $1.count } ? $0.reason : nil }
            // What you said gets in the way is a better guide than the numbers.
            let next: String? = if top == .distracted {
                "Distraction is the main reason blocks go badly. Try blocking sites during focus."
            } else if top == .tired {
                "Tiredness is the main reason blocks go badly. Try stopping a block earlier in the day."
            } else if top == .tooHard {
                "Hard work is the main reason blocks go badly. Try naming a small first step before you start."
            } else if rate < 0.7, length > 15 {
                "Try blocks of \(length - 5) minutes until you finish most of them."
            } else if rests.count >= 5, typicalOver >= 5 || Double(late) / Double(rests.count) >= 0.4 {
                "Try starting your next block as soon as the break ends. Long breaks are your most common slip."
            } else if activeDays < 7 {
                "Try one short block on a day you'd usually skip."
            } else { nil }
            if let next { lines.append(Line(kind: .next, text: next)) }
        }

        let scores = FocusScore.history(days: 7, endingOn: now, sessions: sessions, breaks: breaks, goalMinutes: goalMinutes, calendar: calendar)
            .compactMap { $0.score?.total }
        return FocusSummary(lines: lines, score: scores.isEmpty ? nil : scores.reduce(0, +) / scores.count,
                            quality: FocusQuality.calculate(sessions: sessions, days: 7, now: now, calendar: calendar)
                                ?? FocusQuality.calculate(sessions: sessions, days: 28, now: now, calendar: calendar))
    }
}
