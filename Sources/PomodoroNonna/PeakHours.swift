import Foundation

/// When you focus best: each hour of the day judged by how its blocks went, not only how
/// many minutes landed there. A block counts toward the hour it started in. Plain data in,
/// plain data out, so it can be checked on its own.
struct PeakHours: Equatable {
    struct Hour: Identifiable, Equatable {
        let hour: Int
        let blocks: Int
        /// Blocks run to their full length.
        let finished: Int
        let minutes: Int
        let ratingSum: Int
        let rated: Int

        var id: Int { hour }
        var finishRate: Double { blocks == 0 ? 0 : Double(finished) / Double(blocks) }
        var averageRating: Double? { rated == 0 ? nil : Double(ratingSum) / Double(rated) }

        /// 0...1: half how often blocks were finished, half how they felt (Scattered 0 to
        /// Flow 1). An unrated block counts as Steady, in the middle, so hours you never rate
        /// can't outrank hours you rated honestly.
        var quality: Double {
            guard blocks > 0 else { return 0 }
            let feel = (Double(ratingSum + 3 * (blocks - rated)) / Double(blocks) - 1) / 4
            return 0.5 * finishRate + 0.5 * feel
        }
    }

    /// A stretch of the day, `start` up to (not including) `end`.
    struct Window: Equatable {
        let start: Int
        let end: Int
        let blocks: Int
        let finished: Int
        let finishRate: Double
        let averageRating: Double?
        let quality: Double
    }

    let hours: [Hour]
    let blockCount: Int
    /// Your average over every block, on the same 0...1 scale as `Hour.quality`.
    let overall: Double
    /// The best two-hour stretch, only when it's clearly ahead of every other.
    let best: Window?
    /// The two-hour stretch in front, clearly or not.
    let top: Window?
    /// The hardest two-hour stretch, when it's clearly below your average.
    let hardest: Window?

    /// Blocks needed before saying anything, and in a stretch before it can be named.
    static let minimumBlocks = 8
    static let minimumInWindow = 6
    /// How far the best stretch must lead the next one that doesn't share an hour with it.
    static let clearLead = 0.03
    /// How far below your average the hardest stretch must be.
    static let clearDrop = 0.1

    var hasEnoughData: Bool { blockCount >= Self.minimumBlocks }

    /// An hour's quality pulled toward your average by a few blocks' worth, so an hour
    /// with one good block doesn't look like your best. Used to shade the chart.
    func steadyQuality(_ hour: Hour) -> Double {
        let prior = Double(Self.minimumInWindow)
        return (hour.quality * Double(hour.blocks) + overall * prior) / (Double(hour.blocks) + prior)
    }

    /// Run to its full length.
    static func isFinished(_ block: FocusSession) -> Bool {
        block.outcome == .completed && block.focusedSeconds >= block.plannedSeconds - 30
    }

    /// How one block went, 0...1, on the same scale as `Hour.quality`.
    static func quality(of block: FocusSession) -> Double {
        0.5 * (isFinished(block) ? 1 : 0) + 0.5 * Double((block.focusRating ?? 3) - 1) / 4
    }

    /// The blocks that count, oldest first. One block per block, even when it switched lists;
    /// misclicks under a minute don't count.
    static func counted(_ sessions: [FocusSession], days: Int, now: Date, calendar: Calendar) -> [FocusSession] {
        let since = calendar.date(byAdding: .day, value: -days, to: now) ?? .distantPast
        return FocusSession.mergedBlocks(sessions).filter {
            $0.startedAt >= since && $0.startedAt <= now && $0.focusedSeconds >= 60
        }
    }

    static func calculate(sessions: [FocusSession], days: Int = 60, now: Date = Date(),
                          calendar: Calendar = .current) -> PeakHours {
        let blocks = counted(sessions, days: days, now: now, calendar: calendar)
        var hours = (0..<24).map { Hour(hour: $0, blocks: 0, finished: 0, minutes: 0, ratingSum: 0, rated: 0) }
        for block in blocks {
            let h = calendar.component(.hour, from: block.startedAt)
            let old = hours[h]
            let finished = isFinished(block)
            hours[h] = Hour(hour: h, blocks: old.blocks + 1, finished: old.finished + (finished ? 1 : 0),
                            minutes: old.minutes + block.focusedSeconds / 60,
                            ratingSum: old.ratingSum + (block.focusRating ?? 0),
                            rated: old.rated + (block.focusRating == nil ? 0 : 1))
        }

        func window(from start: Int) -> Window? {
            let slice = [hours[start], hours[(start + 1) % 24]]
            let count = slice.reduce(0) { $0 + $1.blocks }
            // Named by when you start, so the first hour has to be one you start in.
            guard count >= minimumInWindow, slice[0].blocks > 0 else { return nil }
            let finished = slice.reduce(0) { $0 + $1.finished }
            let rated = slice.reduce(0) { $0 + $1.rated }
            let ratingSum = slice.reduce(0) { $0 + $1.ratingSum }
            let quality = slice.reduce(0.0) { $0 + $1.quality * Double($1.blocks) } / Double(count)
            return Window(start: start, end: (start + 2) % 24, blocks: count, finished: finished,
                          finishRate: Double(finished) / Double(count),
                          averageRating: rated == 0 ? nil : Double(ratingSum) / Double(rated), quality: quality)
        }
        let windows = (0..<24).compactMap(window)
        // Ranked with caution: each window's quality is pulled toward your overall average by
        // a few blocks' worth, so a handful of great blocks don't outrank many good ones.
        let overall = blocks.isEmpty ? 0 : hours.reduce(0.0) { $0 + $1.quality * Double($1.blocks) } / Double(blocks.count)
        func confidence(_ w: Window) -> Double {
            let prior = Double(minimumInWindow)
            return (w.quality * Double(w.blocks) + overall * prior) / (Double(w.blocks) + prior)
        }
        func overlaps(_ a: Window, _ b: Window) -> Bool {
            let d = abs(a.start - b.start)
            return min(d, 24 - d) <= 1
        }
        let top = windows.max { confidence($0) < confidence($1) }
        var best = top
        // Named only when it clearly leads the next best stretch that doesn't share an hour.
        if let top, let next = windows.filter({ !overlaps($0, top) }).max(by: { confidence($0) < confidence($1) }),
           confidence(top) - confidence(next) < clearLead {
            best = nil
        }
        var hardest = windows.min { confidence($0) < confidence($1) }
        if let low = hardest, low.quality > overall - clearDrop || best.map({ overlaps($0, low) }) == true {
            hardest = nil
        }
        let enough = blocks.count >= minimumBlocks
        return PeakHours(hours: hours, blockCount: blocks.count, overall: overall,
                         best: enough ? best : nil, top: enough ? top : nil, hardest: enough ? hardest : nil)
    }
}

extension Int {
    /// "2 PM", "12 AM", for an hour of the day.
    var clockHourLabel: String {
        let h = ((self % 24) + 24) % 24
        let twelve = h % 12 == 0 ? 12 : h % 12
        return "\(twelve) \(h < 12 ? "AM" : "PM")"
    }
}
