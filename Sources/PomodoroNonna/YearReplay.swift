import Foundation

/// "Your year in focus": the whole year (or the year so far) told as a few cards, like a
/// yearly wrap-up. Plain data in, plain data out, so it can be checked on its own.
struct YearReplay {
    struct Month: Identifiable {
        let month: Date
        let seconds: Int
        var id: Date { month }
    }

    struct Ranked {
        let name: String
        let seconds: Int
    }

    let year: Int
    /// January 1st of the year.
    let start: Date
    /// Where the numbers stop: the end of the year, or now if it isn't over.
    let end: Date
    let totalSeconds: Int
    let blockCount: Int
    let daysFocused: Int
    /// All twelve months, empty ones included.
    let months: [Month]
    let bestMonth: Month?
    let bestDay: (day: Date, seconds: Int)?
    /// Up to three lists, most time first.
    let topLists: [Ranked]
    let listCount: Int
    /// Share of the year's focus in the morning, afternoon and evening, 0 to 1.
    let timeShares: [WeekSummary.TimeOfDay: Double]
    let longestStreak: Int
    /// The last day of the longest streak.
    let streakEnd: Date?
    let longestBlock: (start: Date, seconds: Int)?
    let firstBlock: Date?

    /// Seconds of focus that started in each hour of the day, 0 to 23.
    let hours: [Int]
    /// Seconds of focus on each weekday, Sunday first (Calendar weekday 1 to 7).
    let weekdays: [Int]
    /// Every day with some focus, as the start of the day.
    let focusedDays: Set<Date>
    /// Days from January 1st to where the numbers stop.
    let daysInRange: Int
    /// Share of blocks that ran to the bell, among blocks where that's known.
    let finishRate: Double?
    /// Study-group friends, most time together first.
    let buddies: [Ranked]
    /// Blocks stopped before the bell, and the time in them.
    let endedEarlyCount: Int
    let endedEarlySeconds: Int
    /// The year before, for comparison.
    let lastYearSeconds: Int
    /// Share of the year's focus that happened on its busiest tenth of days.
    let busiestDaysShare: Double

    let moodCount: Int
    let moodAverage: Double?
    /// Pleasant, neutral and unpleasant check-ins as shares, 0 to 1.
    let moodMix: (pleasant: Double, neutral: Double, unpleasant: Double)
    let topFeelings: [String]
    /// The month with the brightest average, among months with at least three check-ins.
    let brightestMonth: Date?

    var hasFocus: Bool { totalSeconds > 0 }
    var averageBlock: Int { blockCount > 0 ? totalSeconds / blockCount : 0 }
    var peakHour: Int? { hours.contains { $0 > 0 } ? hours.indices.max { hours[$0] != hours[$1] ? hours[$0] < hours[$1] : $0 > $1 } : nil }
    /// Calendar weekday, 1 is Sunday.
    var bestWeekday: Int? { weekdays.contains { $0 > 0 } ? (weekdays.indices.max { weekdays[$0] != weekdays[$1] ? weekdays[$0] < weekdays[$1] : $0 > $1 }).map { $0 + 1 } : nil }
    /// Change on last year, as a fraction; nil without last year.
    var changeOnLastYear: Double? { lastYearSeconds > 0 ? Double(totalSeconds - lastYearSeconds) / Double(lastYearSeconds) : nil }
    /// Enough check-ins to say something about the year's moods without overreaching.
    var hasMoods: Bool { moodCount >= 5 }

    var bestTime: WeekSummary.TimeOfDay? {
        timeShares.max { $0.value != $1.value ? $0.value < $1.value : $0.key.rawValue > $1.key.rawValue }?.key
    }

    /// The year's rhythm in a sentence.
    var rhythm: String {
        guard let time = bestTime, let share = timeShares[time] else { return "" }
        let percent = Int((share * 100).rounded())
        if share < 0.45 { return "You spread your focus across the day. No time of day had more than \(percent)%." }
        switch time {
        case .morning: return "You're a morning person. \(percent)% of your focus was before noon."
        case .afternoon: return "You're an afternoon person. \(percent)% of your focus was in the afternoon."
        case .evening: return "You're a night owl. \(percent)% of your focus was after 5 pm."
        }
    }

    /// A sense of scale for the total, kept plain.
    var scale: String? {
        let hours = totalSeconds / 3600
        if hours >= 48 { return "That's more than \(hours / 24) full days of focus." }
        if hours >= 24 { return "That's more than a full day of focus." }
        return nil
    }

