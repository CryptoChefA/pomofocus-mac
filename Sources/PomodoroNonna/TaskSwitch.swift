import Foundation

/// Changing what you're working on partway through a focus block. The timer keeps going; the
/// time so far stays with the old work and the rest goes to the new.
enum TaskSwitch {
    /// What a stretch of a block was spent on.
    struct Work: Equatable {
        var taskID: UUID?
        var taskName: String
        var intention: String
        var todoID: UUID?

        init(taskID: UUID?, taskName: String, intention: String, todoID: UUID?) {
            self.taskID = taskID
            self.taskName = taskName
            self.intention = intention.trimmingCharacters(in: .whitespacesAndNewlines)
            self.todoID = todoID
        }

        init(_ segment: BlockSegment) {
            self.init(taskID: segment.taskID, taskName: segment.taskName, intention: segment.intention, todoID: segment.todoID)
        }

        /// What to call it: the intention, or the list when nothing was typed.
        var title: String { intention.isEmpty ? taskName : intention }
    }

    /// A stretch shorter than this isn't kept on its own.
    static let minimumSeconds: TimeInterval = 60

    /// The block's earlier parts after switching from `current` to `next` at `now`. With
    /// under a minute on `current`, that time goes to `next` instead of making a part, and
    /// switching straight back undoes the switch.
    static func segments(_ segments: [BlockSegment], from current: Work, to next: Work,
                         startedAt: Date, intervals: [ActivityInterval], now: Date) -> [BlockSegment] {
        guard current != next else { return segments }
        let partStart = segments.last?.endsAt ?? startedAt
        if activeSeconds(in: intervals, from: partStart, to: now) >= minimumSeconds {
            return segments + [BlockSegment(taskID: current.taskID, taskName: current.taskName,
                                            intention: current.intention, todoID: current.todoID, endsAt: now)]
        }
        if let last = segments.last, Work(last) == next { return Array(segments.dropLast()) }
        return segments
    }

    /// Whether typing `new` over `old` only fixes or adds to the name, so it's still the same
    /// work: a typo, different capitals, or more words. "Chapter 4" to "Chapter 5" is a switch.
    static func isRename(from old: String, to new: String) -> Bool {
        func plain(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let a = plain(old), b = plain(new)
        if a == b || a.isEmpty || b.isEmpty { return true }
        let numbers = [a, b].map { $0.split { !$0.isNumber }.map(String.init) }
        if !numbers[0].isEmpty, !numbers[1].isEmpty, numbers[0] != numbers[1] { return false }
        if a.hasPrefix(b) || b.hasPrefix(a) { return true }
        return distance(Array(a), Array(b)) <= max(1, min(a.count, b.count) / 5)
    }

    /// How many letters have to be added, removed or changed to turn one into the other.
    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for i in 1...a.count {
            var corner = row[0]
            row[0] = i
            for j in 1...b.count {
                let change = corner + (a[i - 1] == b[j - 1] ? 0 : 1)
                corner = row[j]
                row[j] = min(change, row[j] + 1, row[j - 1] + 1)
            }
        }
        return row[b.count]
    }

    /// The earlier parts with the time spent on each, joined by what they were spent on.
    static func earlier(_ segments: [BlockSegment], startedAt: Date, intervals: [ActivityInterval]) -> [(work: Work, seconds: Int)] {
        var result: [(work: Work, seconds: Int)] = []
        var start = startedAt
        for segment in segments {
            let seconds = Int(activeSeconds(in: intervals, from: start, to: segment.endsAt).rounded())
            start = segment.endsAt
            let work = Work(segment)
            if let index = result.firstIndex(where: { $0.work == work }) {
                result[index].seconds += seconds
            } else {
                result.append((work, seconds))
            }
        }
        return result
    }

    /// Cuts a finished block into one record per thing it was spent on. Planned time is
    /// shared out in proportion, so each part keeps the block's outcome.
    static func parts(of session: FocusSession, segments: [BlockSegment]) -> [FocusSession] {
        guard !segments.isEmpty else { return [session] }
        let intervals = session.activeIntervals ?? []
        var parts: [FocusSession] = []
        var partStart = session.startedAt
        let pieces = segments.map { (Work($0), $0.endsAt) }
            + [(Work(taskID: session.taskID, taskName: session.taskName, intention: session.intention, todoID: session.todoID), session.endedAt)]
        // Share planned time by each part's measured time, so the parts add up to the block.
        var starts = session.startedAt
        let measured = pieces.map { piece -> Int in
            defer { starts = piece.1 }
            return Int(activeSeconds(in: intervals, from: starts, to: piece.1).rounded())
        }
        let total = max(1, measured.reduce(0, +))
        var plannedLeft = session.plannedSeconds
        let block = UUID()
        for (work, endsAt) in pieces {
            let clipped = clip(intervals, from: partStart, to: endsAt)
            let focused = Int(clipped.reduce(0) { $0 + $1.duration(through: endsAt) }.rounded())
            if focused > 0 {
                var part = session
                part.id = UUID()
                part.taskID = work.taskID
                part.taskName = work.taskName
                part.intention = work.intention
                part.todoID = work.todoID
                part.startedAt = partStart
                part.endedAt = endsAt
                part.focusedSeconds = focused
                part.pausedSeconds = max(0, Int(endsAt.timeIntervalSince(partStart)) - focused)
                let share = Int((Double(session.plannedSeconds) * Double(focused) / Double(total)).rounded())
                part.plannedSeconds = max(1, endsAt == session.endedAt ? plannedLeft : min(plannedLeft, share))
                plannedLeft -= part.plannedSeconds
                part.activeIntervals = clipped
                part.blockID = block
                // The note and pictures belong to the block once, not to every part.
                part.note = ""
                part.attachments = nil
                parts.append(part)
            }
            partStart = endsAt
        }
        guard !parts.isEmpty else { return [session] }
        parts[parts.count - 1].note = session.note
        parts[parts.count - 1].attachments = session.attachments
        parts[parts.count - 1].plannedSeconds += max(0, plannedLeft)
        return parts
    }

    /// Active (unpaused) time inside a window.
    static func activeSeconds(in intervals: [ActivityInterval], from start: Date, to end: Date) -> TimeInterval {
        clip(intervals, from: start, to: end).reduce(0) { $0 + $1.duration(through: end) }
    }

    static func clip(_ intervals: [ActivityInterval], from start: Date, to end: Date) -> [ActivityInterval] {
        intervals.compactMap { interval in
            let a = max(interval.startedAt, start)
            let b = min(interval.endedAt ?? end, end)
            return b > a ? ActivityInterval(startedAt: a, endedAt: b) : nil
        }
    }
}
