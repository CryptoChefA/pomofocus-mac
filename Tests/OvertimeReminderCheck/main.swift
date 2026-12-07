import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

/// Every overtime second (0 to `upTo`) at which a new chime or glow is due.
private func beats(every: Int, fasterAfter: Int, upTo: Int) -> (chimes: [Int], glows: [Int]) {
    var last = OvertimeReminder.Marks.zero
    var chimes: [Int] = []
    var glows: [Int] = []
    for second in 0...upTo {
        let marks = OvertimeReminder.marks(overtimeSeconds: second, everyMinutes: every, fasterAfterMinutes: fasterAfter)
        if marks.chime > last.chime { chimes.append(second) }
        if marks.glow > last.glow { glows.append(second) }
        last = marks
    }
    return (chimes, glows)
}

let plain = beats(every: 1, fasterAfter: 0, upTo: 15 * 60)
check(plain.chimes == Array(stride(from: 60, through: 900, by: 60)), "with the faster stage off, the chime stays once a minute")
check(plain.glows == plain.chimes, "with the faster stage off, every chime glows")

let faster = beats(every: 1, fasterAfter: 10, upTo: 12 * 60)
check(Array(faster.chimes.prefix(10)) == Array(stride(from: 60, through: 600, by: 60)), "the first 10 minutes over chime once a minute")
check(Array(faster.chimes.dropFirst(10)) == Array(stride(from: 630, through: 720, by: 30)), "past 10 minutes over the chime comes every 30 seconds")
check(faster.glows == Array(stride(from: 60, through: 720, by: 60)), "the glow keeps to once a minute")

let slow = beats(every: 3, fasterAfter: 10, upTo: 11 * 60)
check(slow.chimes == [180, 360, 540, 630, 660], "a 3 minute reminder speeds up at 10 minutes over, not at its next beat")
check(slow.glows == [180, 360, 540], "the glow keeps the 3 minute beat")

let early = beats(every: 10, fasterAfter: 5, upTo: 6 * 60)
check(early.chimes == [330, 360], "a faster stage before the first plain reminder still starts at its own time")
check(early.glows.isEmpty, "no glow before the plain 10 minute beat")

let off = OvertimeReminder.marks(overtimeSeconds: 3600, everyMinutes: 0, fasterAfterMinutes: 10)
check(off == .zero, "reminders off means no faster stage either")
check(OvertimeReminder.marks(overtimeSeconds: -5, everyMinutes: 1, fasterAfterMinutes: 10) == .zero, "before the bell nothing is due")

let jump = OvertimeReminder.marks(overtimeSeconds: 15 * 60, everyMinutes: 1, fasterAfterMinutes: 10)
check(jump == OvertimeReminder.Marks(chime: 20, glow: 15), "a long gap is one count change, so it plays once")

print("overtime reminder checks passed")
