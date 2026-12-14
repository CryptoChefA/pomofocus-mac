import Foundation

/// The ranks, lowest first. Champion has no divisions.
enum RankTier: Int, CaseIterable, Comparable, Codable, Sendable {
    case copper, bronze, silver, gold, platinum, emerald, diamond, champion

    var title: String {
        switch self {
        case .copper: "Copper"
        case .bronze: "Bronze"
        case .silver: "Silver"
        case .gold: "Gold"
        case .platinum: "Platinum"
        case .emerald: "Emerald"
        case .diamond: "Diamond"
        case .champion: "Champion"
        }
    }

    /// Points to climb one division. Each tier asks for more than the one under it.
    var pointsPerDivision: Int {
        switch self {
        case .copper: 400
        case .bronze: 700
        case .silver: 1100
        case .gold: 1500
        case .platinum: 1650
        case .emerald: 1850
        case .diamond: 2000
        case .champion: 0
        }
    }

    /// Hours of focus a week, from the first day of a season to the last, that get you here.
    /// Tests/RanksCheck plays the seasons out and holds these to it.
    var weeklyHours: Int {
        switch self {
        case .copper: 0
        case .bronze: 1
        case .silver: 2
        case .gold: 6
        case .platinum: 12
        case .emerald: 18
        case .diamond: 26
        case .champion: 34
        }
    }

    /// Points where the tier begins.
    var start: Int {
        RankTier.allCases.filter { $0 < self }.reduce(0) { $0 + $1.pointsPerDivision * Rank.divisions }
    }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// One step on the ladder: Copper V at 0, up to Diamond I, then Champion.
struct Rank: Hashable, Comparable, Codable, Sendable {
    static let divisions = 5
    static let champion = Rank(index: RankTier.champion.rawValue * divisions)

    let index: Int

    init(index: Int) { self.index = min(max(index, 0), RankTier.champion.rawValue * Self.divisions) }

    init(points: Int) {
        let tier = RankTier.allCases.last { $0.start <= points } ?? .copper
        guard tier != .champion else { self = .champion; return }
        self.init(index: tier.rawValue * Self.divisions + max(0, points - tier.start) / tier.pointsPerDivision)
    }

    var tier: RankTier { RankTier(rawValue: index / Self.divisions) ?? .champion }
    /// 5 down to 1. Nil for Champion.
    var division: Int? { tier == .champion ? nil : Self.divisions - index % Self.divisions }
    var numeral: String? { division.map { ["I", "II", "III", "IV", "V"][$0 - 1] } }
    var title: String { numeral.map { "\(tier.title) \($0)" } ?? tier.title }
    /// Points where this step begins.
    var start: Int { tier.start + index % Self.divisions * tier.pointsPerDivision }
    var next: Rank? { self == .champion ? nil : Rank(index: index + 1) }
    var previous: Rank? { index == 0 ? nil : Rank(index: index - 1) }

    static func < (a: Self, b: Self) -> Bool { a.index < b.index }
}

/// A third of a year: January to April, May to August, September to December.
struct RankSeason: Hashable, Codable, Sendable {
    let start: Date
    let end: Date

    static func containing(_ date: Date, calendar: Calendar = .current) -> RankSeason {
        let parts = calendar.dateComponents([.year, .month], from: date)
        let first = ((parts.month ?? 1) - 1) / 4 * 4 + 1
        let start = calendar.date(from: DateComponents(year: parts.year, month: first, day: 1)) ?? date
        return RankSeason(start: start, end: calendar.date(byAdding: .month, value: 4, to: start) ?? date)
    }

    func title(calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: start)
        let name = switch parts.month ?? 1 { case 1: "Winter"; case 5: "Summer"; default: "Fall" }
        return "\(name) \(parts.year ?? 0)"
    }
}

