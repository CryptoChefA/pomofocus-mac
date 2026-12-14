import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "UTC")!
let start = calendar.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 9))!
func morning(_ n: Int) -> Date { start.addingTimeInterval(Double(n) * 86_400) }
extension PackState {
    @discardableResult
    mutating func focus(_ minutes: Double, planned: Double? = nil, day n: Int = 0) -> Int {
        add(focused: Int(minutes * 60), planned: Int((planned ?? minutes) * 60), on: morning(n), calendar: calendar).filter(\.won).count
    }
    /// The same packs apart from the ids they were given.
    var contents: [String] { waiting.map(\.itemID) }
}

check(Set(PackItem.all.map(\.id)).count == PackItem.all.count, "every item has its own id")
check(PackItem.all.allSatisfy { $0.kind == .chime ? $0.hexes.isEmpty : $0.hexes.count == 3 }, "colours are there for what needs them")
check(AwardRarity.legendary > .common && Set(PackItem.all.map(\.rarity)).count == 4, "all four rarities are in there")

// The failsafe: the same minutes give exactly the same packs, however they're cut up.
for seed in UInt64(1)...200 {
    var whole = PackState(seed: seed), sliced = whole, spammed = whole
    for n in 0..<10 {
        for _ in 0..<4 { whole.focus(50, day: n) }
        for _ in 0..<200 { sliced.focus(1, day: n) }
        for _ in 0..<200 { spammed.focus(1, day: n); for _ in 0..<5 { spammed.focus(0, planned: 25, day: n) } }
    }
    check(whole.contents == sliced.contents && whole.chance == sliced.chance, "one minute sessions earn the same as long ones")
    check(whole.contents == spammed.contents && whole.chance == spammed.chance, "starting and ending at once earns nothing")
}
var quick = PackState(seed: 7)
for _ in 0..<5000 { quick.focus(0, planned: 25) }
check(quick == { var s = PackState(seed: 7); s.focus(0, planned: 25); return s }(), "5,000 instant sessions change nothing")
var seconds = PackState(seed: 7)
for _ in 0..<299 { _ = seconds.add(focused: 5, planned: 1500, on: start, calendar: calendar) }
check(seconds.misses == 0 && seconds.waiting.isEmpty && seconds.secondsToRoll == 5, "299 five-second sessions aren't a roll")

// A timer left running, and a very long day.
var left = PackState(seed: 3)
left.focus(600, planned: 25)
check(left.secondsToRoll == PackState.secondsPerRoll && left.misses + left.waiting.count == 1, "time past the bell doesn't add")
var long = PackState(seed: 3), limit = PackState(seed: 3)
for _ in 0..<20 { long.focus(60) }
for _ in 0..<8 { limit.focus(60) }
check(long.contents == limit.contents && long.chance == limit.chance, "nothing past 8 hours in a day")

// Closing and opening the app can't change a roll.
var before = PackState(seed: 99)
before.focus(50)
var reopened = try! JSONDecoder().decode(PackState.self, from: JSONEncoder().encode(before))
for n in 1..<30 { before.focus(50, day: n); reopened.focus(50, day: n) }
check(before.contents == reopened.contents, "the same rolls after reopening")

// Chances rise until a pack comes, then start again.
var rising = PackState(seed: 12)
var last = rising.chance, sawWin = false
for n in 0..<400 where !rising.left.isEmpty {
    let won = rising.focus(25, day: n)
    check(won == 1 ? rising.chance == PackState.firstChance : rising.chance > last, "a miss raises the chance, a pack resets it")
    last = rising.chance; sawWin = sawWin || won == 1
}
check(sawWin, "packs do come")

// Never a duplicate, and it ends when everything's found.
var full = PackState(seed: 5)
while full.give(.focus) {}
check(full.waiting.count == PackItem.all.count && Set(full.contents).count == PackItem.all.count, "every item once")
while let pack = full.waiting.first { check(full.open(pack.id) != nil, "each one opens") }
check(full.owned.count == PackItem.all.count && full.left.isEmpty && full.focus(50) == 0, "then there are no more")
check(full.open(UUID()) == nil, "a pack can't be opened twice")

// Tiers.
var tiers = PackState(seed: 5)
let fall = morning(0), winter = morning(122)
check(tiers.reached(tier: 2, season: fall) == 1, "placement gives one")
check(tiers.reached(tier: 2, season: fall) == 0, "once")
check(tiers.reached(tier: 4, season: fall) == 2, "one for each tier passed")
check(tiers.reached(tier: 3, season: fall) == 0 && tiers.reached(tier: 4, season: fall) == 0, "falling back and returning gives nothing")
check(tiers.reached(tier: 1, season: winter) == 1, "a new season starts again")
check(tiers.metChallenge(month: fall) && !tiers.metChallenge(month: fall) && tiers.metChallenge(month: winter), "one a month for the challenge")

// How often, and how rare.
var rolls = 0, wins = 0
var found: [AwardRarity: Int] = [:]
for seed in UInt64(1)...4000 {
    var state = PackState(seed: seed &* 7919)
    var n = 0
    while state.waiting.isEmpty { state.focus(25, day: n); n += 1; rolls += 1 }
    wins += 1
    found[PackItem.named(state.contents[0])!.rarity, default: 0] += 1
}
let hours = Double(rolls) / Double(wins) * 25 / 60
print(String(format: "a pack every %.1f hours of focus, on average", hours))
for (rarity, share) in PackState(seed: 1).odds {
    let seen = Double(found[rarity] ?? 0) / Double(wins)
    print("\(rarity.title): \(Int((share * 100).rounded()))% stated, \(String(format: "%.1f", seen * 100))% over \(wins) packs")
    check(abs(seen - share) < 0.025, "\(rarity.title) comes as often as it says")
}
check(hours > 3 && hours < 6, "a few hours a pack")

print("Pack checks passed")
