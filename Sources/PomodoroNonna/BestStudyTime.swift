import Foundation

/// "You study best on Wednesdays from 10 AM for about 3 hours": the best weekday, time to
/// start and amount of focus in a day, each judged by how blocks went (see `PeakHours`),
/// never by minutes. Covers the same days as Peak hours and takes its time from there, so
/// the two always agree. Plain data in, plain data out, so it can be checked on its own.
struct BestStudyTime: Equatable {
    /// One bar: a weekday, an hour, or an hour's worth of focus.
    struct Bar: Identifiable, Equatable {
        let id: Int
        let blocks: Int
        let finished: Int
        /// 0...1, pulled toward your average by a few blocks' worth.
        let score: Double
        /// Enough blocks, over enough different days, to be compared.
        let counts: Bool
        var isBest = false
    }

    struct Day: Equatable {
        /// 1 is Sunday, as in `Calendar`.
        let weekday: Int
        let best: Bar
        let weakest: Bar?
        /// Other weekdays about as good.
        let close: [Int]
        let bars: [Bar]
        let isClear: Bool
    }

    struct Time: Equatable {
        let window: PeakHours.Window
        let bars: [Bar]
        let isClear: Bool
    }

    struct Length: Equatable {
        /// Hours of focus in a day that still go as well as usual.
        let hours: Int
        /// Whether the next hour goes worse. If not, there just aren't enough longer days.
        let drops: Bool
        let bars: [Bar]
        let isClear: Bool
    }

    /// Something else that might matter, such as the length of the break before a block.
    struct Factor: Identifiable, Equatable {
        enum Kind: String { case blockLength, breakBefore, pauses, company }
        let kind: Kind
        /// The group that went best and how it went, whether or not the lead means much.
        let best: String
        let finished: Int
        let blocks: Int
        let isClear: Bool
        var id: String { kind.rawValue }
    }

    let blockCount: Int
    /// Whether any of them were rated, so ratings had a say.
    let isRated: Bool
    let day: Day
    let time: Time
    let length: Length
    /// Blocks started on that weekday at that time. Usually few, which is why the three
    /// parts are worked out separately.
    let together: Int
    let factors: [Factor]

    static let days = 60
    static let minimumBlocks = 20
    private static let minimumInGroup = 6
    private static let minimumDates = 3
    /// How many standard errors a lead needs to be called clear. Above the usual 2, because
    /// the best of seven days always looks good by luck alone.
    private static let clearLead = 2.5
    private static let tie = 0.01
    private static let nearly = 0.03
    /// A later hour still holds up this close to your average.
    private static let slack = 0.05

    private struct Block {
        let session: FocusSession
        let quality: Double
        let finished: Bool
        let date: Date
        let weekday: Int
        let hour: Int
        /// Seconds of focus already done that day.
        let before: Int
        /// Seconds since the block before it ended.
        let rest: TimeInterval?
    }

