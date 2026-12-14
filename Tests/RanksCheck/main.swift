import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "UTC")!
calendar.firstWeekday = 2

func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 9) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
}
func block(_ start: Date, _ minutes: Int = 25, planned: Int? = nil, finished: Bool = true, abandoned: Bool = false) -> Ranks.Block {
    Ranks.Block(start: start, seconds: minutes * 60, planned: (planned ?? minutes) * 60, finished: finished, abandoned: abandoned)
}
func standing(_ blocks: [Ranks.Block], _ now: Date) -> RankStanding { Ranks.standing(blocks, now: now, calendar: calendar) }

// The ladder.
check(Rank(points: 0).title == "Copper V", "the ladder starts at Copper V")
check(Rank(points: 399).title == "Copper V" && Rank(points: 400).title == "Copper IV", "a division is crossed on the point")
check(Rank(points: RankTier.gold.start).title == "Gold V", "a tier starts at V")
check(Rank(points: RankTier.gold.start - 1).title == "Silver I", "and the one under it ends at I")
check(Rank(points: RankTier.champion.start - 1).title == "Diamond I", "Diamond I is the last division")
check(Rank(points: RankTier.champion.start + 99_999).title == "Champion", "Champion is the top")
check(Rank.champion.next == nil && Rank(index: 0).previous == nil, "the ladder has ends")
for index in 0...Rank.champion.index {
    check(Rank(points: Rank(index: index).start).index == index, "step \(index) starts where it says")
}
check(zip(RankTier.allCases.dropLast(), RankTier.allCases.dropLast().dropFirst()).allSatisfy { $0.pointsPerDivision < $1.pointsPerDivision },
      "every tier asks for more")

// Seasons.
let fall = RankSeason.containing(date(2026, 12, 13), calendar: calendar)
check(fall.start == date(2026, 9, 1, 0) && fall.end == date(2027, 1, 1, 0), "fall is September to December")
check(fall.title(calendar: calendar) == "Fall 2026", "named by its season")
check(RankSeason.containing(date(2027, 1, 1, 0), calendar: calendar).title(calendar: calendar) == "Winter 2027", "then winter")

// Points.
check(Ranks.points(for: block(date(2026, 9, 1), 25), before: 3600) == 30, "25 finished minutes: 25 and a fifth more")
check(Ranks.points(for: block(date(2026, 9, 1), 25), before: 0) == 45, "the day's first 25 minutes add 15")
check(Ranks.points(for: block(date(2026, 9, 1), 20, planned: 25, finished: false), before: 3600) == 20, "ended early keeps its minutes")
check(Ranks.points(for: block(date(2026, 9, 1), 5, planned: 25, finished: false), before: 3600) == -10, "given up early costs")
check(Ranks.points(for: block(date(2026, 9, 1), 0, planned: 25, finished: false, abandoned: true), before: 0) == -15, "abandoned costs")
check(Ranks.points(for: block(date(2026, 9, 1), 60), before: 6 * 3600) == 36, "past 6 hours counts for half")
check(Ranks.points(for: block(date(2026, 9, 1), 60), before: 8 * 3600) == 0, "past 8 hours counts for nothing")

// Placement.
let nine = (0..<9).map { block(date(2026, 9, 1 + $0)) }
check(standing(nine, date(2026, 10, 1)).rank == nil && standing(nine, date(2026, 10, 1)).placed == 9, "nine blocks isn't placed")
let ten = nine + [block(date(2026, 9, 10))]
check(standing(ten, date(2026, 10, 1)).rank != nil, "ten is")
check(standing(nine + [block(date(2026, 9, 10), 5)], date(2026, 10, 1)).rank == nil, "a 5 minute block doesn't count for placement")
check(standing(nine + [block(date(2026, 9, 10), 20, planned: 25, finished: false)], date(2026, 10, 1)).rank == nil, "nor one ended early")
let huge = (0..<10).map { block(date(2026, 9, 1 + $0), 400) }
check(standing(huge, date(2026, 10, 1)).rank?.title == "Gold V", "placement can't go past Gold V")

