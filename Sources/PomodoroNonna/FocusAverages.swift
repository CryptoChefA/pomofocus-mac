import Foundation

/// Averages and personal bests for the Averages and Records widgets.
struct FocusAverages: Equatable, Sendable {
    /// Focus per day that had any focus.
    var perFocusDay: Int?
    /// Focus per block. A block split across lists counts once.
    var blockLength: Int?
    var blocksPerDay: Double?
    /// Share of finished blocks that ran to the bell, 0 to 1.
    var finishRate: Double?
    /// Out of 5.
    var rating: Double?
    /// Length of breaks taken, skipped ones left out.
    var breakLength: Int?

    /// Averages over the blocks and breaks that started on or after `since`, or all of them.
    static func calculate(sessions: [FocusSession], breaks: [BreakSession], since: Date? = nil,
                          calendar: Calendar = .current) -> FocusAverages {
        let start = since ?? .distantPast
        let focus = sessions.filter { $0.focusedSeconds > 0 && $0.outcome != .abandoned && $0.startedAt >= start }
        let blocks = FocusSession.mergedBlocks(focus)
        let days = Set(focus.map { calendar.startOfDay(for: $0.startedAt) }).count
        let total = focus.reduce(0) { $0 + $1.focusedSeconds }
        let ratings = blocks.compactMap(\.focusRating)
        let finished = blocks.filter { $0.outcome == .completed }.count
        let taken = breaks.filter { !$0.wasSkipped && $0.restedSeconds > 0 && $0.startedAt >= start }
        return FocusAverages(
            perFocusDay: days > 0 ? total / days : nil,
            blockLength: blocks.isEmpty ? nil : total / blocks.count,
            blocksPerDay: days > 0 ? Double(blocks.count) / Double(days) : nil,
            finishRate: blocks.isEmpty ? nil : Double(finished) / Double(blocks.count),
            rating: ratings.isEmpty ? nil : Double(ratings.reduce(0, +)) / Double(ratings.count),
            breakLength: taken.isEmpty ? nil : taken.reduce(0) { $0 + $1.restedSeconds } / taken.count
        )
    }
}

/// Personal bests across all your focus.
struct FocusRecords: Equatable, Sendable {
    struct Best: Equatable, Sendable {
        var date: Date
        var seconds: Int
    }

    var bestDay: Best?
    /// `date` is the first day of the week.
    var bestWeek: Best?
    var longestBlock: Best?
    var blocksInADay: Int

    static func calculate(sessions: [FocusSession], calendar: Calendar = .current) -> FocusRecords {
        let focus = sessions.filter { $0.focusedSeconds > 0 && $0.outcome != .abandoned }
        func best(_ grouped: [Date: [FocusSession]]) -> Best? {
            grouped.map { Best(date: $0.key, seconds: $0.value.reduce(0) { $0 + $1.focusedSeconds }) }
                .max { ($0.seconds, $1.date) < ($1.seconds, $0.date) }
        }
        let byDay = Dictionary(grouping: focus) { calendar.startOfDay(for: $0.startedAt) }
        let byWeek = Dictionary(grouping: focus) {
            calendar.dateInterval(of: .weekOfYear, for: $0.startedAt)?.start ?? calendar.startOfDay(for: $0.startedAt)
        }
        let blocks = FocusSession.mergedBlocks(focus)
        let longest = blocks.max { ($0.focusedSeconds, $1.startedAt) < ($1.focusedSeconds, $0.startedAt) }
        let perDay = Dictionary(grouping: blocks) { calendar.startOfDay(for: $0.startedAt) }.values.map(\.count)
        return FocusRecords(
            bestDay: best(byDay),
            bestWeek: best(byWeek),
            longestBlock: longest.map { Best(date: $0.startedAt, seconds: $0.focusedSeconds) },
            blocksInADay: perDay.max() ?? 0
        )
    }
}
