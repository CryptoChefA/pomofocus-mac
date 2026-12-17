import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(secondsFromGMT: 0)!
let now = Date(timeIntervalSince1970: 1_725_235_200)
let task = FocusTask(name: "Thesis", colorHex: "D7684D")
let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!

func session(at date: Date, seconds: Int, outcome: SessionOutcome = .completed) -> FocusSession {
    FocusSession(
        taskID: task.id,
        taskName: task.name,
        intention: "Work",
        note: "",
        startedAt: date,
        endedAt: date.addingTimeInterval(TimeInterval(seconds)),
        focusedSeconds: seconds,
        pausedSeconds: 0,
        plannedSeconds: 1_500,
        outcome: outcome,
        focusRating: 4
    )
}

let result = AnalyticsSnapshot.calculate(
    sessions: [session(at: yesterday, seconds: 1_500), session(at: now, seconds: 2_700)],
    tasks: [task],
    now: now,
    calendar: calendar
)
check(result.totalFocusSeconds == 4_200, "total focus seconds")
check(result.usedDays == 2, "usage-day count")
check(result.currentStreak == 2, "current streak")
check(result.longestStreak == 2, "longest streak")
check(result.taskTotals.first?.seconds == 4_200, "lifetime task total")
check(result.taskTotals.first?.sessionCount == 2, "task session count")

let ignored = AnalyticsSnapshot.calculate(
    sessions: [session(at: now, seconds: 900, outcome: .abandoned)],
    tasks: [task],
    now: now,
    calendar: calendar
)
check(ignored.totalFocusSeconds == 0, "abandoned time is ignored")
check(ignored.usedDays == 0, "abandoned day is ignored")

let legacySettings = try JSONDecoder().decode(NonnaSettings.self, from: Data("{}".utf8))
check(legacySettings.ambientSound == .off, "older settings default ambience to off")
check(legacySettings.ambientVolume == 0.32, "older settings receive the default ambience volume")
check(legacySettings.breathingEnabled, "older settings default to the guided breathing ritual")
check(legacySettings.overtimeReminderMinutes == 1, "older settings receive the one-minute overtime reminder")
check(legacySettings.overtimeFasterAfterMinutes == 10, "older settings get the 30-second reminder after 10 minutes over")

let legacyDisabledBreathing = try JSONDecoder().decode(
    NonnaSettings.self,
    from: Data("{\"breathingSeconds\":0}".utf8)
)
check(!legacyDisabledBreathing.breathingEnabled, "a disabled legacy breathing pause stays disabled")

var soundSettings = legacySettings
soundSettings.ambientSound = .rain
soundSettings.ambientVolume = 0.48
let decodedSoundSettings = try JSONDecoder().decode(
    NonnaSettings.self,
    from: JSONEncoder().encode(soundSettings)
)
check(decodedSoundSettings == soundSettings, "ambient settings survive a local JSON round trip")

var sessionWithImage = session(at: now, seconds: 1_500)
sessionWithImage.attachments = [
    SessionImageAttachment(fileName: "local-test.png", displayWidth: 312, caption: "Reference diagram")
]
let decodedSessionWithImage = try JSONDecoder().decode(
    FocusSession.self,
    from: JSONEncoder().encode(sessionWithImage)
)
check(decodedSessionWithImage == sessionWithImage, "session canvas metadata survives a JSON round trip")

let breakRecord = BreakSession(
    phase: .shortBreak,
    startedAt: now,
    endedAt: now.addingTimeInterval(420),
    restedSeconds: 420,
    pausedSeconds: 0,
    plannedSeconds: 300,
    wasSkipped: false
)
check(breakRecord.overtimeSeconds == 120, "break overtime is calculated separately")
let decodedBreakRecord = try JSONDecoder().decode(
    BreakSession.self,
    from: JSONEncoder().encode(breakRecord)
)
check(decodedBreakRecord == breakRecord, "break records survive a local JSON round trip")

let starterData = try JSONEncoder().encode(AppData.starter)
var legacyObject = try JSONSerialization.jsonObject(with: starterData) as! [String: Any]
legacyObject.removeValue(forKey: "breaks")
let legacyAppData = try JSONDecoder().decode(
    AppData.self,
    from: JSONSerialization.data(withJSONObject: legacyObject)
)
check(legacyAppData.breaks == nil, "older local databases load without break records")

