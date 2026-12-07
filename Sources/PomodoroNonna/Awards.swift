import Foundation

/// How hard an award is to get. Sets the metal: silver, gold, or opal for legendary.
enum AwardRarity: Int, Comparable, Sendable {
    case common, rare, epic, legendary

    var title: String {
        switch self {
        case .common: "Common"
        case .rare: "Rare"
        case .epic: "Epic"
        case .legendary: "Legendary"
        }
    }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// The award families. Each one shares a medal shape.
enum AwardSeries: Int, CaseIterable, Sendable {
    case hours, streaks, moments, feats

    var title: String {
        switch self {
        case .hours: "Hours"
        case .streaks: "Streaks"
        case .moments: "Moments"
        case .feats: "Feats"
        }
    }
}

enum AwardID: String, CaseIterable, Codable, Sendable {
    case firstBlock, earlyBird, nightOwl, weekend, together
    case hours10, hours100, hours500, hours1000
    case streak7, streak30, streak100, streak365
    case deepDay, longHaul, teamGoal, challenge, marathon, perfectWeek

    var title: String {
        switch self {
        case .firstBlock: "First Block"
        case .earlyBird: "Early Bird"
        case .nightOwl: "Night Owl"
        case .weekend: "Weekend"
        case .together: "Together"
        case .hours10: "10 Hours"
        case .hours100: "100 Hours"
        case .hours500: "500 Hours"
        case .hours1000: "1,000 Hours"
        case .streak7: "7 Days"
        case .streak30: "30 Days"
        case .streak100: "100 Days"
        case .streak365: "365 Days"
        case .deepDay: "Deep Day"
        case .longHaul: "Long Haul"
        case .teamGoal: "Team Goal"
        case .challenge: "Monthly Challenge"
        case .marathon: "Marathon"
        case .perfectWeek: "Perfect Week"
        }
    }

    /// What it takes, in a line.
    var detail: String {
        switch self {
        case .firstBlock: "Finish your first focus block."
        case .earlyBird: "Start a block between 4 and 7 in the morning."
        case .nightOwl: "Start a block after 10 at night."
        case .weekend: "Focus on a Saturday and the Sunday after it."
        case .together: "Focus in a study group."
        case .hours10: "Focus for 10 hours in total."
        case .hours100: "Focus for 100 hours in total."
        case .hours500: "Focus for 500 hours in total."
        case .hours1000: "Focus for 1,000 hours in total."
        case .streak7: "Focus 7 days in a row."
        case .streak30: "Focus 30 days in a row."
        case .streak100: "Focus 100 days in a row."
        case .streak365: "Focus every day for a year."
        case .deepDay: "Focus for 4 hours in one day."
        case .longHaul: "Focus for 90 minutes in one block."
        case .teamGoal: "Reach a shared goal with your study group."
        case .challenge: "Reach your goal for the month. It's set from your last three months."
        case .marathon: "Focus for 6 hours in one day."
        case .perfectWeek: "Focus on all seven days of a week."
        }
    }

    var rarity: AwardRarity {
        switch self {
        case .firstBlock, .earlyBird, .nightOwl, .weekend, .together, .hours10, .streak7: .common
        case .hours100, .streak30, .deepDay, .longHaul, .teamGoal, .challenge: .rare
        case .hours500, .streak100, .marathon, .perfectWeek: .epic
        case .hours1000, .streak365: .legendary
        }
    }

    var series: AwardSeries {
        switch self {
        case .hours10, .hours100, .hours500, .hours1000: .hours
        case .streak7, .streak30, .streak100, .streak365: .streaks
        case .firstBlock, .earlyBird, .nightOwl, .weekend, .together: .moments
        case .deepDay, .longHaul, .teamGoal, .challenge, .marathon, .perfectWeek: .feats
        }
    }

    /// Awards that can be earned again, and show how many times.
    var repeats: Bool {
        switch self {
        case .deepDay, .teamGoal, .challenge, .marathon, .perfectWeek: true
        default: false
        }
    }
}

/// When an award was first and last earned, and how many times.
struct EarnedAward: Codable, Hashable, Sendable {
    var first: Date
    var last: Date
    var count: Int

    init(_ date: Date) {
        first = date
        last = date
        count = 1
    }

    mutating func add(_ date: Date) {
        first = min(first, date)
        last = max(last, date)
        count += 1
    }
}

/// Works out every award from the focus history. Pure, so past work counts the first
/// time the app sees it, and the same history always gives the same awards.
enum Awards {
    /// One recorded piece of focus.
    struct Session: Sendable {
        var start: Date
        var end: Date
        var seconds: Int
        var completed: Bool
        var withFriends: Bool
        /// Parts of one split block share this.
        var block: UUID?
    }

    static let earlyStartHour = 4
    static let earlyEndHour = 7
    static let lateHour = 22
    static let deepDaySeconds = 4 * 3600
    static let marathonSeconds = 6 * 3600
    static let longBlockSeconds = 90 * 60
    static let smallestChallenge = 10 * 3600

