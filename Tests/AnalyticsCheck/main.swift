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

print("Analytics and settings checks passed")