check(!legacySettings.showCalendarEvents, "older settings keep the calendar overlay off")
check(legacySettings.hiddenCalendarIDs.isEmpty, "older settings hide no calendars")
check(legacySettings.overtimeAlert, "older settings turn the overtime alert on")

// Insights: 09:30–10:30 today (rated 4, 300s overtime) and 25 minutes yesterday (finished early, rated 2).
let morning = calendar.date(bySettingHour: 9, minute: 30, second: 0, of: now)!
let insightNow = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: now)!
var longSession = session(at: morning, seconds: 3_600)
longSession.focusRating = 4
var earlySession = session(at: calendar.date(byAdding: .day, value: -1, to: morning)!, seconds: 1_500, outcome: .finishedEarly)
earlySession.focusRating = 2
let skippedBreak = BreakSession(
    phase: .shortBreak,
    startedAt: morning.addingTimeInterval(3_600),
    endedAt: morning.addingTimeInterval(3_660),
    restedSeconds: 60,
    pausedSeconds: 0,
    plannedSeconds: 300,
    wasSkipped: true
)
var overtimeBreak = breakRecord
overtimeBreak.startedAt = morning.addingTimeInterval(4_000)
let insights = InsightsSnapshot.calculate(
    sessions: [longSession, earlySession, session(at: morning, seconds: 900, outcome: .abandoned)],
    breaks: [skippedBreak, overtimeBreak],
    dailyGoalMinutes: 60,
    range: .week,
    now: insightNow,
    calendar: calendar
)
check(insights.dayCount == 7, "seven-day range spans seven days")
check(insights.focusSeconds == 5_100, "insights ignore abandoned sessions")
check(insights.sessionCount == 2, "insight session count")
check(insights.activeDays == 2, "insight active days")
check(insights.goalHitDays == 1, "only the one-hour day meets a one-hour goal")
check(insights.hours[9].seconds == 3_300, "half of the long session plus the early one land in the 9 o'clock hour")
check(insights.hours[10].seconds == 1_800, "the other half lands in the 10 o'clock hour")
check(insights.hours.reduce(0) { $0 + $1.seconds } == 5_100, "hourly totals add up to the focus total")
check(insights.peakHour == 9, "peak hour")
check(insights.averageRating == 3, "average rating")
check(insights.hours[9].averageRating == 3, "rating by start hour")
check(insights.completionRate == 0.5, "completion rate")
check(insights.skippedBreakCount == 1, "skipped break count")
check(insights.breakSeconds == 480, "break seconds")
check(insights.averageBreakOvertimeSeconds == 120, "break overtime averages finished breaks only")
check(insights.averageFocusOvertimeSeconds == 2_100, "focus overtime per completed session")
check(insights.overtimeTrend.count == 1 && !insights.overtimeTrendIsWeekly, "short ranges bucket overtime by day")
check(insights.weekdays.count == 7 && insights.months.count == 6, "weekday and month series are complete")

let deepDive = DeepDiveSnapshot.calculate(
    sessions: [longSession, earlySession, session(at: morning, seconds: 900, outcome: .abandoned)],
    breaks: [skippedBreak, overtimeBreak],
    tasks: [task],
    dailyGoalMinutes: 60,
    range: .week,
    now: insightNow,
    calendar: calendar
)
check(deepDive.days.count == 7, "deep dive creates one point per range day")
check(deepDive.totalFocusSeconds == 5_100, "deep dive focus total")
check(deepDive.medianSessionSeconds == 2_550, "deep dive median session")
check(deepDive.completedCount == 1 && deepDive.earlyCount == 1 && deepDive.abandonedCount == 1, "deep dive outcome counts")
check(deepDive.totalBreakOvertimeSeconds == 120, "deep dive break overtime")
check(deepDive.skippedBreakCount == 1 && deepDive.breakOvertimeCount == 1, "deep dive break outcomes")
check(deepDive.deepSessionCount == 1, "deep dive identifies 50-minute blocks")
check(deepDive.tasks.first?.seconds == 5_100, "deep dive task allocation")
check((0...100).contains(deepDive.consistencyScore), "deep dive consistency score is bounded")

