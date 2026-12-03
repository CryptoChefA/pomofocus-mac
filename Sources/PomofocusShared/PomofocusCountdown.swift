import Foundation

/// A date you're counting down to: an exam, a deadline, a trip. Shared by the app and the widget.
public struct PomofocusCountdown: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var target: Date

    public init(id: UUID = UUID(), title: String, target: Date) {
        self.id = id
        self.title = title
        self.target = target
    }
}

/// How close a countdown is. Drives colour and wording in the card and the widget.
public enum CountdownUrgency: Int, Comparable, Sendable {
    case later, thisWeek, tomorrow, today, lastHour, overdue

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    /// Today, the last hour, and overdue get the accent colour.
    public var isPressing: Bool { self >= .today }
}

public extension PomofocusCountdown {
    func secondsLeft(at now: Date) -> TimeInterval { target.timeIntervalSince(now) }

    func urgency(at now: Date, calendar: Calendar = .current) -> CountdownUrgency {
        let left = secondsLeft(at: now)
        if left <= 0 { return .overdue }
        if left <= 3600 { return .lastHour }
        switch calendar.dayDistance(from: now, to: target) {
        case 0: return .today
        case 1: return .tomorrow
        case ..<7: return .thisWeek
        default: return .later
        }
    }

    /// When it's due, in words: "Due today at 9:00 a.m.", "Due Friday at 5:00 p.m.",
    /// "Due Dec 19", "Overdue by 2 hr".
    func dueText(at now: Date, calendar: Calendar = .current) -> String {
        let time = target.formatted(date: .omitted, time: .shortened)
        switch urgency(at: now, calendar: calendar) {
        case .overdue:
            let over = Int(-secondsLeft(at: now))
            return over < 60 ? "Due now" : "Overdue by \(Self.span(over, parts: 1))"
        case .lastHour, .today: return "Due today at \(time)"
        case .tomorrow: return "Due tomorrow at \(time)"
        case .thisWeek: return "Due \(target.formatted(.dateTime.weekday(.wide))) at \(time)"
        case .later:
            let sameYear = calendar.isDate(target, equalTo: now, toGranularity: .year)
            return "Due " + (sameYear ? target.formatted(.dateTime.month(.abbreviated).day())
                                      : target.formatted(.dateTime.month(.abbreviated).day().year()))
        }
    }

    /// Time left, rounded to what matters: "12 days", "3 days 4 hr", "5 hr 12 min", "0 min".
    func leftText(at now: Date) -> String {
        Self.span(max(0, Int(secondsLeft(at: now).rounded(.up))), parts: 2)
    }

    /// Whole days left (for the big number), and when the final-day timer should take over.
    func daysLeft(at now: Date) -> Int { max(0, Int(secondsLeft(at: now) / 86400)) }

    static func span(_ seconds: Int, parts: Int) -> String {
        let d = seconds / 86400, h = seconds % 86400 / 3600, m = seconds % 3600 / 60
        var out: [String] = []
        if d > 0 { out.append(d == 1 ? "1 day" : "\(d) days") }
        if h > 0 { out.append("\(h) hr") }
        if m > 0 || out.isEmpty { out.append("\(m) min") }
        return out.prefix(parts).joined(separator: " ")
    }

    /// Soonest first; overdue ones stay at the top until they're removed.
    static func ordered(_ list: [PomofocusCountdown]) -> [PomofocusCountdown] {
        list.sorted { $0.target < $1.target }
    }

    /// Moments when something shown changes (days count, wording), for widget timelines.
    static func changePoints(_ list: [PomofocusCountdown], after now: Date, calendar: Calendar = .current,
                             within: TimeInterval = 8 * 86400) -> [Date] {
        var out: [Date] = []
        var midnight = calendar.startOfDay(for: now)
        for _ in 0..<9 {
            midnight = calendar.date(byAdding: .day, value: 1, to: midnight)!
            out.append(midnight)
        }
        for c in list {
            out.append(c.target)
            out.append(c.target.addingTimeInterval(-3600))
            for n in 1...9 { out.append(c.target.addingTimeInterval(-Double(n) * 86400)) }
            for n in 1...24 { out.append(c.target.addingTimeInterval(Double(n) * 3600)) } // "Overdue by"
        }
        let end = now.addingTimeInterval(within)
        return Array(Set(out.filter { $0 > now && $0 <= end })).sorted()
    }
}

private extension Calendar {
    func dayDistance(from a: Date, to b: Date) -> Int {
        dateComponents([.day], from: startOfDay(for: a), to: startOfDay(for: b)).day ?? 0
    }
}

public extension PomofocusCountdown {
    /// How far into its last 30 days a countdown is, 0 to 1. Fills the ring and bars.
    static let approachWindow: TimeInterval = 30 * 86400
    func approach(at now: Date) -> Double {
        min(1, max(0, 1 - secondsLeft(at: now) / Self.approachWindow))
    }
}