    /// Every award the history earns. Team Goal can't be seen in the history (it depends on
    /// friends), so it's carried over from `kept`.
    static func earned(from sessions: [Session], kept: [AwardID: EarnedAward] = [:],
                       calendar: Calendar = .current) -> [AwardID: EarnedAward] {
        var result: [AwardID: EarnedAward] = [:]
        if let team = kept[.teamGoal] { result[.teamGoal] = team }
        let focus = sessions.filter { $0.seconds > 0 }.sorted { $0.end < $1.end }
        guard !focus.isEmpty else { return result }

        func once(_ id: AwardID, _ date: Date?) {
            if let date, result[id] == nil { result[id] = EarnedAward(date) }
        }
        func again(_ id: AwardID, _ date: Date) {
            if result[id] == nil { result[id] = EarnedAward(date) } else { result[id]?.add(date) }
        }

        once(.firstBlock, focus.first { $0.completed }?.end)
        once(.earlyBird, focus.first {
            let hour = calendar.component(.hour, from: $0.start)
            return hour >= earlyStartHour && hour < earlyEndHour
        }?.end)
        once(.nightOwl, focus.first {
            let hour = calendar.component(.hour, from: $0.start)
            return hour >= lateHour || hour < earlyStartHour
        }?.end)
        once(.together, focus.first { $0.withFriends }?.end)

        // Total hours: the block that crossed each line.
        var total = 0
        for session in focus {
            let before = total
            total += session.seconds
            for (id, hours) in [(AwardID.hours10, 10), (.hours100, 100), (.hours500, 500), (.hours1000, 1000)]
            where before < hours * 3600 && total >= hours * 3600 {
                once(id, session.end)
            }
        }

        // Days. A day counts when a block started on it, the same as the streak on the dashboard.
        var days: [Date: [Session]] = [:]
        for session in focus { days[calendar.startOfDay(for: session.start), default: []].append(session) }
        let sortedDays = days.keys.sorted()
        let firstEnd = { (day: Date) -> Date in days[day]!.map(\.end).min()! }

        for day in sortedDays {
            var sum = 0
            var deep: Date?
            var marathon: Date?
            for session in days[day]! {
                sum += session.seconds
                if deep == nil, sum >= deepDaySeconds { deep = session.end }
                if marathon == nil, sum >= marathonSeconds { marathon = session.end }
            }
            if let deep { again(.deepDay, deep) }
            if let marathon { again(.marathon, marathon) }
        }

        var run = 0
        var previous: Date?
        for day in sortedDays {
            if let previous, calendar.dateComponents([.day], from: previous, to: day).day == 1 { run += 1 } else { run = 1 }
            previous = day
            for (id, length) in [(AwardID.streak7, 7), (.streak30, 30), (.streak100, 100), (.streak365, 365)] where run == length {
                once(id, firstEnd(day))
            }
        }

        let daySet = Set(sortedDays)
        for day in sortedDays where calendar.component(.weekday, from: day) == 7 {
            if let sunday = calendar.date(byAdding: .day, value: 1, to: day), daySet.contains(sunday) {
                once(.weekend, firstEnd(sunday))
            }
        }

        var weeksSeen = Set<Date>()
        for day in sortedDays {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: day), weeksSeen.insert(week.start).inserted else { continue }
            let all = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
            if all.count == 7, all.allSatisfy(daySet.contains), let last = all.last { again(.perfectWeek, firstEnd(last)) }
        }

        // One block of 90 minutes, putting split parts back together.
        var blocks: [UUID: Int] = [:]
        for session in focus {
            let seconds: Int
            if let id = session.block {
                blocks[id, default: 0] += session.seconds
                seconds = blocks[id]!
            } else {
                seconds = session.seconds
            }
            if seconds >= longBlockSeconds { once(.longHaul, session.end) }
        }

        // The monthly challenge.
        let months = monthTotals(focus, calendar: calendar)
        for month in months.keys.sorted() {
            guard let goal = challengeGoal(for: month, totals: months, calendar: calendar) else { continue }
            var sum = 0
            for session in focus where calendar.isDate(session.start, equalTo: month, toGranularity: .month) {
                let before = sum
                sum += session.seconds
                if before < goal, sum >= goal { again(.challenge, session.end) }
            }
        }
        return result
    }

    /// Focus seconds per month, keyed by the first moment of the month.
    static func monthTotals(_ sessions: [Session], calendar: Calendar = .current) -> [Date: Int] {
        var totals: [Date: Int] = [:]
        for session in sessions where session.seconds > 0 {
            guard let month = calendar.dateInterval(of: .month, for: session.start)?.start else { continue }
            totals[month, default: 0] += session.seconds
        }
        return totals
    }

    /// The month's goal: a tenth more than your average over the three months before it,
    /// rounded up to the hour, and at least 10 hours. Nothing for your first month, since
    /// there's no average yet. Quiet months count as zero once you've started.
    static func challengeGoal(for month: Date, totals: [Date: Int], calendar: Calendar = .current) -> Int? {
        guard let start = totals.keys.min(), month > start else { return nil }
        var prior: [Int] = []
        for back in 1...3 {
            guard let earlier = calendar.date(byAdding: .month, value: -back, to: month), earlier >= start else { break }
            prior.append(totals[earlier] ?? 0)
        }
        guard !prior.isEmpty else { return nil }
        let average = Double(prior.reduce(0, +)) / Double(prior.count)
        let hours = Int((average * 1.1 / 3600).rounded(.up))
        return max(smallestChallenge, hours * 3600)
    }

    /// Awards that are new, or earned again, since `old`.
    static func newlyEarned(old: [AwardID: EarnedAward], new: [AwardID: EarnedAward]) -> [AwardID] {
        AwardID.allCases.filter { id in
            guard let now = new[id] else { return false }
            guard let before = old[id] else { return true }
            return now.count > before.count
        }
    }
}