let emptyInsights = InsightsSnapshot.calculate(sessions: [], breaks: [], dailyGoalMinutes: 120, range: .all, now: insightNow, calendar: calendar)
check(emptyInsights.sessionCount == 0 && emptyInsights.dayCount == 1, "empty insights are safe")
check(emptyInsights.peakHour == nil && emptyInsights.weekChange == nil, "empty insights have no peaks")

let emptyDeepDive = DeepDiveSnapshot.calculate(
    sessions: [], breaks: [], tasks: [], dailyGoalMinutes: 120,
    range: .month, now: insightNow, calendar: calendar
)
check(emptyDeepDive.days.count == 30 && emptyDeepDive.totalFocusSeconds == 0, "empty deep dive is safe")


// A block that switched lists part-way is saved as two parts; it's one completed session.
let blockID = UUID()
var firstPart = session(at: now.addingTimeInterval(-7_200), seconds: 600)
firstPart.blockID = blockID
var secondPart = session(at: now.addingTimeInterval(-6_600), seconds: 900)
secondPart.blockID = blockID
var overtimeBlock = session(at: now.addingTimeInterval(-3_600), seconds: 2_100)   // 10 min past a 25 min plan
let earlyBlock = session(at: now.addingTimeInterval(-600), seconds: 300, outcome: .finishedEarly)
let split = AnalyticsSnapshot.calculate(sessions: [firstPart, secondPart, overtimeBlock, earlyBlock], tasks: [task], now: now, calendar: calendar)
check(split.completedSessions == 2, "a split block counts as one completed session")
check(split.endedEarlySessions == 1, "ended-early blocks are counted")
check(split.overtimeSeconds == 600, "overtime past the bell is reported")
check(split.totalFocusSeconds == 600 + 900 + 2_100 + 300, "total focus still counts every minute")

// Weekly totals: twelve weeks, oldest first, this week last.
let weekly = WeeklyTotals.calculate(
    sessions: [session(at: now, seconds: 1_500), firstPart, secondPart, earlyBlock,
               session(at: calendar.date(byAdding: .weekOfYear, value: -1, to: now)!, seconds: 3_000),
               session(at: calendar.date(byAdding: .weekOfYear, value: -3, to: now)!, seconds: 1_000),
               session(at: calendar.date(byAdding: .weekOfYear, value: -20, to: now)!, seconds: 9_999),
               session(at: now, seconds: 400, outcome: .abandoned)],
    now: now, calendar: calendar
)
check(weekly.weeks.count == 12, "twelve weeks")
check(weekly.thisWeek?.seconds == 1_500 + 600 + 900 + 300, "this week's focus, abandoned blocks left out")
check(weekly.thisWeek?.completed == 2 && weekly.thisWeek?.endedEarly == 1, "this week's blocks, split block once")
check(weekly.lastWeek?.seconds == 3_000, "last week's focus")
let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)!.start
let lastWeekEarly = session(at: calendar.date(byAdding: .weekOfYear, value: -1, to: weekStart)!.addingTimeInterval(60), seconds: 700)
let lastWeekLate = session(at: calendar.date(byAdding: .weekOfYear, value: -1, to: now)!.addingTimeInterval(3_600), seconds: 800)
let toDate = WeeklyTotals.calculate(sessions: [lastWeekEarly, lastWeekLate], now: now, calendar: calendar)
check(toDate.lastWeekToDateSeconds == 700, "last week is compared up to the same point in the week")
check(weekly.averageSeconds == (3_000 + 1_000) / 2, "average uses finished weeks with focus only")
check(weekly.weeks.reduce(0) { $0 + $1.seconds } == 3_300 + 3_000 + 1_000, "older weeks are left out")
check(zip(weekly.weeks, weekly.weeks.dropFirst()).allSatisfy { $0.start < $1.start }, "weeks run oldest first")
check(WeeklyTotals.calculate(sessions: [], now: now, calendar: calendar).averageSeconds == nil, "no average without data")