// Giving up never loses a tier; days off cost nothing.
let quits = (0..<40).map { block(date(2026, 9, 12).addingTimeInterval(Double($0) * 600), 0, planned: 25, finished: false, abandoned: true) }
check(standing(huge + quits, date(2026, 10, 1)).rank?.title == "Gold V", "a tier is kept")
check(standing(ten, date(2026, 9, 11)).points == standing(ten, date(2026, 12, 30)).points, "days off cost nothing")

// A new season: placed again, with a head start.
let newYear = standing(huge, date(2027, 1, 2))
check(newYear.rank == nil && newYear.placed == 0 && newYear.lastSeason?.title == "Gold V", "a new season starts with placement")
let tenMore = (0..<10).map { block(date(2027, 1, 2 + $0)) }
check(standing(huge + tenMore, date(2027, 2, 1)).points! > standing(tenMore, date(2027, 2, 1)).points!, "last season gives a head start")
check(standing(huge + (0..<10).map { block(date(2027, 5, 2 + $0)) }, date(2027, 6, 1)).lastSeason == nil, "a season away carries nothing")

// How hard it is: a whole season at a steady pace, six days a week, in 50 minute blocks.
func season(_ weekly: Double) -> Rank {
    var blocks: [Ranks.Block] = []
    var owed = 0.0
    for day in 0..<122 {
        let start = date(2026, 9, 1, 8).addingTimeInterval(Double(day) * 86_400)
        guard calendar.component(.weekday, from: start) != 1 else { continue }
        owed += weekly * 60 / 6
        var at = start
        while owed >= 50 { blocks.append(block(at, 50)); at += 3600; owed -= 50 }
    }
    return standing(blocks, date(2026, 12, 31, 23)).rank!
}
for hours in [3.0, 5, 8, 10, 13, 15, 20, 25, 30, 35, 40] {
    print("\(Int(hours)) h a week: \(season(hours).title), top \(StudyComparison.topPercent(hours))%")
}
check(season(5).tier <= .silver, "5 hours a week doesn't reach Gold")
check(season(13).tier <= .platinum, "an average student doesn't finish past Platinum")
check(season(25).tier < .champion, "25 hours a week isn't Champion")
check(season(35).tier == .champion, "35 is")
for tier in RankTier.allCases where tier > .copper {
    let hours = Double(tier.weeklyHours)
    check(season(hours).tier == tier, "\(tier.weeklyHours) hours a week ends in \(tier.title), was \(season(hours).title)")
    if hours >= 6 { check(season(hours - 1).tier < tier, "an hour less doesn't reach \(tier.title)") }
}

// The comparison.
check(abs(StudyComparison.shares.reduce(0, +) - 1) < 1e-9, "the survey's groups add up")
check(StudyComparison.topPercent(0) == 100, "no study is no comparison")
check(StudyComparison.topPercent(20) == 24, "20 hours is the top 24%")
check(StudyComparison.topPercent(31) == StudyComparison.topPercent(90) && StudyComparison.topPercent(90) == 7, "it stops at the survey's last group")
check((0..<60).allSatisfy { StudyComparison.shareAbove(Double($0) / 2) >= StudyComparison.shareAbove(Double($0 + 1) / 2) }, "more study never ranks lower")
check(StudyComparison.median > 12 && StudyComparison.median < 15, "the middle student studies 12 to 15 hours")
check(StudyComparison.weeklyHours([block(date(2026, 9, 1))], now: date(2026, 9, 3), calendar: calendar) == nil, "nothing to say in the first week")
let steady = (0..<60).map { block(date(2026, 9, 1 + 0).addingTimeInterval(Double($0) * 86_400), 60) }
check(abs(StudyComparison.weeklyHours(steady, now: date(2026, 10, 30, 12), calendar: calendar)! - 7) < 0.3, "an hour a day is seven a week")

print("Rank checks passed")
