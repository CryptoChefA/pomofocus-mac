import Foundation

// MARK: - Answers

/// What the questionnaire asks. Every answer has a sensible default, so a plan can be
/// built from any subset.
struct FocusPlanAnswers: Codable, Equatable, Sendable {
    enum Purpose: String, Codable, CaseIterable, Sendable { case study, work, creative, reading }
    /// How long you can stay on one thing right now before reaching for something else.
    enum Capacity: String, Codable, CaseIterable, Sendable { case underTen, tenToTwenty, twentyToThirty, overThirty }
    enum Distraction: String, Codable, CaseIterable, Sendable { case phone, socialMedia, video, games, messages, restlessThoughts }
    enum BreakHabit: String, Codable, CaseIterable, Sendable { case scroll, snack, move, mix }
    enum Energy: String, Codable, CaseIterable, Sendable { case morning, afternoon, evening, lateNight }

    var purpose: Purpose = .study
    var capacity: Capacity = .tenToTwenty
    var distractions: [Distraction] = [.phone]
    var breakHabit: BreakHabit = .scroll
    var energy: Energy = .evening
    /// Minutes a day you can realistically give this.
    var dailyMinutes = 120
    /// The block length you want to be able to hold.
    var targetMinutes = 45
    var reward = ""
}

/// One piece of advice and the research behind it.
struct PlanGuidance: Equatable, Sendable {
    let title: String
    let detail: String
    let sources: [Citation.ID]
}

// MARK: - Plan

/// A focus rebuild plan, built on the research in `FocusScience`.
///
/// It starts a little below the attention span you have today, so the first blocks are
/// wins (mastery experiences build self-efficacy), and climbs in five-minute proximal
/// steps to the block length you want. A step is earned on evidence, not on a calendar:
/// enough full blocks, on more than one day, at a good completion rate. If a length keeps
/// beating you, the plan steps back one level to consolidate.
struct FocusPlan: Codable, Equatable, Sendable {
    struct Level: Codable, Equatable, Sendable {
        let focusMinutes: Int
        let breakMinutes: Int
    }

    var answers: FocusPlanAnswers
    var levels: [Level]
    var levelIndex = 0
    var createdAt: Date
    var levelStartedAt: Date

    /// Full blocks at the current length needed to climb a rung…
    static let blocksPerLevel = 4
    /// …spread over at least this many days, so one heroic evening doesn't count as a habit…
    static let daysPerLevel = 2
    /// …with at least this share of started blocks finished at full length.
    static let levelUpCompletion = 0.7
    /// Below this completion rate over enough attempts, the plan steps back a level.
    static let stepBackCompletion = 0.4
    static let stepBackAttempts = 5
    /// Rough blocks in a row at one length that step the plan back straight away.
    static let roughStreakToStepBack = 2
    /// Struggling is judged on the most recent attempts, so an early good run can't hide a slump.
    static let recentWindow = 6
    /// Days fully missed before the first blocks back become shorter warm-ups.
    static let reentryAfterDays = 3
    /// Lally et al. (2010): median days for a repeated behaviour to become automatic.
    static let habitDays = 66

    var level: Level { levels[min(levelIndex, levels.count - 1)] }
    var isFinalLevel: Bool { levelIndex >= levels.count - 1 }
    var longBreakMinutes: Int { min(30, max(level.breakMinutes * 2, 15)) }
    var longBreakEvery: Int { 3 }

    /// Blocks to aim for each day at the current level.
    var dailyBlocks: Int {
        let cycle = level.focusMinutes + level.breakMinutes
        return min(8, max(1, Int((Double(answers.dailyMinutes) / Double(cycle)).rounded())))
    }

    var dailyGoalMinutes: Int { dailyBlocks * level.focusMinutes }

    // MARK: Building

    static func build(from answers: FocusPlanAnswers, now: Date = Date()) -> FocusPlan {
        let start: Int = switch answers.capacity {
        case .underTen: 10
        case .tenToTwenty: 15
        case .twentyToThirty: 20
        case .overThirty: 25
        }
        let target = max(start, min(90, answers.targetMinutes))
        var minutes = Array(stride(from: start, through: target, by: 5))
        if minutes.last != target { minutes.append(target) }
        let levels = minutes.map { Level(focusMinutes: $0, breakMinutes: breakMinutes(for: $0)) }
        return FocusPlan(answers: answers, levels: levels, createdAt: now, levelStartedAt: now)
    }

