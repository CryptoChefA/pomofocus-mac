import Foundation

// Countdown wording, urgency and widget change points.
// swiftc Sources/PomofocusShared/PomofocusCountdown.swift Tests/CountdownCheck/main.swift -o .build/checks/countdown-check

var failures = 0
func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAIL:", what) } }

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/Vancouver")!
func at(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
}
let now = at(2026, 12, 3, 10)   // Thursday 10:00

func c(_ target: Date) -> PomofocusCountdown { PomofocusCountdown(title: "x", target: target) }

check(c(at(2026, 12, 3, 17)).urgency(at: now, calendar: cal) == .today, "later today")
check(c(at(2026, 12, 3, 10, 40)).urgency(at: now, calendar: cal) == .lastHour, "last hour")
check(c(at(2026, 12, 4, 9)).urgency(at: now, calendar: cal) == .tomorrow, "tomorrow")
check(c(at(2026, 12, 8, 9)).urgency(at: now, calendar: cal) == .thisWeek, "this week")
check(c(at(2026, 12, 19, 9)).urgency(at: now, calendar: cal) == .later, "later")
check(c(at(2026, 12, 3, 8)).urgency(at: now, calendar: cal) == .overdue, "overdue")
check(CountdownUrgency.today.isPressing && !CountdownUrgency.tomorrow.isPressing, "pressing")

check(c(at(2026, 12, 3, 8)).dueText(at: now, calendar: cal) == "Overdue by 2 hr", "overdue text: \(c(at(2026, 12, 3, 8)).dueText(at: now, calendar: cal))")
check(c(at(2026, 12, 4, 9)).dueText(at: now, calendar: cal).hasPrefix("Due tomorrow at "), "tomorrow text")
check(c(at(2026, 12, 8, 9)).dueText(at: now, calendar: cal).hasPrefix("Due Tuesday at "), "weekday text: \(c(at(2026, 12, 8, 9)).dueText(at: now, calendar: cal))")
check(c(at(2026, 12, 19, 9)).dueText(at: now, calendar: cal) == "Due Dec 19", "date text: \(c(at(2026, 12, 19, 9)).dueText(at: now, calendar: cal))")
check(c(at(2027, 2, 1, 9)).dueText(at: now, calendar: cal).contains("2027"), "next year shows the year")

check(c(now.addingTimeInterval(3 * 86400 + 4 * 3600 + 120)).leftText(at: now) == "3 days 4 hr", "left text")
check(c(now.addingTimeInterval(5 * 3600 + 12 * 60)).leftText(at: now) == "5 hr 12 min", "left text hours")
check(c(now.addingTimeInterval(86400 * 12 + 5)).daysLeft(at: now) == 12, "days left")
check(c(now.addingTimeInterval(3600 * 23)).daysLeft(at: now) == 0, "last day")

let one = c(now.addingTimeInterval(2.5 * 86400))
let points = PomofocusCountdown.changePoints([one], after: now, calendar: cal)
check(points.contains(one.target.addingTimeInterval(-86400)), "day boundary point")
check(points.contains(one.target.addingTimeInterval(-3600)), "last hour point")
check(points.allSatisfy { $0 > now }, "points in the future")
check(points == points.sorted(), "points sorted")

let far = PomofocusCountdown(title: "Far", target: now.addingTimeInterval(60 * 86400))
let half = PomofocusCountdown(title: "Half", target: now.addingTimeInterval(15 * 86400))
let past = PomofocusCountdown(title: "Past", target: now.addingTimeInterval(-60))
check(far.approach(at: now) == 0, "far is empty")
check(abs(half.approach(at: now) - 0.5) < 0.01, "15 days is half")
check(past.approach(at: now) == 1, "overdue is full")

let ordered = PomofocusCountdown.ordered([c(at(2027, 1, 1, 0)), c(at(2026, 12, 1, 0))])
check(ordered[0].target < ordered[1].target, "soonest first")

print(failures == 0 ? "countdown-check: all passed" : "countdown-check: \(failures) failed")
exit(failures == 0 ? 0 : 1)