// Peak hours: judged by how blocks went, not just minutes.
func block(hour: Int, day: Int, minutes: Int, planned: Int = 25, outcome: SessionOutcome = .completed, rating: Int?) -> FocusSession {
    var s = session(at: calendar.date(bySettingHour: hour, minute: 10, second: 0,
                                      of: calendar.date(byAdding: .day, value: -day, to: now)!)!, seconds: minutes * 60, outcome: outcome)
    s.plannedSeconds = planned * 60
    s.focusRating = rating
    return s
}
var mornings: [FocusSession] = (1...5).map { block(hour: 9, day: $0, minutes: 25, rating: 4) }
mornings += (1...3).map { block(hour: 10, day: $0, minutes: 25, rating: 5) }
// Late nights: more minutes in total, but cut short and restless.
let nights = (1...6).map { block(hour: 22, day: $0, minutes: 18, outcome: .finishedEarly, rating: 2) }
let peak = PeakHours.calculate(sessions: mornings + nights, now: now, calendar: calendar)
check(peak.hasEnoughData, "fourteen blocks are enough to name a peak")
check(peak.best?.start == 9 && peak.best?.end == 11, "the best stretch is the finished, focused mornings (got \(String(describing: peak.best)))")
check(peak.hardest?.start == 21 || peak.hardest?.start == 22, "late, restless blocks are the hardest stretch")
check(peak.hours[22].finishRate == 0 && peak.hours[9].finishRate == 1, "finish rates per hour")
check(peak.best?.finished == 8 && peak.best?.blocks == 8, "the best stretch counts its finished blocks")
// Two stretches about as good: neither is called the best, but a clearly weak one is named.
var even = (1...6).map { block(hour: 9, day: $0, minutes: 25, rating: 4) }
even += (1...6).map { block(hour: 14, day: $0, minutes: 25, rating: 4) }
even += (1...6).map { block(hour: 20, day: $0, minutes: 15, outcome: .finishedEarly, rating: 2) }
let level = PeakHours.calculate(sessions: even, now: now, calendar: calendar)
check(level.hasEnoughData && level.best == nil, "no best stretch when two are level (got \(String(describing: level.best)))")
check(level.hardest?.start == 19 || level.hardest?.start == 20, "the weak evening is still named")
// A few perfect early blocks don't make the best stretch.
let dawn = (1...4).map { block(hour: 6, day: $0, minutes: 25, rating: 5) }
let fewGreat = PeakHours.calculate(sessions: mornings + nights + dawn, now: now, calendar: calendar)
check(fewGreat.best?.start == 9, "four perfect blocks don't beat eight good ones")
let thin = PeakHours.calculate(sessions: Array(mornings.prefix(3)), now: now, calendar: calendar)
check(!thin.hasEnoughData && thin.best == nil, "too few blocks to say anything")
// Best day, time and length. Blocks on every day for eight weeks; `good` decides how each went.
func eightWeeks(_ good: (_ weekday: Int, _ hour: Int, _ nth: Int) -> Bool) -> [FocusSession] {
    var made: [FocusSession] = []
    for day in 1...56 {
        let weekday = calendar.component(.weekday, from: calendar.date(byAdding: .day, value: -day, to: now)!)
        for (nth, hour) in [9, 10, 11, 14, 15, 16].enumerated() {
            let well = good(weekday, hour, nth)
            made.append(block(hour: hour, day: day, minutes: well ? 30 : 20, planned: 30,
                              outcome: well ? .completed : .finishedEarly, rating: well ? 4 : 2))
        }
    }
    return made
}
func studied(_ good: (Int, Int, Int) -> Bool) -> BestStudyTime? {
    BestStudyTime.calculate(sessions: eightWeeks(good), now: now, calendar: calendar)
}
let wednesdays = studied { weekday, hour, _ in weekday == 4 || hour < 11 }
check(wednesdays?.day.weekday == 4 && wednesdays?.day.isClear == true, "a day that goes better is named, clearly")
check(wednesdays?.time.window.start == 9 && wednesdays?.time.isClear == true, "so is a time")
let samePeak = PeakHours.calculate(sessions: eightWeeks { weekday, hour, _ in weekday == 4 || hour < 11 }, now: now, calendar: calendar)
check(wednesdays?.time.window == samePeak.best, "the time is the one Peak hours names")
check(wednesdays?.day.close == [], "no other day is close to it")
let thinFriday = eightWeeks { weekday, _, nth in weekday == 4 || weekday == 6 || nth > 3 }
    .filter { calendar.component(.weekday, from: $0.startedAt) != 6 || calendar.component(.hour, from: $0.startedAt) == 9 }