    /// Breaks are about a third of the block (45 → 15), never under five minutes. Sustained
    /// attention is effortful and declines without rest (Warm et al., 2008), and breaks
    /// restore vigour (Albulescu et al., 2022).
    static func breakMinutes(for focus: Int) -> Int {
        max(5, Int((Double(focus) / 3).rounded()))
    }

    // MARK: Progress

    struct Progress: Equatable, Sendable {
        /// Blocks started at this level, including ones that were abandoned or cut short.
        let attempts: Int
        let fullBlocks: Int
        let days: Int
        /// The same, for only the latest `recentWindow` attempts.
        var recentAttempts = 0
        var recentFull = 0
        /// Full blocks rated Flow, which count twice toward the blocks needed.
        var flowBlocks = 0
        /// Rough blocks in a row at the end, most recent first: rated Scattered or Restless,
        /// cut well short or given up on.
        var roughStreak = 0

        var completionRate: Double { attempts == 0 ? 0 : Double(fullBlocks) / Double(attempts) }
        var credit: Int { fullBlocks + flowBlocks }

        var isComplete: Bool {
            credit >= FocusPlan.blocksPerLevel && days >= FocusPlan.daysPerLevel
                && completionRate >= FocusPlan.levelUpCompletion
        }

        /// Time to step down: two rough blocks in a row at this length, or a low completion
        /// rate over enough attempts. Two restless blocks are a clear enough signal; waiting
        /// for five kept people at a length they couldn't hold.
        var isStruggling: Bool {
            if roughStreak >= FocusPlan.roughStreakToStepBack { return true }
            return recentAttempts >= FocusPlan.stepBackAttempts
                && Double(recentFull) / Double(recentAttempts) < FocusPlan.stepBackCompletion
        }

        var fraction: Double {
            let blocks = Double(min(credit, FocusPlan.blocksPerLevel)) / Double(FocusPlan.blocksPerLevel)
            let spread = Double(min(days, FocusPlan.daysPerLevel)) / Double(FocusPlan.daysPerLevel)
            let quality = attempts == 0 ? 0 : min(1, completionRate / FocusPlan.levelUpCompletion)
            return min(blocks, spread, quality)
        }
    }

    /// Blocks started at the current length since this level began.
    func progress(sessions: [FocusSession], calendar: Calendar = .current) -> Progress {
        // A block split across lists is still one block.
        let sessions = FocusSession.mergedBlocks(sessions)
        let minutes = level.focusMinutes
        let started = sessions.filter {
            $0.startedAt >= levelStartedAt && $0.plannedSeconds >= minutes * 60 - 30 && $0.plannedSeconds > 0
                // Someone else cutting in isn't a sign the length is wrong.
                && $0.roughReason != .interrupted
        }
        // A block rated Scattered or Restless was sat through, not held, so it doesn't count
        // as full; one rated Flow counts twice toward the blocks needed to climb.
        let isFull = { (s: FocusSession) in
            s.outcome != .abandoned && s.focusedSeconds >= minutes * 60 && (s.focusRating ?? 3) > 2
        }
        let full = started.filter(isFull)
        let days = Set(full.map { calendar.startOfDay(for: $0.startedAt) })
        let ordered = started.sorted { $0.startedAt < $1.startedAt }
        let recent = ordered.suffix(FocusPlan.recentWindow)
        return Progress(attempts: started.count, fullBlocks: full.count, days: days.count,
                        recentAttempts: recent.count, recentFull: recent.filter(isFull).count,
                        flowBlocks: full.filter { $0.focusRating == 5 }.count,
                        roughStreak: ordered.reversed().prefix { Self.wasRough($0) }.count)
    }

    // MARK: Coming back

    /// Shorter warm-up blocks after time away, climbing back to your level. Attention you
    /// haven't used for a while comes back quickly, but not instantly; a first block that's
    /// easy to finish rebuilds the sense that you can (Bandura, 1977) instead of a failed
    /// full-length block on day one. Each block finished on the way back adds five minutes,
    /// so the ramp is earned the same way the ladder is, just faster.
    struct Reentry: Equatable, Sendable {
        let daysAway: Int
        /// The length of the next block on the way back.
        let warmupMinutes: Int
        /// Finished blocks still to go before the plan's own length returns.
        let blocksLeft: Int
    }