    /// Nil until there are enough blocks, on enough days, to name a day and a time.
    static func calculate(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> BestStudyTime? {
        let peak = PeakHours.calculate(sessions: sessions, days: days, now: now, calendar: calendar)
        guard peak.blockCount >= minimumBlocks, let window = peak.top else { return nil }

        var doneToday: [Date: Int] = [:]
        var lastEnd: Date?
        let blocks = PeakHours.counted(sessions, days: days, now: now, calendar: calendar).map { session -> Block in
            let date = calendar.startOfDay(for: session.startedAt)
            defer {
                doneToday[date, default: 0] += session.focusedSeconds
                lastEnd = session.endedAt
            }
            return Block(session: session, quality: PeakHours.quality(of: session), finished: PeakHours.isFinished(session),
                         date: date, weekday: calendar.component(.weekday, from: session.startedAt),
                         hour: calendar.component(.hour, from: session.startedAt), before: doneToday[date, default: 0],
                         rest: lastEnd.map { session.startedAt.timeIntervalSince($0) })
        }
        let overall = peak.overall

        func bar(_ id: Int, _ group: [Block]) -> Bar {
            let prior = Double(minimumInGroup)
            let score = (group.reduce(0) { $0 + $1.quality } + overall * prior) / (Double(group.count) + prior)
            return Bar(id: id, blocks: group.count, finished: group.filter(\.finished).count, score: score,
                       counts: group.count >= minimumInGroup && Set(group.map(\.date)).count >= minimumDates)
        }
        /// Whether the blocks that match went better than the rest by more than luck explains.
        func isClear(_ matches: (Block) -> Bool, among pool: [Block]? = nil) -> Bool {
            let pool = pool ?? blocks
            let inside = pool.filter(matches).map(\.quality), outside = pool.filter { !matches($0) }.map(\.quality)
            guard inside.count >= minimumInGroup, outside.count >= minimumInGroup else { return false }
            func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }
            func squares(_ values: [Double]) -> Double { let m = mean(values); return values.reduce(0) { $0 + ($1 - m) * ($1 - m) } }
            let spread = (squares(inside) + squares(outside)) / Double(pool.count - 2)
            let error = (spread * (1 / Double(inside.count) + 1 / Double(outside.count))).squareRoot()
            let lead = mean(inside) - mean(outside)
            return error < 0.0001 ? lead > 0.05 : lead / error >= clearLead
        }

        // The weekday, in the order your calendar starts the week.
        var weekdays = (0..<7).map { offset -> Bar in
            let weekday = (calendar.firstWeekday - 1 + offset) % 7 + 1
            return bar(weekday, blocks.filter { $0.weekday == weekday })
        }
        let ranked = weekdays.filter(\.counts).sorted { $0.score > $1.score }
        // Two days this close are a tie, and it goes to the one with more blocks behind it.
        // Otherwise a day with a handful would win one week and lose the next.
        guard let front = ranked.first,
              let bestDay = ranked.filter({ front.score - $0.score < tie }).max(by: { $0.blocks < $1.blocks }) else { return nil }
        weekdays = weekdays.map { var b = $0; b.isBest = b.id == bestDay.id; return b }
        let weekday = bestDay.id
        let day = Day(weekday: weekday, best: bestDay, weakest: ranked.count > 1 && ranked.last?.id != weekday ? ranked.last : nil,
                      close: weekdays.filter { $0.counts && !$0.isBest && bestDay.score - $0.score < nearly }.map(\.id), bars: weekdays,
                      isClear: isClear { $0.weekday == weekday })

        // The time, straight from Peak hours.
        let bestHours = [window.start, (window.start + 1) % 24]
        let hours = (0..<24).map { hour -> Bar in
            var b = bar(hour, blocks.filter { $0.hour == hour })
            b.isBest = bestHours.contains(hour)
            return b
        }
        let time = Time(window: window, bars: hours, isClear: isClear { bestHours.contains($0.hour) })

        // How much focus in a day still goes well.
        let mostHours = (blocks.map(\.before).max() ?? 0) / 3600
        var amounts = (0...mostHours).map { hour in bar(hour, blocks.filter { $0.before / 3600 == hour }) }
        var held = 1
        while held < amounts.count, amounts[held].counts, amounts[held].score >= overall - slack { held += 1 }
        let drops = held < amounts.count && amounts[held].counts
        amounts = amounts.map { var b = $0; b.isBest = b.id < held; return b }
        let length = Length(hours: held, drops: drops, bars: amounts,
                            isClear: drops && isClear({ $0.before / 3600 < held }, among: blocks.filter { $0.before / 3600 <= held }))

        func factor(_ kind: Factor.Kind, _ name: (Block) -> String?) -> Factor? {
            let pool = blocks.filter { name($0) != nil }
            let groups = Dictionary(grouping: pool) { name($0)! }.map { (name: $0.key, bar: bar(0, $0.value)) }.filter(\.bar.counts)
            guard groups.count > 1,
                  let top = groups.max(by: { ($0.bar.score, $1.name) < ($1.bar.score, $0.name) }) else { return nil }
            return Factor(kind: kind, best: top.name, finished: top.bar.finished, blocks: top.bar.blocks,
                          isClear: isClear({ name($0) == top.name }, among: pool))
        }
        let factors = [
            factor(.blockLength) {
                switch $0.session.plannedSeconds / 60 {
                case ..<20: "under 20 minutes"
                case ..<30: "20 to 29 minutes"
                case ..<40: "30 to 39 minutes"
                case ..<50: "40 to 49 minutes"
                default: "50 minutes or more"
                }
            },
            factor(.breakBefore) {
                // Only rests between blocks of one sitting; longer gaps are a fresh start.
                guard let rest = $0.rest, rest < 3 * 3600 else { return nil }
                switch rest / 60 {
                case ..<5: return "under 5 minutes"
                case ..<15: return "5 to 14 minutes"
                case ..<30: return "15 to 29 minutes"
                default: return "30 minutes or more"
                }
            },
            factor(.pauses) { ($0.session.activeIntervals?.count ?? 1) > 1 ? "with pauses" : "without pauses" },
            factor(.company) { ($0.session.studiedWith ?? []).isEmpty ? "on your own" : "with friends" },
        ].compactMap { $0 }

        return BestStudyTime(blockCount: blocks.count, isRated: blocks.contains { $0.session.focusRating != nil }, day: day, time: time, length: length,
                             together: blocks.filter { $0.weekday == weekday && bestHours.contains($0.hour) }.count,
                             factors: factors)
    }
}