let tied = BestStudyTime.calculate(sessions: thinFriday, now: now, calendar: calendar)
check(tied?.day.weekday == 4, "a day with many good blocks beats one with a few (got \(String(describing: tied?.day.weekday)))")
let tires = studied { _, _, nth in nth < 4 }
check(tires?.length.hours == 2 && tires?.length.drops == true && tires?.length.isClear == true,
      "focus that fades after two hours (got \(String(describing: tires?.length.hours)))")
let same = studied { _, _, _ in true }
check(same?.day.isClear == false && same?.time.isClear == false && same?.length.drops == false, "nothing is clear when every block goes the same")
check(same?.factors.allSatisfy { !$0.isClear } == true, "nor is anything else")
check(BestStudyTime.calculate(sessions: mornings + nights, now: now, calendar: calendar) == nil, "nothing to say before 20 blocks")
check(13.clockHourLabel == "1 PM" && 0.clockHourLabel == "12 AM" && 12.clockHourLabel == "12 PM", "hour labels")

// Averages and records: a 60-minute block split across two lists counts as one block.
let splitID = UUID()
var firstHalf = session(at: now, seconds: 1_800)
firstHalf.blockID = splitID
var secondHalf = session(at: now.addingTimeInterval(1_800), seconds: 1_800)
secondHalf.blockID = splitID
var early = session(at: yesterday, seconds: 600, outcome: .finishedEarly)
early.focusRating = 2
let lastWeek = calendar.date(byAdding: .day, value: -40, to: now)!
let old = session(at: lastWeek, seconds: 3_000)
let rest = BreakSession(phase: .shortBreak, startedAt: now, endedAt: now.addingTimeInterval(300), restedSeconds: 300,
                        pausedSeconds: 0, plannedSeconds: 300, wasSkipped: false)
let skipped = BreakSession(phase: .shortBreak, startedAt: now, endedAt: now, restedSeconds: 0,
                           pausedSeconds: 0, plannedSeconds: 300, wasSkipped: true)
let mix = [firstHalf, secondHalf, early, old]
let averages = FocusAverages.calculate(sessions: mix, breaks: [rest, skipped], calendar: calendar)
check(averages.perFocusDay == 7_200 / 3, "focus per day with focus (got \(String(describing: averages.perFocusDay)))")
check(averages.blockLength == 7_200 / 3, "a split block counts once for block length")
check(averages.blocksPerDay == 1, "blocks per day")
check(averages.finishRate.map { abs($0 - 2.0 / 3.0) < 0.001 } == true, "finish rate")
check(averages.rating.map { abs($0 - 10.0 / 3.0) < 0.001 } == true, "average rating")
check(averages.breakLength == 300, "skipped breaks are left out of break length")
let recent = FocusAverages.calculate(sessions: mix, breaks: [], since: calendar.date(byAdding: .day, value: -30, to: now), calendar: calendar)
check(recent.blocksPerDay == 1 && recent.perFocusDay == 4_200 / 2, "the last 30 days leave out older blocks")
check(recent.breakLength == nil, "no breaks, no break average")
check(FocusAverages.calculate(sessions: [], breaks: []) == FocusAverages(), "no data, no averages")
let records = FocusRecords.calculate(sessions: mix, calendar: calendar)
check(records.bestDay?.seconds == 3_600, "best day")
check(records.longestBlock?.seconds == 3_600, "the longest block joins a split block")
check(records.blocksInADay == 1, "most blocks in a day")
check(records.bestWeek.map { $0.seconds >= 3_600 } == true, "best week")

