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

/// A block starting at the given day and hour, `minutes` long.
func block(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, minutes: Int = 25, completed: Bool = true,
           friends: Bool = false, id: UUID? = nil) -> Awards.Session {
    let start = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    return Awards.Session(start: start, end: start.addingTimeInterval(Double(minutes * 60)), seconds: minutes * 60,
                          completed: completed, withFriends: friends, block: id)
}
func earned(_ sessions: [Awards.Session], kept: [AwardID: EarnedAward] = [:]) -> [AwardID: EarnedAward] {
    Awards.earned(from: sessions, kept: kept, calendar: calendar)
}

check(earned([]).isEmpty, "no history, no awards")

// Moments.
let early = earned([block(2026, 3, 4, 10, completed: false), block(2026, 3, 5, 9)])
check(early[.firstBlock]?.first == block(2026, 3, 5, 9).end, "First Block waits for a finished block")
check(earned([block(2026, 3, 4, 5)])[.earlyBird] != nil, "5 am is early")
check(earned([block(2026, 3, 4, 7)])[.earlyBird] == nil, "7 am isn't")
check(earned([block(2026, 3, 4, 3)])[.earlyBird] == nil, "3 am is late, not early")
check(earned([block(2026, 3, 4, 3)])[.nightOwl] != nil, "3 am counts for Night Owl")
check(earned([block(2026, 3, 4, 22)])[.nightOwl] != nil, "10 pm is late")
check(earned([block(2026, 3, 4, 21)])[.nightOwl] == nil, "9 pm isn't")
check(earned([block(2026, 3, 7, 10), block(2026, 3, 8, 10)])[.weekend]?.first == block(2026, 3, 8, 10).end,
      "Saturday then Sunday is a weekend, earned on Sunday")
check(earned([block(2026, 3, 8, 10), block(2026, 3, 14, 10)])[.weekend] == nil, "a Sunday then the next Saturday isn't")
check(earned([block(2026, 3, 4, 10, friends: true)])[.together] != nil, "a block with friends is Together")

// Hours.
let long = (0..<24).map { block(2026, 3, 1 + $0, 10, minutes: 30) }
check(earned(long)[.hours10]?.first == long[19].end, "10 hours is earned by the block that reaches it")
check(earned(long)[.hours100] == nil, "12 hours isn't 100")

// Streaks.
let week = (2...8).map { block(2026, 3, $0, 10) }
check(earned(week)[.streak7]?.first == week[6].end, "seven days in a row")
check(earned(Array(week.dropLast()))[.streak7] == nil, "six isn't seven")
var gap = week
gap.remove(at: 3)
gap.append(block(2026, 3, 9, 10))
check(earned(gap)[.streak7] == nil, "a missed day starts the count again")
check(earned(week)[.perfectWeek]?.count == 1, "Monday to Sunday is a perfect week")
check(earned((3...9).map { block(2026, 3, $0, 10) })[.perfectWeek] == nil, "Tuesday to Monday isn't")
let year = (0..<365).map { offset -> Awards.Session in
    let day = calendar.date(byAdding: .day, value: offset, to: calendar.date(from: DateComponents(year: 2025, month: 1, day: 1, hour: 9))!)!
    return Awards.Session(start: day, end: day.addingTimeInterval(1500), seconds: 1500, completed: true, withFriends: false, block: nil)
}
let yearAwards = earned(year)
check(yearAwards[.streak365] != nil && yearAwards[.streak100] != nil && yearAwards[.streak30] != nil, "a year earns every streak")
check(yearAwards[.perfectWeek]!.count == 51, "and a perfect week for each of the 51 full weeks in 2025")

// Days and blocks.
let deep = (0..<8).map { block(2026, 3, 4, 8 + $0, minutes: 30) }
check(earned(deep)[.deepDay]?.first == deep[7].end, "4 hours in a day is a Deep Day")
check(earned(Array(deep.dropLast()))[.deepDay] == nil, "3.5 hours isn't")
let twoDeep = deep + (0..<8).map { block(2026, 3, 6, 8 + $0, minutes: 30) }
check(earned(twoDeep)[.deepDay]?.count == 2, "Deep Day counts each day")
check(earned((0..<12).map { block(2026, 3, 4, 8 + $0, minutes: 30) })[.marathon] != nil, "6 hours in a day is a Marathon")
check(earned([block(2026, 3, 4, 9, minutes: 90)])[.longHaul] != nil, "a 90 minute block")
check(earned([block(2026, 3, 4, 9, minutes: 89)])[.longHaul] == nil, "89 minutes isn't")
let split = UUID()
check(earned([block(2026, 3, 4, 9, minutes: 50, id: split), block(2026, 3, 4, 10, minutes: 40, id: split)])[.longHaul] != nil,
      "the parts of a split block count together")
check(earned([block(2026, 3, 4, 9, minutes: 50), block(2026, 3, 4, 10, minutes: 40)])[.longHaul] == nil,
      "two separate blocks don't")

// Team Goal comes from the group, not the history.
let team = EarnedAward(block(2026, 3, 1, 9).end)
check(earned([block(2026, 3, 4, 9)], kept: [.teamGoal: team])[.teamGoal] == team, "Team Goal is kept")
check(earned([], kept: [.teamGoal: team])[.teamGoal] == team, "even with no history")

// Monthly challenge.
let jan = (0..<20).map { block(2026, 1, 1 + $0, 9, minutes: 60) }      // 20 hours
let febGoal = Awards.challengeGoal(for: calendar.date(from: DateComponents(year: 2026, month: 2, day: 1))!,
                                   totals: Awards.monthTotals(jan, calendar: calendar), calendar: calendar)
check(febGoal == 22 * 3600, "the goal is a tenth over the average, rounded up to the hour")
check(Awards.challengeGoal(for: calendar.date(from: DateComponents(year: 2026, month: 1, day: 1))!,
                           totals: Awards.monthTotals(jan, calendar: calendar), calendar: calendar) == nil,
      "no goal in your first month")
let febShort = (0..<21).map { block(2026, 2, 1 + $0, 9, minutes: 60) }
let febDone = (0..<22).map { block(2026, 2, 1 + $0, 9, minutes: 60) }
check(earned(jan + febShort)[.challenge] == nil, "21 hours misses a 22 hour goal")
check(earned(jan + febDone)[.challenge]?.first == febDone[21].end, "22 hours makes it")
let light = [block(2026, 1, 5, 9, minutes: 60)]
let lightGoal = Awards.challengeGoal(for: calendar.date(from: DateComponents(year: 2026, month: 3, day: 1))!,
                                     totals: Awards.monthTotals(light, calendar: calendar), calendar: calendar)
check(lightGoal == Awards.smallestChallenge, "a quiet month after starting still counts, and the goal is at least 10 hours")

// What's new.
let before = earned(week)
let after = earned(week + [block(2026, 3, 9, 22)])
check(Awards.newlyEarned(old: before, new: after) == [.nightOwl], "only the new award is new")
check(Awards.newlyEarned(old: earned(deep), new: earned(twoDeep)) == [.deepDay], "earning one again counts as new")
check(Awards.newlyEarned(old: after, new: after).isEmpty, "nothing new the second time")

print("awards-check: all checks passed")