/// Where you stand this season.
struct RankStanding: Equatable, Sendable {
    var season: RankSeason
    /// Finished blocks toward placement, up to `Ranks.placementBlocks`.
    var placed = 0
    /// Nil until placement is done.
    var points: Int?
    /// The last block's change, once placed.
    var lastChange = 0
    /// The best rank reached this season, and how the last one ended.
    var best: Rank?
    var lastSeason: Rank?

    var rank: Rank? { points.map(Rank.init(points:)) }

    /// How far through the current division, 0 to 1. Placement counts blocks.
    var progress: Double {
        guard let points, let rank else { return Double(placed) / Double(Ranks.placementBlocks) }
        guard rank != .champion else { return 1 }
        return Double(points - rank.start) / Double(rank.tier.pointsPerDivision)
    }

    var pointsToNext: Int? {
        guard let points, let next = rank?.next else { return nil }
        return next.start - points
    }

    /// Roughly how much focus that is, in seconds, finishing the blocks you start.
    var focusToNext: Int? {
        pointsToNext.map { Int((Double($0) / (1 + Ranks.finishBonus)).rounded(.up)) * 60 }
    }

    /// The place on the whole ladder: the division's number, and how far through it.
    var ladder: Double { rank.map { Double($0.index) + progress } ?? 0 }
}

/// Works out your rank from the focus history. Pure, so the same history always gives the
/// same rank.
enum Ranks {
    struct Block: Sendable {
        var start: Date
        var seconds: Int
        var planned: Int
        var finished: Bool
        var abandoned = false
    }

    static let placementBlocks = 10
    /// The shortest block that counts for placement.
    static let placementMinimum = 15 * 60
    /// Each point earned in placement is worth this many on the ladder.
    static let placementMultiplier = 5
    /// The highest placement can put you: Gold V. Everything above is climbed.
    static let placementCap = RankTier.gold.start
    /// How much of last season's points come with you.
    static let carry = 0.25
    /// A finished block earns this much more.
    static let finishBonus = 0.2
    /// A day's first 25 minutes earn this.
    static let dayBonus = 15
    static let dayBonusAfter = 25 * 60
    /// A block given up before halfway costs this. Days off cost nothing.
    static let quitCost = 15
    /// Past this much focus in a day, time counts for half, and then for nothing.
    static let fullDay = 6 * 3600
    static let longestDay = 8 * 3600

    static func standing(_ blocks: [Block], now: Date = Date(), calendar: Calendar = .current) -> RankStanding {
        let current = RankSeason.containing(now, calendar: calendar)
        var seasons: [RankSeason: [Block]] = [:]
        for block in blocks where block.start < current.end && (block.seconds > 0 || block.abandoned) {
            seasons[RankSeason.containing(block.start, calendar: calendar), default: []].append(block)
        }
        var last: RankStanding?
        for season in seasons.keys.sorted(by: { $0.start < $1.start }) where season != current {
            // A season without a block in between leaves nothing to carry.
            let carried = last.flatMap { $0.season.end == season.start ? $0 : nil }
            last = play(seasons[season]!, in: season, after: carried, calendar: calendar)
        }
        let carried = last.flatMap { $0.season.end == current.start ? $0 : nil }
        return play(seasons[current] ?? [], in: current, after: carried, calendar: calendar)
    }

    private static func play(_ blocks: [Block], in season: RankSeason, after last: RankStanding?, calendar: Calendar) -> RankStanding {
        var standing = RankStanding(season: season, lastSeason: last?.rank)
        var earned = 0
        var days: [Date: Int] = [:]
        for block in blocks.sorted(by: { $0.start < $1.start }) {
            let day = calendar.startOfDay(for: block.start)
            let before = days[day, default: 0]
            days[day] = before + max(0, block.abandoned ? 0 : block.seconds)
            let change = points(for: block, before: before)
            if let points = standing.points {
                // Giving up costs points, but never a tier you've reached.
                let moved = change < 0 ? max(min(points, Rank(points: points).tier.start), points + change) : points + change
                standing.lastChange = moved - points
                standing.points = moved
            } else {
                earned = max(0, earned + change)
                if block.finished, block.seconds >= placementMinimum { standing.placed += 1 }
                if standing.placed >= placementBlocks {
                    let start = earned * placementMultiplier + Int(Double(last?.points ?? 0) * carry)
                    standing.points = min(placementCap, start)
                }
            }
            if let rank = standing.rank { standing.best = max(standing.best ?? rank, rank) }
        }
        return standing
    }