    func reentry(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> Reentry? {
        // A block split across lists is still one block.
        let sessions = FocusSession.mergedBlocks(sessions)
        let today = calendar.startOfDay(for: now)
        let real = sessions.filter { $0.outcome != .abandoned && $0.focusedSeconds >= 10 * 60 && $0.startedAt < now }
        // The latest return from time away: today if nothing has been done since, otherwise
        // the day of the first block back. The ramp carries over the days after it.
        var days = Set(real.map { calendar.startOfDay(for: $0.startedAt) }).sorted()
        if days.last != today { days.append(today) }
        guard days.count > 1 else { return nil }
        var returnDay: Date?
        var daysAway = 0
        for index in stride(from: days.count - 1, through: 1, by: -1) {
            let gap = (calendar.dateComponents([.day], from: days[index - 1], to: days[index]).day ?? 0) - 1
            if gap >= FocusPlan.reentryAfterDays {
                returnDay = days[index]
                daysAway = gap
                break
            }
        }
        guard let returnDay else { return nil }
        let stepsDown = daysAway >= 10 ? 4 : daysAway >= 5 ? 3 : 2
        let first = levelIndex >= stepsDown
            ? levels[levelIndex - stepsDown].focusMinutes
            : max(10, level.focusMinutes - 5 * stepsDown)
        let finished = real.filter {
            $0.startedAt >= returnDay && $0.plannedSeconds > 0 && $0.focusedSeconds >= $0.plannedSeconds - 30
        }.count
        let minutes = first + 5 * finished
        guard minutes < level.focusMinutes else { return nil }
        return Reentry(daysAway: daysAway, warmupMinutes: minutes,
                       blocksLeft: Int((Double(level.focusMinutes - minutes) / 5).rounded(.up)))
    }

    // MARK: Within the day

    /// A block that went badly: given up on, cut well short, or rated Scattered or
    /// Restless. A start abandoned within a minute is a misclick, not a struggle, and an
    /// interruption came from outside.
    static func wasRough(_ block: FocusSession) -> Bool {
        if block.roughReason == .interrupted { return false }
        if block.outcome == .abandoned { return block.focusedSeconds >= 60 }
        if block.plannedSeconds > 0, block.focusedSeconds * 4 < block.plannedSeconds * 3 { return true }
        return (block.focusRating ?? 3) <= 2
    }

    /// Minutes to take off the next block after rough ones today: five after one, ten after
    /// two in a row. One that goes well clears it. Small, immediate steps keep the next start
    /// winnable (Bandura, 1977) without waiting days for the ladder to step back.
    func easing(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> Int {
        let today = FocusSession.mergedBlocks(sessions)
            .filter { calendar.isDate($0.startedAt, inSameDayAs: now) && $0.startedAt < now }
            .sorted { $0.startedAt < $1.startedAt }
        // Work that was too hard needs a smaller first step, not a shorter block.
        let rough = today.reversed().prefix { Self.wasRough($0) }.filter { $0.roughReason != .tooHard }.count
        return 5 * min(2, rough)
    }

    /// Minutes off the day's first block after an unpleasant check-in: five for slightly, ten
    /// for worse. Only the first, so low days don't turn into short blocks for good.
    func moodEasing(_ mood: Int?, sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> Int {
        guard let mood, mood <= 3 else { return 0 }
        let started = sessions.contains {
            calendar.isDate($0.startedAt, inSameDayAs: now) && $0.startedAt < now && $0.focusedSeconds >= 5 * 60
        }
        return started ? 0 : mood == 3 ? 5 : 10
    }

    /// The next focus block's length: the warm-up on the way back from time away, or the
    /// plan's level, eased after a rough block today or a low check-in. Never under ten minutes.
    func nextFocusMinutes(sessions: [FocusSession], mood: Int? = nil, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let base = min(reentry(sessions: sessions, now: now, calendar: calendar)?.warmupMinutes ?? level.focusMinutes,
                       level.focusMinutes - moodEasing(mood, sessions: sessions, now: now, calendar: calendar))
        return max(min(10, base), base - easing(sessions: sessions, now: now, calendar: calendar))
    }

    /// The next focus block's length when Settings asks for `setting` minutes. The setting
    /// wins, longer or shorter than the plan's level; the plan only trims it for a while,
    /// after a rough block or days away, by as much as it would trim its own level.
    func focusMinutes(setting: Int, sessions: [FocusSession], mood: Int? = nil, now: Date = Date(), calendar: Calendar = .current) -> Int {
        let trim = max(0, level.focusMinutes - nextFocusMinutes(sessions: sessions, mood: mood, now: now, calendar: calendar))
        guard trim > 0 else { return setting }
        return max(min(10, setting), setting - trim)
    }

    /// What earns a longer break: working well past the bell, being tired, or a block that felt
    /// rough for no stated reason, since tired directed attention needs real rest to recover
    /// (Kaplan, 1995; Albulescu et al., 2022). Pausing a lot or stopping early doesn't, or the
    /// longer break would reward them.
    static func breakExtra(after block: FocusSession?) -> BreakAdvice.Extra? {
        guard let block else { return nil }
        switch block.roughReason {
        case .tired: return .tired
        case .distracted, .tooHard, .interrupted: return nil
        case nil: break
        }
        if let rating = block.focusRating, rating <= 2 { return .rough }
        return block.focusedSeconds >= block.plannedSeconds + 10 * 60 ? .ranOver : nil
    }

    /// The next short break: a third of the block, or the length learned from past breaks, and
    /// five minutes more when the block before it called for it.
    func breakAdvice(sessions: [FocusSession], breaks: [BreakSession], learns: Bool, limits: ClosedRange<Int>,
                     now: Date = Date(), calendar: Calendar = .current) -> BreakAdvice {
        let extra = Self.breakExtra(after: FocusSession.mergedBlocks(sessions).last)
        guard learns else { return BreakAdvice(base: level.breakMinutes, basis: .rule, extra: extra, focusMinutes: level.focusMinutes) }
        let trials = BreakLearner.trials(focusMinutes: level.focusMinutes, sessions: sessions, breaks: breaks, now: now, calendar: calendar)
        // Lengths are only compared after ordinary blocks.
        let learned = BreakLearner.length(rule: level.breakMinutes, focusMinutes: level.focusMinutes, limits: limits,
                                          trials: trials, mayTry: extra == nil)
        return BreakAdvice(base: learned.minutes, basis: learned.basis, extra: extra, focusMinutes: level.focusMinutes)
    }

    /// True when yesterday had no focus but the days before did. Missing one day barely
    /// affects habit formation; missing two in a row is where routines slip (Lally et al., 2010).
    func missedYesterday(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> Bool {
        // A block split across lists is still one block.
        let sessions = FocusSession.mergedBlocks(sessions)
        let today = calendar.startOfDay(for: now)
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let weekBefore = calendar.date(byAdding: .day, value: -7, to: yesterday),
              createdAt < yesterday else { return false }
        let real = sessions.filter { $0.outcome != .abandoned && $0.focusedSeconds >= 10 * 60 }
        let focusedYesterday = real.contains { $0.startedAt >= yesterday && $0.startedAt < today }
        let focusedBefore = real.contains { $0.startedAt >= weekBefore && $0.startedAt < yesterday }
        return !focusedYesterday && focusedBefore
    }

    /// Today's block target: what you've actually been managing lately, plus one, capped by
    /// the plan. After a missed day or time away, one block is the whole goal.
    func todayTarget(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> Int {
        // A block split across lists is still one block.
        let sessions = FocusSession.mergedBlocks(sessions)
        if reentry(sessions: sessions, now: now, calendar: calendar) != nil
            || missedYesterday(sessions: sessions, now: now, calendar: calendar) { return 1 }
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -7, to: today) else { return dailyBlocks }
        let recent = sessions.filter {
            $0.startedAt >= start && $0.startedAt < today && $0.outcome != .abandoned && $0.focusedSeconds >= 10 * 60
        }
        let activeDays = Set(recent.map { calendar.startOfDay(for: $0.startedAt) }).count
        guard activeDays >= 2 else { return dailyBlocks }
        let typical = Int((Double(recent.count) / Double(activeDays)).rounded())
        return max(1, min(dailyBlocks, typical + 1))
    }

    enum Adjustment: Equatable, Sendable { case levelUp, stepBack }

    /// What the evidence says to do next, if anything.
    func adjustment(sessions: [FocusSession], calendar: Calendar = .current) -> Adjustment? {
        let progress = progress(sessions: sessions, calendar: calendar)
        // Stepping back is checked first, and a climb never follows a rough block: how the
        // last block felt matters more than how many came before it.
        if levelIndex > 0, progress.isStruggling { return .stepBack }
        if !isFinalLevel, progress.isComplete, progress.roughStreak == 0 { return .levelUp }
        return nil
    }

    /// Blocks finished today at (or above) the current length.
    func blocksToday(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> Int {
        // A block split across lists is still one block.
        let sessions = FocusSession.mergedBlocks(sessions)
        return sessions.filter {
            calendar.isDate($0.startedAt, inSameDayAs: now) && $0.outcome != .abandoned
                && $0.focusedSeconds >= level.focusMinutes * 60
        }.count
    }

    /// Rough days to reach the target if you hit the daily blocks on most days.
    var estimatedDaysToTarget: Int {
        let remaining = max(0, levels.count - 1 - levelIndex)
        let daysPerRung = max(FocusPlan.daysPerLevel, Int(ceil(Double(FocusPlan.blocksPerLevel) / Double(dailyBlocks))))
        return remaining * daysPerRung
    }

    // MARK: Phases

    enum Phase: String, Sendable {
        case reset, build, extend, sustain
    }

    struct PhaseInfo: Sendable {
        let phase: Phase
        let title: String
        let focus: String
        let sources: [Citation.ID]
    }

    func daysSinceStart(now: Date = Date(), calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: createdAt), to: calendar.startOfDay(for: now)).day ?? 0
    }

    func phase(now: Date = Date(), calendar: Calendar = .current) -> PhaseInfo {
        let day = daysSinceStart(now: now, calendar: calendar)
        if isFinalLevel {
            let left = max(0, FocusPlan.habitDays - day)
            return PhaseInfo(
                phase: .sustain, title: "Sustain",
                focus: left > 0
                    ? "You've reached your target. Keep the same time and place for about \(left) more days and starting becomes automatic."
                    : "Your routine should be a habit by now. Keep it regular. Missing a day won't undo it.",
                sources: [.habitFormation, .implementationIntentions])
        }
        if day < 7 {
            return PhaseInfo(
                phase: .reset, title: "Reset",
                focus: "Week one is about starting, not stamina. Start at the same time each day and keep your phone in another room.",
                sources: [.implementationIntentions, .phonePresence, .selfEfficacy])
        }
        if Double(levelIndex) >= Double(levels.count - 1) * 0.6 {
            return PhaseInfo(
                phase: .extend, title: "Extend",
                focus: "Your blocks are getting long. Take real breaks: away from screens, outside or moving.",
                sources: [.vigilanceWork, .natureAttention, .exerciseCognition])
        }
        return PhaseInfo(
            phase: .build, title: "Build",
            focus: "You climb five minutes at a time. Finish full-length blocks on different days and the plan moves you up.",
            sources: [.proximalGoals, .goalSetting, .progressMonitoring])
    }

    // MARK: Guidance

    /// House rules that follow from what pulls you away.
    var rules: [PlanGuidance] {
        var rules = [
            PlanGuidance(title: "Starting is the whole job",
                         detail: "On hard days, aim to start one block. Each small win makes the next one feel doable.",
                         sources: [.selfEfficacy, .proximalGoals])
        ]
        let d = Set(answers.distractions)
        if d.contains(.phone) {
            rules.append(PlanGuidance(title: "Phone out of the room",
                                      detail: "In another room, not face down or on silent. Having it nearby lowers working memory.",
                                      sources: [.phonePresence, .notificationCost]))
        }
        if d.contains(.socialMedia) || d.contains(.video) {
            rules.append(PlanGuidance(title: "No feeds until the reward",
                                      detail: "Short-form feeds make it harder to remember what you meant to do, and part of your attention stays on them.",
                                      sources: [.shortFormVideo, .attentionResidue]))
        }
        if d.contains(.games) {
            rules.append(PlanGuidance(title: "Games are the reward, not the break",
                                      detail: "Play after the last block. An enjoyable activity reinforces the work it follows.",
                                      sources: [.premackPrinciple]))
        }
        if d.contains(.messages) {
            rules.append(PlanGuidance(title: "Messages wait for the long break",
                                      detail: "Notifications off for the sitting; batch replies. Each switch costs attention and adds stress.",
                                      sources: [.notificationCost, .interruptionCost, .attentionResidue]))
        }
        if d.contains(.restlessThoughts) {
            rules.append(PlanGuidance(title: "Park stray thoughts",
                                      detail: "Keep a 'later' list beside you. Writing a concrete plan for a nagging task stops it intruding.",
                                      sources: [.planMaking, .mindWandering]))
        }
        rules.append(PlanGuidance(title: "Same time, same place",
                                  detail: "Start at \(answers.energy.window). A set time and place makes starting far more likely and builds the habit.",
                                  sources: [.implementationIntentions, .habitFormation, .circadianCognition]))
        rules.append(PlanGuidance(title: "Let the numbers decide",
                                  detail: "Pomofocus records every block. Tracking your progress is one of the most reliable ways to reach a goal.",
                                  sources: [.progressMonitoring]))
        return rules
    }

    /// Low-stimulation breaks: they let directed attention recover instead of spending it.
    var breakMenu: [PlanGuidance] {
        var menu = [
            PlanGuidance(title: "Look out of a window, as far away as you can", detail: "Natural views let attention recover.",
                         sources: [.restorationTheory, .natureAttention]),
            PlanGuidance(title: "Step outside for a few minutes", detail: "Time outdoors improves directed attention afterwards.",
                         sources: [.natureAttention]),
            PlanGuidance(title: "Walk to another room and back", detail: "Brief movement helps attention.",
                         sources: [.exerciseCognition, .microBreaks]),
            PlanGuidance(title: "Stand up and stretch your back and shoulders", detail: "Physical micro-breaks reduce fatigue.",
                         sources: [.microBreaks]),
            PlanGuidance(title: "Refill your water and drink a full glass", detail: "A real pause away from the screen.",
                         sources: [.microBreaks]),
            PlanGuidance(title: "A minute of slow belly breathing", detail: "Slow breathing practice improves sustained attention.",
                         sources: [.diaphragmaticBreathing]),
        ]
        switch answers.breakHabit {
        case .scroll:
            menu.insert(PlanGuidance(title: "Leave the phone where it is. Walk a lap of the room instead",
                                     detail: "Feeds on a break carry over into the next block.",
                                     sources: [.shortFormVideo, .exerciseCognition]), at: 0)
        case .snack:
            menu.insert(PlanGuidance(title: "Have some fruit or nuts away from the screen",
                                     detail: "Rest without a screen.", sources: [.microBreaks]), at: 0)
        case .move:
            menu.insert(PlanGuidance(title: "Ten squats or a quick walk around the block",
                                     detail: "A short bout of exercise sharpens attention.", sources: [.exerciseCognition]), at: 0)
        case .mix: break
        }
        return menu
    }

    func breakIdea(seed: Int) -> String {
        let menu = breakMenu
        return menu[abs(seed) % menu.count].title
    }

    var reward: PlanGuidance {
        let reward = answers.reward.trimmingCharacters(in: .whitespacesAndNewlines)
        return PlanGuidance(
            title: reward.isEmpty ? "Something you enjoy, after the last block of the day" : reward,
            detail: "Only after the day's last block. A reward that follows the work reinforces it.",
            sources: [.premackPrinciple])
    }

    /// Why the ladder works the way it does.
    static let ladderGuidance = PlanGuidance(
        title: "How levels work",
        detail: "Small, specific steps beat one distant goal. You move up after \(blocksPerLevel) full blocks on \(daysPerLevel)+ days with at least \(Int(levelUpCompletion * 100))% of blocks finished, and step back a level if under \(Int(stepBackCompletion * 100))% are.",
        sources: [.proximalGoals, .goalSetting, .selfEfficacy])

    static let breakGuidance = PlanGuidance(
        title: "Why breaks start at a third of the block",
        detail: "Holding attention is hard work and fades without rest. From there the length moves toward what your next blocks go best after.",
        sources: [.vigilanceWork, .breaksVigilance, .microBreaks])
}

extension FocusPlanAnswers.Energy {
    var window: String {
        switch self {
        case .morning: "the same time each morning"
        case .afternoon: "the same time each afternoon"
        case .evening: "the same time each evening"
        case .lateNight: "the same time each night"
        }
    }
}

// MARK: - Metrics

/// Measurements of your focus over a window of days, from the blocks you record.
struct FocusMetrics: Equatable, Sendable {
    /// Share of focus blocks finished at their full planned length.
    let completionRate: Double?
    /// Median of each block's longest stretch without a pause, in minutes.
    let unbrokenMinutes: Double?
    /// Average pauses per block.
    let pausesPerBlock: Double?
    /// How tightly the day's first block starts around its usual time, in minutes
    /// (median absolute deviation). Smaller means a steadier routine.
    let startSpreadMinutes: Double?
    let activeDays: Int
    let blocks: Int

    static func measure(sessions: [FocusSession], from start: Date, to end: Date, calendar: Calendar = .current) -> FocusMetrics {
        let window = sessions.filter { $0.startedAt >= start && $0.startedAt < end && $0.focusedSeconds > 0 }
        guard !window.isEmpty else {
            return FocusMetrics(completionRate: nil, unbrokenMinutes: nil, pausesPerBlock: nil, startSpreadMinutes: nil, activeDays: 0, blocks: 0)
        }
        let full = window.filter { $0.outcome != .abandoned && $0.focusedSeconds >= $0.plannedSeconds }
        let longest = window.map { session -> Double in
            let stretches = (session.activeIntervals ?? []).compactMap { interval in
                interval.endedAt.map { $0.timeIntervalSince(interval.startedAt) }
            }
            return (stretches.max() ?? Double(session.focusedSeconds)) / 60
        }
        let pauses = window.map { Double(max(0, ($0.activeIntervals?.count ?? 1) - 1)) }
        let byDay = Dictionary(grouping: window) { calendar.startOfDay(for: $0.startedAt) }
        let firstStarts = byDay.values.compactMap { day -> Double? in
            guard let first = day.min(by: { $0.startedAt < $1.startedAt }) else { return nil }
            let parts = calendar.dateComponents([.hour, .minute], from: first.startedAt)
            return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
        }
        let spread: Double? = firstStarts.count >= 2 ? {
            let center = median(firstStarts)
            return median(firstStarts.map { abs($0 - center) })
        }() : nil
        return FocusMetrics(
            completionRate: Double(full.count) / Double(window.count),
            unbrokenMinutes: median(longest),
            pausesPerBlock: pauses.reduce(0, +) / Double(pauses.count),
            startSpreadMinutes: spread,
            activeDays: byDay.count,
            blocks: window.count
        )
    }

    /// This week and the week before, ending now.
    static func weekOverWeek(sessions: [FocusSession], now: Date = Date(), calendar: Calendar = .current) -> (current: FocusMetrics, previous: FocusMetrics) {
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let start = calendar.date(byAdding: .day, value: -7, to: end) ?? now
        let earlier = calendar.date(byAdding: .day, value: -7, to: start) ?? now
        return (measure(sessions: sessions, from: start, to: end, calendar: calendar),
                measure(sessions: sessions, from: earlier, to: start, calendar: calendar))
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let mid = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }
}

/// A short first block offered after days away, for people without a focus plan. A plan
/// already shortens the first blocks back by itself.
enum Warmup {
    static let minutes = 10

    /// The last block that counts, from which time away is measured.
    static func lastBlock(_ sessions: [FocusSession]) -> Date? {
        sessions.lazy.filter { $0.outcome != .abandoned && $0.focusedSeconds >= 10 * 60 }.map(\.startedAt).max()
    }

    /// Whole days missed since then, once there are as many as a plan would ease you in after.
    static func daysAway(since last: Date?, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let last else { return nil }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day ?? 0
        return days - 1 >= FocusPlan.reentryAfterDays ? days - 1 : nil
    }
}
