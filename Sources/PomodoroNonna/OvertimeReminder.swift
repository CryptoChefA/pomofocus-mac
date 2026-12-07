import Foundation

/// When the overtime chime and glow are due. A block past its bell chimes every
/// `everyMinutes`; once it is `fasterAfterMinutes` over, the chime comes every 30 seconds.
/// The glow keeps to the plain `everyMinutes` beat.
enum OvertimeReminder {
    static let fastSeconds = 30

    /// How many chimes and glows are due by a point in overtime. The timer fires one of
    /// each whenever its count goes up, so skipped seconds never stack up into a burst.
    struct Marks: Equatable {
        var chime = 0
        var glow = 0

        static let zero = Marks()
    }

    static func marks(overtimeSeconds: Int, everyMinutes: Int, fasterAfterMinutes: Int) -> Marks {
        guard everyMinutes > 0 else { return .zero }
        let seconds = max(0, overtimeSeconds)
        let every = everyMinutes * 60
        let glow = seconds / every
        let fasterAfter = fasterAfterMinutes * 60
        guard fasterAfterMinutes > 0, seconds > fasterAfter else {
            return Marks(chime: glow, glow: glow)
        }
        let chime = fasterAfter / every + (seconds - fasterAfter) / fastSeconds
        return Marks(chime: chime, glow: glow)
    }
}