    /// The Replay shown for `date`: in December and the first two weeks of January the
    /// finished (or nearly finished) year, otherwise nil, so the year-so-far view is used.
    static func wrapUpYear(for date: Date, calendar: Calendar = .current) -> Int? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        if month == 12 { return year }
        if month == 1, day <= 14 { return year - 1 }
        return nil
    }

    static func calculate(blocks: [WeekSummary.Block], checkIns: [MoodCheckIn], year: Int,
                          now: Date = Date(), calendar: Calendar = .current) -> YearReplay {
        let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
        let yearEnd = calendar.date(byAdding: .year, value: 1, to: start) ?? now
        let end = min(yearEnd, max(start, now))
        let inYear = blocks.filter { $0.start >= start && $0.start < end && $0.seconds > 0 }
        let total = inYear.reduce(0) { $0 + $1.seconds }

        var byDay: [Date: Int] = [:]
        for block in inYear { byDay[calendar.startOfDay(for: block.start), default: 0] += block.seconds }
        let bestDay = byDay.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }

        let months: [Month] = (0..<12).compactMap { offset in
            guard let month = calendar.date(byAdding: .month, value: offset, to: start),
                  let next = calendar.date(byAdding: .month, value: 1, to: month) else { return nil }
            return Month(month: month, seconds: inYear.filter { $0.start >= month && $0.start < next }.reduce(0) { $0 + $1.seconds })
        }
        let bestMonth = months.filter { $0.seconds > 0 }.max { $0.seconds != $1.seconds ? $0.seconds < $1.seconds : $0.month > $1.month }

        var byList: [String: Int] = [:]
        for block in inYear { if let list = block.list, !list.isEmpty { byList[list, default: 0] += block.seconds } }
        let ranked = byList.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(3).map { Ranked(name: $0.key, seconds: $0.value) }

        var byTime: [WeekSummary.TimeOfDay: Int] = [:]
        for block in inYear { byTime[WeekSummary.TimeOfDay.of(block.start, calendar: calendar), default: 0] += block.seconds }
        let shares = total > 0 ? byTime.mapValues { Double($0) / Double(total) } : [:]

        // Consecutive days with any focus.
        var longest = 0, run = 0
        var streakEnd: Date?
        var previous: Date?
        for day in byDay.keys.sorted() {
            if let previous, calendar.date(byAdding: .day, value: 1, to: previous) == day { run += 1 } else { run = 1 }
            if run > longest { longest = run; streakEnd = day }
            previous = day
        }
        let longestBlock = inYear.max { $0.seconds != $1.seconds ? $0.seconds < $1.seconds : $0.start > $1.start }

        var hours = Array(repeating: 0, count: 24)
        var weekdays = Array(repeating: 0, count: 7)
        for block in inYear {
            hours[calendar.component(.hour, from: block.start)] += block.seconds
            weekdays[calendar.component(.weekday, from: block.start) - 1] += block.seconds
        }
        let known = inYear.compactMap(\.completed)
        let finishRate = known.count >= 5 ? Double(known.filter { $0 }.count) / Double(known.count) : nil
        var byBuddy: [String: Int] = [:]
        for block in inYear { for name in Set(block.studiedWith ?? []) where !name.isEmpty { byBuddy[name, default: 0] += block.seconds } }
        let buddies = byBuddy.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(3).map { Ranked(name: $0.key, seconds: $0.value) }
        let lastYearStart = calendar.date(byAdding: .year, value: -1, to: start) ?? start
        let lastYear = blocks.filter { $0.start >= lastYearStart && $0.start < start && $0.seconds > 0 }.reduce(0) { $0 + $1.seconds }
        let dayTotals = byDay.values.sorted(by: >)
        let busiestCount = max(1, dayTotals.count / 10)
        let busiestShare = total > 0 ? Double(dayTotals.prefix(busiestCount).reduce(0, +)) / Double(total) : 0
        let daysInRange = max(1, (calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1)

        let moods = checkIns.filter { $0.date >= start && $0.date < end }
        let moodAverage = moods.isEmpty ? nil : Double(moods.reduce(0) { $0 + $1.level }) / Double(moods.count)
        let count = Double(max(1, moods.count))
        let mix = (pleasant: Double(moods.filter { MoodScale.isPleasant($0.level) }.count) / count,
                   neutral: Double(moods.filter { $0.level == 4 }.count) / count,
                   unpleasant: Double(moods.filter { MoodScale.isUnpleasant($0.level) }.count) / count)
        var words: [String: Int] = [:]
        for checkIn in moods { for feeling in checkIn.feelings { words[feeling, default: 0] += 1 } }
        let feelings = words.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(3).map(\.key)
        var moodMonths: [Date: [Int]] = [:]
        for checkIn in moods {
            let month = calendar.dateInterval(of: .month, for: checkIn.date)?.start ?? checkIn.date
            moodMonths[month, default: []].append(checkIn.level)
        }
        let brightest = moodMonths.filter { $0.value.count >= 3 }
            .max { lhs, rhs in
                let a = Double(lhs.value.reduce(0, +)) / Double(lhs.value.count)
                let b = Double(rhs.value.reduce(0, +)) / Double(rhs.value.count)
                return a != b ? a < b : lhs.key > rhs.key
            }?.key

        return YearReplay(
            year: year, start: start, end: end, totalSeconds: total, blockCount: inYear.count, daysFocused: byDay.count,
            months: months, bestMonth: bestMonth, bestDay: bestDay.map { ($0.key, $0.value) },
            topLists: ranked, listCount: byList.count, timeShares: shares,
            longestStreak: longest, streakEnd: streakEnd,
            longestBlock: longestBlock.map { ($0.start, $0.seconds) },
            firstBlock: inYear.map(\.start).min(),
            hours: hours, weekdays: weekdays, focusedDays: Set(byDay.keys), daysInRange: max(daysInRange, byDay.count),
            finishRate: finishRate, buddies: buddies,
            endedEarlyCount: inYear.filter { $0.completed == false }.count,
            endedEarlySeconds: inYear.filter { $0.completed == false }.reduce(0) { $0 + $1.seconds }, lastYearSeconds: lastYear, busiestDaysShare: busiestShare,
            moodCount: moods.count, moodAverage: moodAverage, moodMix: mix, topFeelings: feelings,
            brightestMonth: brightest
        )
    }
}

