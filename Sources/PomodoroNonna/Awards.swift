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
    case firstBlock, earlyBird, nightOwl, weekend, together, comeback, workweek, fullSet, threeLists
    case hours10, hours50, hours100, hours250, hours500, hours1000, hours2500
    case streak7, streak30, streak100, streak365
    case deepDay, longHaul, teamGoal, challenge, marathon, perfectWeek
    case morningRoutine, personalBest, studyBuddy, blocks100

    var title: String {
        switch self {
        case .firstBlock: "First Block"
        case .earlyBird: "Early Bird"
        case .nightOwl: "Night Owl"
        case .weekend: "Weekend"
        case .together: "Together"
        case .comeback: "Comeback"
        case .workweek: "Workweek"
        case .fullSet: "Full Set"
        case .threeLists: "Three Subjects"
        case .hours10: "10 Hours"
        case .hours50: "50 Hours"
        case .hours100: "100 Hours"
        case .hours250: "250 Hours"
        case .hours500: "500 Hours"
        case .hours1000: "1,000 Hours"
        case .hours2500: "2,500 Hours"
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
        case .morningRoutine: "Morning Routine"
        case .personalBest: "Personal Best"
        case .studyBuddy: "Study Buddy"
        case .blocks100: "100 Blocks"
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
        case .comeback: "Focus again after 3 or more days away."
        case .workweek: "Focus on Monday to Friday of one week."
        case .fullSet: "Finish 4 blocks in a row, with breaks of 20 minutes or less."
        case .threeLists: "Focus on 3 different lists in one day."
        case .hours10: "Focus for 10 hours in total."
        case .hours50: "Focus for 50 hours in total."
        case .hours100: "Focus for 100 hours in total."
        case .hours250: "Focus for 250 hours in total."
        case .hours500: "Focus for 500 hours in total."
        case .hours1000: "Focus for 1,000 hours in total."
        case .hours2500: "Focus for 2,500 hours in total."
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
        case .morningRoutine: "Start a block before 9 in the morning on 5 days of one week."
        case .personalBest: "Focus more in a week than in any week before it."
        case .studyBuddy: "Focus with friends on 10 different days."
        case .blocks100: "Finish 100 focus blocks."
        }
    }

    var rarity: AwardRarity {
        switch self {
        case .firstBlock, .earlyBird, .nightOwl, .weekend, .together, .comeback, .workweek, .fullSet, .threeLists,
             .hours10, .hours50, .streak7: .common
        case .hours100, .hours250, .streak30, .deepDay, .longHaul, .teamGoal, .challenge,
             .morningRoutine, .personalBest, .studyBuddy, .blocks100: .rare
        case .hours500, .streak100, .marathon, .perfectWeek: .epic
        case .hours1000, .hours2500, .streak365: .legendary
        }
    }

    var series: AwardSeries {
        switch self {
        case .hours10, .hours50, .hours100, .hours250, .hours500, .hours1000, .hours2500: .hours
        case .streak7, .streak30, .streak100, .streak365: .streaks
        case .firstBlock, .earlyBird, .nightOwl, .weekend, .together, .comeback, .workweek, .fullSet, .threeLists: .moments
        case .deepDay, .longHaul, .teamGoal, .challenge, .marathon, .perfectWeek,
             .morningRoutine, .personalBest, .studyBuddy, .blocks100: .feats
        }
    }

    /// Awards that can be earned again, and show how many times.
    var repeats: Bool {
        switch self {
        case .deepDay, .teamGoal, .challenge, .marathon, .perfectWeek,
             .comeback, .workweek, .fullSet, .morningRoutine, .personalBest: true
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
        /// The list it was for, if any.
        var list: UUID? = nil
    }

    static let earlyStartHour = 4
    static let earlyEndHour = 7
    static let lateHour = 22
    static let deepDaySeconds = 4 * 3600
    static let marathonSeconds = 6 * 3600
    static let longBlockSeconds = 90 * 60
    static let smallestChallenge = 10 * 3600
    /// Days with no focus between two that count as coming back.
    static let comebackGap = 3
    /// The longest break between blocks that still keeps a set going.
    static let setBreakSeconds = 20 * 60
    static let setLength = 4
    static let morningEndHour = 9
    static let morningDays = 5
    static let buddyDays = 10
    /// A best week only counts once the week to beat has at least this much focus.
    static let smallestBestWeek = 3600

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
            for (id, hours) in [(AwardID.hours10, 10), (.hours50, 50), (.hours100, 100), (.hours250, 250),
                                (.hours500, 500), (.hours1000, 1000), (.hours2500, 2500)]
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

        // Coming back after days away.
        for (previous, day) in zip(sortedDays, sortedDays.dropFirst()) {
            if let gap = calendar.dateComponents([.day], from: previous, to: day).day, gap > comebackGap {
                again(.comeback, firstEnd(day))
            }
        }

        // Weeks: Monday to Friday, mornings, and beating your best week.
        var weekDays: [Date: [Date]] = [:]
        for day in sortedDays {
            if let week = calendar.dateInterval(of: .weekOfYear, for: day)?.start { weekDays[week, default: []].append(day) }
        }
        for week in weekDays.keys.sorted() {
            let all = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week) }
            let workdays = all.filter { (2...6).contains(calendar.component(.weekday, from: $0)) }
            if workdays.count == 5, workdays.allSatisfy(daySet.contains), let friday = workdays.max() {
                again(.workweek, firstEnd(friday))
            }
            let mornings = weekDays[week]!.compactMap { day -> Date? in
                days[day]!.filter {
                    let hour = calendar.component(.hour, from: $0.start)
                    return hour >= earlyStartHour && hour < morningEndHour
                }.map(\.end).min()
            }.sorted()
            if mornings.count >= morningDays { again(.morningRoutine, mornings[morningDays - 1]) }
        }
        var best = 0
        var weekTotal = 0
        var currentWeek: Date?
        var beaten = false
        for session in focus.sorted(by: { $0.start < $1.start }) {
            guard let week = calendar.dateInterval(of: .weekOfYear, for: session.start)?.start else { continue }
            if week != currentWeek {
                if currentWeek != nil { best = max(best, weekTotal) }
                currentWeek = week
                weekTotal = 0
                beaten = false
            }
            weekTotal += session.seconds
            if !beaten, best >= smallestBestWeek, weekTotal > best {
                beaten = true
                again(.personalBest, session.end)
            }
        }

        // Lists in a day, and days with friends.
        for day in sortedDays {
            var lists = Set<UUID>()
            for session in days[day]!.sorted(by: { $0.end < $1.end }) {
                guard let list = session.list, lists.insert(list).inserted, lists.count == 3 else { continue }
                once(.threeLists, session.end)
            }
        }
        let friendDays = sortedDays.compactMap { day in days[day]!.filter(\.withFriends).map(\.end).min() }.sorted()
        if friendDays.count >= buddyDays { once(.studyBuddy, friendDays[buddyDays - 1]) }

        // Whole blocks: 100 finished, and sets of 4 with short breaks.
        var merged: [(start: Date, end: Date, completed: Bool)] = []
        var mergedIndex: [UUID: Int] = [:]
        for session in focus.sorted(by: { $0.start < $1.start }) {
            if let id = session.block, let index = mergedIndex[id] {
                merged[index].end = max(merged[index].end, session.end)
                merged[index].completed = session.completed
            } else {
                if let id = session.block { mergedIndex[id] = merged.count }
                merged.append((session.start, session.end, session.completed))
            }
        }
        let finished = merged.filter(\.completed).map(\.end).sorted()
        if finished.count >= 100 { once(.blocks100, finished[99]) }
        var chain = 0
        var lastEnd: Date?
        var setDays = Set<Date>()
        for block in merged {
            if let lastEnd, block.start.timeIntervalSince(lastEnd) <= Double(setBreakSeconds), chain > 0 {
                chain = block.completed ? chain + 1 : 0
            } else {
                chain = block.completed ? 1 : 0
            }
            lastEnd = block.end
            if chain >= setLength, setDays.insert(calendar.startOfDay(for: block.start)).inserted {
                again(.fullSet, block.end)
            }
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