    /// What one block is worth, after `before` seconds of focus earlier that day.
    static func points(for block: Block, before: Int) -> Int {
        guard !block.abandoned else { return -quitCost }
        func counted(_ seconds: Int) -> Int {
            min(seconds, fullDay) + max(0, min(seconds, longestDay) - fullDay) / 2
        }
        let seconds = counted(before + block.seconds) - counted(before)
        var points = Double(seconds) / 60 * (block.finished ? 1 + finishBonus : 1)
        if before < dayBonusAfter, before + block.seconds >= dayBonusAfter { points += Double(dayBonus) }
        if !block.finished, block.planned >= 10 * 60, block.seconds * 2 < block.planned { points -= Double(quitCost) }
        return Int(points.rounded())
    }
}

/// How your weekly focus compares with other students.
///
/// From the National Survey of Student Engagement: the share of students who spend each
/// number of hours a week preparing for class (studying, reading, writing, homework), for
/// 110,352 first-year and 117,172 senior students surveyed in 2024 and 2025. It's printed as
/// the "NSSE 2024 & 2025" column in the University of Nebraska at Kearney's public report,
/// "NSSE 2025 Frequencies and Statistical Comparisons", pages 16 and 36.
enum StudyComparison {
    static let students = 227_524
    private static let firstYear = (count: 110_352.0, share: [1.0, 14, 23, 23, 19, 11, 5, 5])
    private static let senior = (count: 117_172.0, share: [0.0, 12, 22, 20, 19, 11, 6, 8])
    /// The top of each group, in hours. The last group is "more than 30".
    private static let tops = [0.0, 5, 10, 15, 20, 25, 30]

    /// Both years together, adding up to 1. The printed figures are rounded.
    static let shares: [Double] = {
        let parts = [firstYear, senior].map { group in group.share.map { $0 / group.share.reduce(0, +) * group.count } }
        let total = firstYear.count + senior.count
        return zip(parts[0], parts[1]).map { ($0 + $1) / total }
    }()

    /// The share of students who study more than this many hours a week, 0 to 1. The survey
    /// can't tell people past 30 hours apart, so it stops there.
    static func shareAbove(_ hours: Double) -> Double {
        var above = 1 - shares[0]
        for i in 1..<tops.count {
            if hours < tops[i] {
                return above - shares[i] * max(0, hours - tops[i - 1]) / (tops[i] - tops[i - 1])
            }
            above -= shares[i]
        }
        return above
    }

    /// "Top 23%", rounded so it never flatters.
    static func topPercent(_ hours: Double) -> Int { min(100, max(1, Int((shareAbove(hours) * 100 - 0.0001).rounded(.up)))) }

    /// Hours a week that put you in the top half.
    static let median: Double = {
        var low = 0.0, high = 30.0
        for _ in 0..<40 { let mid = (low + high) / 2; if shareAbove(mid) > 0.5 { low = mid } else { high = mid } }
        return high
    }()

    /// Your average week over the last four, or since you started if that's sooner. Nil in
    /// your first week.
    static func weeklyHours(_ blocks: [Ranks.Block], now: Date = Date(), calendar: Calendar = .current) -> Double? {
        let counted = blocks.filter { !$0.abandoned && $0.seconds > 0 && $0.start <= now }
        guard let first = counted.map(\.start).min(),
              let window = calendar.date(byAdding: .day, value: -28, to: now) else { return nil }
        let start = max(first, window)
        let days = now.timeIntervalSince(start) / 86_400
        guard days >= 7 else { return nil }
        return Double(counted.filter { $0.start >= start }.reduce(0) { $0 + $1.seconds }) / 3600 / (days / 7)
    }
}