// MARK: - The fun parts

extension YearReplay {
    /// A focus type for the year, picked from how the hours were spent.
    enum FocusType: String, CaseIterable {
        case earlyBird, nightOwl, deepDiver, sprinter, regular, closer, crammer, allRounder

        var title: String {
            switch self {
            case .earlyBird: "The Early Bird"
            case .nightOwl: "The Night Owl"
            case .deepDiver: "The Deep Diver"
            case .sprinter: "The Sprinter"
            case .regular: "The Regular"
            case .closer: "The Closer"
            case .crammer: "The Crammer"
            case .allRounder: "The All-Rounder"
            }
        }

        var line: String {
            switch self {
            case .earlyBird: "Most of your focus was done before noon."
            case .nightOwl: "Your best hours came after dark."
            case .deepDiver: "Long blocks, few breaks."
            case .sprinter: "Short blocks, and lots of them."
            case .regular: "You showed up on most days."
            case .closer: "You almost always ran to the bell."
            case .crammer: "Quiet stretches, then huge days."
            case .allRounder: "A bit of everything, at every hour."
            }
        }

        var symbol: String {
            switch self {
            case .earlyBird: "sunrise.fill"
            case .nightOwl: "moon.stars.fill"
            case .deepDiver: "arrow.down.to.line"
            case .sprinter: "hare.fill"
            case .regular: "calendar"
            case .closer: "checkmark.seal.fill"
            case .crammer: "bolt.fill"
            case .allRounder: "circle.hexagongrid.fill"
            }
        }
    }

    /// How strongly the year fits each type, 0 when it doesn't. The strongest wins.
    func typeScores() -> [FocusType: Double] {
        var scores: [FocusType: Double] = [:]
        let morning = timeShares[.morning] ?? 0, evening = timeShares[.evening] ?? 0
        if morning >= 0.5 { scores[.earlyBird] = 0.5 + morning }
        if evening >= 0.45 { scores[.nightOwl] = 0.55 + evening }
        if averageBlock >= 40 * 60 { scores[.deepDiver] = 0.6 + Double(averageBlock) / 7200 }
        if averageBlock > 0, averageBlock <= 20 * 60, blockCount >= 20 { scores[.sprinter] = 0.9 + Double(blockCount) / 2000 }
        let showedUp = Double(daysFocused) / Double(max(1, daysInRange))
        if showedUp >= 0.5, daysFocused >= 14 { scores[.regular] = 0.5 + showedUp }
        if let finishRate, finishRate >= 0.9, blockCount >= 20 { scores[.closer] = 0.5 + finishRate }
        if busiestDaysShare >= 0.35, daysFocused >= 10 { scores[.crammer] = 0.75 + busiestDaysShare }
        return scores
    }

    var focusType: FocusType {
        typeScores().max { $0.value != $1.value ? $0.value < $1.value : $0.key.rawValue > $1.key.rawValue }?.key ?? .allRounder
    }

    /// Three guesses for "how many hours?", one of them right, in a fixed order. Nil when
    /// the year is too small for the question to be fun.
    var hourGuesses: [Int]? {
        let hours = totalSeconds / 3600
        guard hours >= 5 else { return nil }
        let low = max(1, Int((Double(hours) * 0.55).rounded()))
        let high = Int((Double(hours) * 1.6).rounded())
        guard low < hours, high > hours else { return nil }
        // Where the right answer sits changes with the year, so it isn't always the middle.
        let choices = [low, hours, high]
        let shift = (year + hours) % 3
        return (0..<3).map { choices[($0 + shift) % 3] }
    }

    /// The total measured against everyday things, biggest first, at most two.
    var comparisons: [String] {
        let hours = Double(totalSeconds) / 3600
        var lines: [String] = []
        if hours >= 48 { lines.append("\(Int(hours / 24)) full days, around the clock") }
        else if hours >= 24 { lines.append("More than a full day, around the clock") }
        if hours >= 4 { lines.append("\(Int(hours / 2)) movies back to back") }
        if hours >= 16 { lines.append("\(Int(hours / 8)) full nights of sleep") }
        return Array(lines.prefix(2))
    }
}