// Focus quality on the rating scale.
func rated(_ day: Int, _ rating: Int?, minutes: Int = 30) -> FocusSession {
    var made = session(at: calendar.date(byAdding: .day, value: -day, to: now)!.addingTimeInterval(36_000), seconds: minutes * 60)
    made.focusRating = rating
    return made
}
let endOfDay = now.addingTimeInterval(80_000)
check(FocusQuality.calculate(sessions: (0..<4).map { rated($0, 5) }, days: 7, now: endOfDay, calendar: calendar) == nil, "four ratings aren't enough")
let ratedWeeks = [4, 5, 4, 2, 4].enumerated().map { rated($0.offset, $0.element) } + [rated(5, nil, minutes: 90)] + (7..<13).map { rated($0, 3) }
let quality = FocusQuality.calculate(sessions: ratedWeeks, days: 7, now: endOfDay, calendar: calendar)
check(quality?.word == "Focused" && quality?.ratedCount == 5, "the average names the word, and unrated blocks are left out")
check(quality?.goodSeconds == 7_200 && quality?.ratedSeconds == 9_000, "time in good blocks")
check(quality?.trend == "Better than the 7 days before", "against the week before: \(quality?.trend ?? "none")")
check(FocusQuality.calculate(sessions: ratedWeeks, days: nil, now: endOfDay, calendar: calendar)?.trend == nil, "all time has nothing before it")
check([1.0, 1.5, 2.4, 3, 4.4, 4.5, 5].map(FocusQuality.word) == ["Scattered", "Restless", "Restless", "Steady", "Focused", "Flow", "Flow"], "words follow the rating buttons")

var oneAnswer = (0..<6).map { rated($0, nil) }
FocusSession.rate(oneAnswer[0].id, along: oneAnswer.map(\.id), rating: 5, reason: nil, in: &oneAnswer)
check(FocusQuality.calculate(sessions: oneAnswer, days: 7, now: endOfDay, calendar: calendar) == nil, "one answer for six blocks isn't six ratings")
let mixed = FocusQuality.calculate(sessions: ratedWeeks + oneAnswer, days: 7, now: endOfDay, calendar: calendar)
check(mixed?.ratedCount == 6 && mixed?.ratedSeconds == 9_000 + 6 * 1_800, "it counts once, with all of its time")

// The plain-language summary.
let noon = now.addingTimeInterval(43_200)
func dayAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: noon)!.addingTimeInterval(-7_200) }
func summary(_ sessions: [FocusSession], _ breaks: [BreakSession] = []) -> [FocusSummary.Line.Kind: String] {
    let lines = FocusSummary.calculate(sessions: sessions, breaks: breaks, goalMinutes: 120, now: noon, calendar: calendar).lines
    return Dictionary(uniqueKeysWithValues: lines.map { ($0.kind, $0.text) })
}
func rest(_ day: Int, over: Int) -> BreakSession {
    BreakSession(phase: .shortBreak, startedAt: dayAgo(day), endedAt: dayAgo(day).addingTimeInterval(TimeInterval(300 + over)),
                 restedSeconds: 300 + over, pausedSeconds: 0, plannedSeconds: 300, wasSkipped: false)
}
check(summary([]).isEmpty, "no history, no summary")
check(summary([session(at: dayAgo(1), seconds: 1_500)]).keys.contains(.finishing) == false, "one block isn't enough to say how they go")
let steadyWeeks = (0..<14).map { session(at: dayAgo($0), seconds: $0 < 7 ? 3_600 : 1_800) }
let steady = summary(steadyWeeks)
check(steady[.time] == "You focused for 7 hours in the last 7 days, 3 hours 30 minutes more than the 7 days before.", "time against the week before: \(steady[.time] ?? "none")")
check(steady[.days] == "You focused on 14 of the last 14 days.", "days focused: \(steady[.days] ?? "none")")
check(steady[.finishing]?.hasPrefix("You finish nearly all of your blocks, 14 of 14") == true, "finishing: \(steady[.finishing] ?? "none")")
check(steady[.breaks] == nil && steady[.next] == nil, "no breaks and nothing to fix, so neither line shows")
let lateBreaks = summary(steadyWeeks, (0..<10).map { rest($0, over: $0 < 5 ? 600 : 0) })
check(lateBreaks[.breaks] == "5 of your last 10 breaks ran more than 5 minutes over.", "late breaks: \(lateBreaks[.breaks] ?? "none")")
check(lateBreaks[.next]?.hasPrefix("Try starting your next block") == true, "late breaks are the thing to try")
let oneForgotten = summary(steadyWeeks, (0..<10).map { rest($0, over: $0 == 0 ? 20_000 : 0) })
check(oneForgotten[.next] == nil, "one forgotten break timer doesn't become advice")

print("Analytics and settings checks passed")
