import AppKit
import Foundation
import PomofocusShared
import Observation
import UniformTypeIdentifiers
import UserNotifications

/// Observed with the Observation framework, so a view only redraws when a property it
/// actually reads changes. The once-a-second clock no longer redraws the dashboard, the
/// history list, or anything else that does not show the time.
@MainActor
@Observable
final class AppModel {
    private(set) var data: AppData = .starter {
        didSet { invalidateDerivedData() }
    }
    var phase: TimerPhase = .focus {
        didSet { if phase != oldValue { timerStateChanged() } }
    }
    var status: TimerStatus = .idle {
        didSet { if status != oldValue { timerStateChanged() } }
    }
    /// A focus block is counting, so notifications can be silenced (Settings → Experience).
    /// Notifications are silenced while a focus block runs, and back on the moment it ends:
    /// overtime isn't quiet time, or the "time for a break" alert would be silenced too.
    var isQuietTime: Bool { phase == .focus && status == .running }
    /// A focus block is under way, paused or past its time included: when sites are blocked.
    var isFocusBlockActive: Bool { phase == .focus && status != .idle && !isBreathing }

    private func timerStateChanged() {
        FocusQuiet.shared.update(quiet: isQuietTime)
        StudyGroup.shared.hostTimerChanged()
        CrewLink.shared.timerChanged()
        SiteBlocker.shared.update(active: isFocusBlockActive)
        updateTimelapse()
    }

    private func updateTimelapse() {
        Timelapse.shared.update(recording: phase == .focus && (status == .running || status == .overtime) && !isBreathing,
                                live: Timelapse.shared.everOn ? timelapseLive : nil)
    }

    /// The blocks of the sitting so far, merged the way the session summary counts them.
    private func runBlocks(since start: Date?) -> [FocusSession] {
        guard let start else { return [] }
        return FocusSession.mergedBlocks(data.sessions
            .filter { $0.startedAt >= start && $0.outcome != .abandoned && $0.focusedSeconds > 0 })
    }

    /// What the timelapse's corner readout says about this block.
    private var timelapseLive: TimelapseLive {
        // List names go on the video only if asked for: a shared video shows what's on it.
        let list = UserDefaults.standard.bool(forKey: Timelapse.listNamesKey) ? selectedTask?.name : nil
        let blocks = runBlocks(since: data.runStartedAt)
        return TimelapseLive(block: blocks.count + 1,
                             list: list == "Uncategorized" ? nil : list,
                             focusedSeconds: TimeInterval(blocks.reduce(0) { $0 + $1.focusedSeconds } + elapsedSeconds))
    }

    /// The numbers for the timelapse's last two seconds.
    private func timelapseEndCard(since start: Date) -> TimelapseEndCard {
        let blocks = runBlocks(since: start)
        // Each part counts for its own list, so this reads the parts, not the joined blocks.
        let parts = data.sessions.filter { $0.startedAt >= start && $0.outcome != .abandoned && $0.focusedSeconds > 0 }
        let byList = Dictionary(grouping: parts.filter { $0.taskName != "Uncategorized" }, by: \.taskName)
            .mapValues { $0.reduce(0) { $0 + $1.focusedSeconds } }
        let first = blocks.first?.startedAt, last = blocks.map(\.endedAt).max()
        return TimelapseEndCard(focusedSeconds: blocks.reduce(0) { $0 + $1.focusedSeconds },
                                blocks: blocks.count,
                                topList: UserDefaults.standard.bool(forKey: Timelapse.listNamesKey)
                                    ? byList.max { $0.value < $1.value }?.key : nil,
                                streakDays: analytics.currentStreak,
                                hours: Timelapse.showsClock ? first.flatMap { first in last.map { TimelapseClock.range(first, $0) } } : nil,
                                quality: quality(of: blocks))
    }

    /// How a session's blocks were rated, in a word.
    private func quality(of blocks: [FocusSession]) -> String? {
        let ratings = blocks.compactMap(\.focusRating)
        return ratings.isEmpty ? nil : FocusQuality.word(for: Double(ratings.reduce(0, +)) / Double(ratings.count))
    }
    var selectedTaskID: UUID?
    var intention = ""
    var note = ""
    var noteImages: [SessionImageAttachment] = []
    var remainingSeconds = 25 * 60
    var elapsedSeconds = 0
    var pausedSeconds = 0
    var plannedSeconds = 25 * 60
    var isOvertime = false
    var breathingRemaining = 0
    var completedFocusCycleCount = 0
    var reflectionSession: FocusSession? {
        didSet {
            // However the rating ended, the timelapse waiting for it can finish.
            guard oldValue != nil, reflectionSession == nil, let started = ratedRunStart else { return }
            ratedRunStart = nil
            Timelapse.shared.rated(quality: quality(of: runBlocks(since: started)))
        }
    }
    /// The start of the session that just ended, until it has been rated or skipped.
    @ObservationIgnored private var ratedRunStart: Date?
    /// Awards waiting to be shown, oldest first.
    var awardQueue: [AwardID] = []
    /// The award on screen: a new one being celebrated, or one opened from the Awards tab.
    var shownAward: ShownAward?
    /// The rank view on screen, and whether it's celebrating a move up.
    var shownRank: ShownRank?
    fileprivate var rankIsWaiting = false
    /// The pack being opened.
    var shownPack: Pack?
    /// Ending the session: new medals and ranks wait for the summary to come and go.
    @ObservationIgnored fileprivate var isEndingSession = false
    /// Packs as they were when this sitting's first block ended, and the rolls since. Only
    /// good for the sitting that began at `run`.
    @ObservationIgnored fileprivate var sittingPacks: (run: Date?, before: PackState, rolls: [PackState.Roll])?
    @ObservationIgnored fileprivate var rankCache: (sessions: [FocusSession], day: Date, standing: RankStanding, hours: Double?)?
    /// Set when the away guard paused an overtime timer; the moment counting stopped.
    var awayPausedAt: Date?
    /// The end-of-day wrap-up sheet.
    var showsWrapUp = false
    /// The daily "How are you feeling?" check-in sheet.
    var showsMoodCheckIn = false
    /// The "Your week" sheet, open on the week starting here.
    var weekSheetStart: Date?
    /// The "Your year in focus" cards, open on this year.
    var yearSheet: Int?
    /// The last day wrapped up, kept here so the evening banner hides as soon as it's done.
    var lastWrapUpDay: Date?
    /// The blocks a session-end rating applies to (empty when rating a single block).
    var reflectionRunIDs: [UUID] = []
    @ObservationIgnored private var awayStartedAt: Date?
    @ObservationIgnored private var awayObserversStarted = false
    var awaitingNextPhase: TimerPhase?
    var storageError: String?
    private(set) var activityIntervals: [ActivityInterval] = []

    @ObservationIgnored private var timer: Timer?
    /// Keeps App Nap from holding back the clock while something is timing. A napping app's
    /// timers can fire seconds late, which left the menu bar behind the widget.
    @ObservationIgnored private var timingActivity: NSObjectProtocol?
    @ObservationIgnored private var lastTick = Date()
    private var sessionStartedAt: Date?
    @ObservationIgnored private var lastPersistSecond = 0
    @ObservationIgnored private var lastWidgetSyncSecond = 0
    private var breathingEndsAt: Date?
    @ObservationIgnored private var lastOvertimeReminderMarks = OvertimeReminder.Marks.zero
    @ObservationIgnored private let ambientPlayer = AmbientSoundPlayer()
    @ObservationIgnored private let cuePlayer = CueSoundPlayer()
    @ObservationIgnored private var ambientPreviewToken: UUID?

    // Derived collections are rebuilt lazily, once per change to `data`, instead of
    // being re-sorted and re-aggregated on every view evaluation.
    @ObservationIgnored private var cachedSessions: [FocusSession]?
    @ObservationIgnored private var cachedBreaks: [BreakSession]?
    @ObservationIgnored private var cachedAnalytics: AnalyticsSnapshot?
    @ObservationIgnored private var cachedTodayFocus: (day: Date, seconds: Int)?
    @ObservationIgnored private var cachedTodoStats: [UUID: TodoStats]?

    var tasks: [FocusTask] { data.tasks.filter { !$0.isArchived } }
    var sessions: [FocusSession] {
        let source = data.sessions
        if let cachedSessions { return cachedSessions }
        let sorted = source.sorted { $0.startedAt > $1.startedAt }
        cachedSessions = sorted
        return sorted
    }
    var breakSessions: [BreakSession] {
        let source = data.breaks ?? []
        if let cachedBreaks { return cachedBreaks }
        let sorted = source.sorted { $0.startedAt > $1.startedAt }
        cachedBreaks = sorted
        return sorted
    }
    var settings: NonnaSettings { data.settings }
    var analytics: AnalyticsSnapshot {
        let (sessions, tasks) = (data.sessions, data.tasks)
        if let cachedAnalytics { return cachedAnalytics }
        let snapshot = AnalyticsSnapshot.calculate(sessions: sessions, tasks: tasks)
        cachedAnalytics = snapshot
        return snapshot
    }

    /// Focus recorded today, not counting the block that is running now.
    var todayRecordedFocusSeconds: Int {
        let source = data.sessions
        let today = Calendar.current.startOfDay(for: Date())
        if let cachedTodayFocus, cachedTodayFocus.day == today { return cachedTodayFocus.seconds }
        let seconds = source
            .filter { Calendar.current.isDate($0.startedAt, inSameDayAs: today) && $0.outcome != .abandoned }
            .reduce(0) { $0 + $1.focusedSeconds }
        cachedTodayFocus = (today, seconds)
        return seconds
    }

    /// Today's completed blocks, counting a block split across lists once.
    func refreshTodayCycleCount() {
        completedFocusCycleCount = FocusSession.mergedBlocks(data.sessions.filter {
            Calendar.current.isDateInToday($0.startedAt)
        }).filter { $0.outcome == .completed }.count
    }

    private func invalidateDerivedData() {
        cachedSessions = nil
        cachedBreaks = nil
        cachedAnalytics = nil
        cachedTodayFocus = nil
        cachedTodoStats = nil
    }
    var activeTimerStartedAt: Date? { sessionStartedAt }

    var selectedTask: FocusTask? {
        data.tasks.first { $0.id == selectedTaskID }
    }

    var progress: Double {
        guard plannedSeconds > 0 else { return 0 }
        return min(1, max(0, Double(elapsedSeconds) / Double(plannedSeconds)))
    }

    var displaySeconds: Int {
        if breathingRemaining > 0 { return breathingRemaining }
        return isOvertime ? max(0, elapsedSeconds - plannedSeconds) : remainingSeconds
    }

    static let breathingCycleCount = 3
    static let breathingInhaleSeconds = 4
    static let breathingExhaleSeconds = 6
    static let breathingCycleSeconds = breathingInhaleSeconds + breathingExhaleSeconds
    static let breathingTotalSeconds = breathingCycleCount * breathingCycleSeconds

    var isBreathing: Bool { breathingRemaining > 0 }

    /// The clock's value read without subscribing to it, for a view whose window is off
    /// screen: it shows the last value and isn't redrawn each second until it's seen again.
    var unobservedDisplaySeconds: Int {
        if _breathingRemaining > 0 { return _breathingRemaining }
        return _isOvertime ? max(0, _elapsedSeconds - _plannedSeconds) : _remainingSeconds
    }

    var unobservedRemainingSeconds: Int { _remainingSeconds }

    var unobservedElapsedSeconds: Int { _elapsedSeconds }

    var unobservedProgress: Double {
        guard _plannedSeconds > 0 else { return 0 }
        return min(1, max(0, Double(_elapsedSeconds) / Double(_plannedSeconds)))
    }

    var breathingStage: BreathingStage {
        let elapsed = max(0, Self.breathingTotalSeconds - breathingRemaining)
        return elapsed % Self.breathingCycleSeconds < Self.breathingInhaleSeconds ? .inhale : .exhale
    }

    /// How full the menu-bar tank should be during the opening breath ritual:
    /// it rises over the inhale and falls over the exhale, smoothly rather than per second.
    var breathFill: Double? {
        guard isBreathing, let end = breathingEndsAt else { return nil }
        let remaining = max(0, end.timeIntervalSinceNow)
        let elapsed = Double(Self.breathingTotalSeconds) - remaining
        let inCycle = elapsed.truncatingRemainder(dividingBy: Double(Self.breathingCycleSeconds))
        if inCycle < Double(Self.breathingInhaleSeconds) {
            return inCycle / Double(Self.breathingInhaleSeconds)
        }
        return 1 - (inCycle - Double(Self.breathingInhaleSeconds)) / Double(Self.breathingExhaleSeconds)
    }

    var breathingCycle: Int {
        let elapsed = max(0, Self.breathingTotalSeconds - breathingRemaining)
        return min(Self.breathingCycleCount, elapsed / Self.breathingCycleSeconds + 1)
    }

    var cycleNextPhase: TimerPhase? {
        if isOvertime { return phase == .focus ? upcomingBreakPhase() : .focus }
        return awaitingNextPhase
    }

    var canAdvanceCycle: Bool { cycleNextPhase != nil }

    var nextActionTitle: String {
        guard let next = cycleNextPhase else { return "Next" }
        let minutes = duration(for: next) / 60
        return next == .focus ? "Next: \(minutes) min focus" : "Next: \(minutes) min break"
    }

    /// The app's one model, for actions run from Spotlight, Shortcuts and Siri.
    static weak var current: AppModel?

    init() {
        Self.current = self
        StudyGroup.shared.model = self
        CrewLink.shared.model = self
        Task { await load() }
    }

    /// The one-second clock only exists while something is timing (breathing, running,
    /// overtime, or paused). An idle app schedules no wakeups at all.
    private func ensureTicking() {
        syncMenuPulse()
        if timingActivity == nil {
            timingActivity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep], reason: "Timing a focus block"
            )
        }
        guard timer == nil else { return }
        let clock = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        clock.tolerance = 0.05
        // .common keeps the clock moving while a menu is open or a list is scrolling.
        RunLoop.main.add(clock, forMode: .common)
        timer = clock
    }

    private func stopTickingIfIdle() {
        guard status == .idle, !isBreathing else { return }
        timer?.invalidate()
        timer = nil
        if let timingActivity { ProcessInfo.processInfo.endActivity(timingActivity) }
        timingActivity = nil
        syncMenuPulse()
    }

    /// Ticks only while the menu bar has something moving (the breath, or the overtime
    /// blink). It lives on its own tiny object, so the fast pulse redraws the menu-bar
    /// label and nothing else.
    @ObservationIgnored let menuPulse = MenuPulse()
    @ObservationIgnored private var pulseTimer: Timer?

    func syncMenuPulse() {
        let wanted: TimeInterval? = isBreathing ? 1.0 / 12
            : (isOvertime && settings.overtimeAlert && status == .overtime) ? 0.5
            : nil
        guard pulseTimer?.timeInterval != wanted else { return }
        pulseTimer?.invalidate()
        pulseTimer = nil
        guard let wanted else {
            menuPulse.tick &+= 1   // one last redraw so the chip settles
            return
        }
        let pulse = Timer(timeInterval: wanted, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuPulse.tick &+= 1 }
        }
        pulse.tolerance = wanted * 0.1
        RunLoop.main.add(pulse, forMode: .common)
        pulseTimer = pulse
    }

    func load() async {
        do {
            data = try await LocalStore.shared.load()
            applyTheme()
            hasLoaded = true
            // Picks up a block restored at launch, or turns Do Not Disturb back off if the
            // app was closed mid-block last time.
            FocusQuiet.shared.update(quiet: isQuietTime)
            SiteBlocker.shared.update(active: isFocusBlockActive)
            CrewLink.shared.start()
            startAwayObservers()
            startControlObservers()
            // Today's pomodoro count starts again at midnight, even with the app left open.
            NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refreshTodayCycleCount()
                    YearNotifications.shared.announceIfReady()
                }
            }
            // December: "Your Pomofocus Wrapped is available", once a year.
            YearNotifications.shared.start(model: self)
            // 0.21.0 stored estimates as pomodoros; they're minutes now.
            if data.todos?.contains(where: { $0.estimate != nil }) == true {
                data.todos = data.todos?.map { todo in
                    var todo = todo
                    if let count = todo.estimate {
                        if todo.minutes == nil { todo.minutes = count * data.settings.focusMinutes }
                        todo.estimate = nil
                    }
                    return todo
                }
            }
            // Counts past work the first time, quietly.
            evaluateAwards(reveal: false)
            settlePacks()
            selectedTaskID = data.draft?.taskID ?? tasks.first?.id
            intention = data.draft?.intention ?? ""
            selectedTodoID = data.draft?.todoID
            note = data.draft?.note ?? ""
            noteImages = data.draft?.attachments ?? []
            awaitingNextPhase = data.pendingPhase
            refreshTodayCycleCount()
            applyIdleDuration()
            if awaitingNextPhase != nil {
                remainingSeconds = 0
                elapsedSeconds = plannedSeconds
            }
            if let snapshot = data.activeTimer {
                restore(snapshot)
                ensureTicking()
            }
            if data.runStartedAt == nil, data.activeTimer != nil || data.pendingPhase != nil {
                data.runStartedAt = inferredRunStart()
            }
            evaluatePlanProgress()
            synchronizeWidget()
            runPendingControl()
        } catch {
            storageError = "Could not read local data: \(error.localizedDescription)"
        }
    }

    func updateSettings(_ mutate: (inout NonnaSettings) -> Void) {
        let previousAmbientSound = data.settings.ambientSound
        let previousMinutes = data.settings.focusMinutes
        mutate(&data.settings)
        // Picking a length yourself replaces the short block.
        if data.settings.focusMinutes != previousMinutes || !data.settings.offersWarmup { isWarmingUp = false }
        applyTheme()
        if status == .idle { applyIdleDuration() }
        ambientPlayer.setVolume(data.settings.ambientVolume)
        if previousAmbientSound != data.settings.ambientSound {
            syncAmbientPlayback()
        }
        save()
    }

    func previewAmbientSound() {
        let sound = settings.ambientSound
        guard sound != .off else {
            ambientPlayer.stop()
            ambientPreviewToken = nil
            return
        }

        let token = UUID()
        ambientPreviewToken = token
        ambientPlayer.start(sound, volume: settings.ambientVolume)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, self.ambientPreviewToken == token else { return }
            if self.phase == .focus, self.status == .running || self.status == .overtime {
                self.syncAmbientPlayback()
            } else {
                self.ambientPlayer.stop()
                self.ambientPreviewToken = nil
            }
        }
    }

    func addTask(name: String, colorHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let task = FocusTask(name: trimmed, colorHex: colorHex)
        data.tasks.append(task)
        // A new list becomes the timer's list only when nothing is running.
        if status == .idle {
            selectedTaskID = task.id
            persistDraft()
        } else {
            save()
        }
    }

    func archiveTask(_ id: UUID) {
        guard let index = data.tasks.firstIndex(where: { $0.id == id }) else { return }
        data.tasks[index].isArchived = true
        if selectedTaskID == id { selectedTaskID = tasks.first?.id }
        save()
    }

    func pasteImageFromClipboard() {
        guard let image = NSImage(pasteboard: .general) else {
            storageError = "Copy an image first, then choose Paste image."
            return
        }
        importImages([image])
    }

    func chooseImages() {
        let panel = NSOpenPanel()
        panel.title = "Add images to this session"
        panel.prompt = "Add"
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        importImageFiles(panel.urls)
    }

    func importImageFiles(_ urls: [URL]) {
        let images = urls.compactMap { NSImage(contentsOf: $0) }
        guard !images.isEmpty else {
            storageError = "Pomofocus could not read that image."
            return
        }
        importImages(images)
    }

    func updateImageWidth(_ width: Double, for id: UUID) {
        guard let index = noteImages.firstIndex(where: { $0.id == id }) else { return }
        noteImages[index].displayWidth = min(360, max(140, width))
        if status == .idle { persistDraft() }
    }

    func updateImageCaption(_ caption: String, for id: UUID) {
        guard let index = noteImages.firstIndex(where: { $0.id == id }) else { return }
        noteImages[index].caption = caption
        if status == .idle { persistDraft() }
    }

    func moveImage(_ id: UUID, by offset: Int) {
        guard let source = noteImages.firstIndex(where: { $0.id == id }) else { return }
        let destination = min(noteImages.count - 1, max(0, source + offset))
        guard source != destination else { return }
        let attachment = noteImages.remove(at: source)
        noteImages.insert(attachment, at: destination)
        status == .idle ? persistDraft() : persistActiveTimer()
    }

    func removeImage(_ id: UUID) {
        guard let index = noteImages.firstIndex(where: { $0.id == id }) else { return }
        let attachment = noteImages.remove(at: index)
        Task {
            try? await LocalStore.shared.deleteImage(named: attachment.fileName)
        }
        status == .idle ? persistDraft() : persistActiveTimer()
    }

    func persistDraft() {
        guard status == .idle else { return }
        syncDraft()
        // Drafts change on every keystroke; the widget only needs the settled text.
        save(synchronizesWidget: false)
        scheduleWidgetSync()
    }

    @ObservationIgnored private var widgetSyncTask: Task<Void, Never>?

    private func scheduleWidgetSync() {
        widgetSyncTask?.cancel()
        widgetSyncTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.synchronizeWidget()
        }
    }

    func selectPhase(_ selectedPhase: TimerPhase) {
        guard selectedPhase != phase else { return }

        if isBreathing {
            breathingRemaining = 0
            breathingEndsAt = nil
        } else if status != .idle {
            if phase == .focus {
                let outcome: SessionOutcome = elapsedSeconds >= plannedSeconds ? .completed : .finishedEarly
                finish(outcome: outcome)
            } else {
                finish(showsReflection: false)
            }
        }

        awaitingNextPhase = nil
        data.pendingPhase = nil
        ownBreakMinutes = nil
        phase = selectedPhase
        applyIdleDuration()
        persistDraft()
    }

    func openImage(_ attachment: SessionImageAttachment) {
        guard let url = LocalStore.attachmentURL(for: attachment.fileName) else { return }
        NSWorkspace.shared.open(url)
    }

    func start() {
        guard status == .idle else {
            if status == .paused { resume() }
            return
        }
        guard breathingRemaining == 0 else { return }
        if phase == .focus, settings.breathingEnabled {
            breathingRemaining = Self.breathingTotalSeconds
            breathingEndsAt = Date().addingTimeInterval(TimeInterval(Self.breathingTotalSeconds))
            lastTick = Date()
            ensureTicking()
            StudyGroup.shared.hostTimerChanged()
            return
        }
        beginTimer()
    }

    func skipBreathing() {
        // In a group the leader decides when the block starts.
        guard breathingRemaining > 0, !StudyGroup.shared.isFollowing else { return }
        breathingRemaining = 0
        breathingEndsAt = nil
        beginTimer()
    }

    func cancelBreathing() {
        breathingRemaining = 0
        breathingEndsAt = nil
        applyIdleDuration()
        persistDraft()
        stopTickingIfIdle()
        StudyGroup.shared.hostTimerChanged()
    }

    private func beginTimer() {
        breathingRemaining = 0
        breathingEndsAt = nil
        data.draft = nil
        awaitingNextPhase = nil
        data.pendingPhase = nil
        lastOvertimeReminderMarks = .zero
        let now = Date()
        // A sitting starts with its first block. It runs past midnight happily; only one
        // left idle for many hours is treated as over, so it never swallows the next one.
        if !hasOpenRun {
            data.runStartedAt = now
        }
        sessionStartedAt = now
        lastTick = now
        activityIntervals = [ActivityInterval(startedAt: now, endedAt: nil)]
        elapsedSeconds = 0
        pausedSeconds = 0
        isOvertime = false
        plannedSeconds = duration(for: phase)
        if phase == .focus {
            isWarmingUp = false
            answerWarmup()
        }
        remainingSeconds = plannedSeconds
        status = .running
        requestNotifications()
        play(.start)
        syncAmbientPlayback()
        persistActiveTimer()
        ensureTicking()
    }

    func togglePause() {
        let now = Date()
        switch status {
        case .running, .overtime:
            closeCurrentActivityInterval(at: now)
            refreshTrackedDurations(at: now)
            status = .paused
            play(.pause)
            ambientPlayer.pause()
        case .paused:
            resume(at: now)
        case .idle:
            break
        }
        lastTick = now
        syncMenuPulse()
        persistActiveTimer()
    }

    private func resume(at date: Date = Date()) {
        awayPausedAt = nil
        startActivityInterval(at: date)
        status = isOvertime ? .overtime : .running
        lastTick = date
        play(.resume)
        syncAmbientPlayback()
    }

    func finish(outcome: SessionOutcome? = nil, showsReflection: Bool = true) {
        guard status != .idle, let started = sessionStartedAt else { return }
        settleTyping()
        let endedAt = Date()
        closeCurrentActivityInterval(at: endedAt)
        refreshTrackedDurations(at: endedAt)
        if phase == .focus {
            let resolved: SessionOutcome = outcome ?? (elapsedSeconds >= plannedSeconds ? .completed : .finishedEarly)
            let session = FocusSession(
                taskID: selectedTaskID,
                taskName: selectedTask?.name ?? "Uncategorized",
                intention: intention.trimmingCharacters(in: .whitespacesAndNewlines),
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                startedAt: started,
                endedAt: endedAt,
                focusedSeconds: elapsedSeconds,
                pausedSeconds: pausedSeconds,
                plannedSeconds: plannedSeconds,
                outcome: resolved,
                focusRating: nil,
                attachments: noteImages.isEmpty ? nil : noteImages,
                activeIntervals: activityIntervals,
                todoID: selectedTodoID,
                studiedWith: StudyGroup.shared.friends.isEmpty ? nil : StudyGroup.shared.friends
            )
            if elapsedSeconds > 0, !blockSegments.isEmpty {
                // The block switched tasks part-way: record each part under its own.
                let parts = TaskSwitch.parts(of: session, segments: blockSegments)
                data.sessions.append(contentsOf: parts)
                if resolved == .completed { completedFocusCycleCount += 1 }
                evaluatePlanProgressUnlessRatingIsComing()
                if showsReflection, settings.rateFocus == .everyBlock, let last = parts.last {
                    reflectionRunIDs = parts.map(\.id)
                    reflectionSession = last
                }
            } else if elapsedSeconds > 0 {
                data.sessions.append(session)
                if resolved == .completed { completedFocusCycleCount += 1 }
                evaluatePlanProgressUnlessRatingIsComing()
                if showsReflection, settings.rateFocus == .everyBlock {
                    reflectionRunIDs = []
                    reflectionSession = session
                }
            }
        } else {
            recordBreakSession(startedAt: started)
        }
        let earned = phase == .focus ? (focused: elapsedSeconds, planned: plannedSeconds) : nil
        clearTimer()
        save()
        evaluateAwards()
        evaluateRank()
        if let earned, earned.focused > 0 { earnPacks(focused: earned.focused, planned: earned.planned, on: started) }
    }

    // MARK: - To-dos

    /// The task the timer is working on, if one is linked.
    var selectedTodoID: UUID?

    var todos: [TodoItem] { data.todos ?? [] }

    var selectedTodo: TodoItem? {
        guard let selectedTodoID else { return nil }
        return todos.first { $0.id == selectedTodoID }
    }

    struct TodoStats: Equatable {
        var blocks = 0
        var seconds = 0
    }

    /// Focus blocks and time spent on each task, from the session history.
    func stats(for id: UUID) -> TodoStats {
        let sessions = data.sessions
        if cachedTodoStats == nil {
            var result: [UUID: TodoStats] = [:]
            for session in sessions where session.outcome != .abandoned && session.focusedSeconds > 0 {
                guard let todoID = session.todoID else { continue }
                // A block counts toward the estimate once it's at least half its planned length.
                if session.focusedSeconds * 2 >= max(60, session.plannedSeconds) { result[todoID, default: TodoStats()].blocks += 1 }
                result[todoID, default: TodoStats()].seconds += session.focusedSeconds
            }
            cachedTodoStats = result
        }
        return cachedTodoStats?[id] ?? TodoStats()
    }

    /// Estimated minutes still to go on a task (never below zero).
    func minutesLeft(on todo: TodoItem) -> Int {
        guard let minutes = todo.minutes else { return 0 }
        return max(0, minutes - stats(for: todo.id).seconds / 60)
    }

    // MARK: Countdowns

    var countdowns: [PomofocusCountdown] { PomofocusCountdown.ordered(data.countdowns ?? []) }

    /// Adds a countdown, or replaces the one with the same id.
    func saveCountdown(_ countdown: PomofocusCountdown) {
        var list = (data.countdowns ?? []).filter { $0.id != countdown.id }
        list.append(countdown)
        data.countdowns = PomofocusCountdown.ordered(list)
        save()
    }

    func deleteCountdown(_ id: UUID) {
        data.countdowns = (data.countdowns ?? []).filter { $0.id != id }
        save()
    }

    // MARK: Mood check-ins

    var moodCheckIns: [MoodCheckIn] { data.moodCheckIns ?? [] }

    var todaysCheckIn: MoodCheckIn? {
        moodCheckIns.last { Calendar.current.isDateInToday($0.date) }
    }

    /// Saves a check-in, replacing any earlier one from the same day.
    func saveCheckIn(_ checkIn: MoodCheckIn) {
        let calendar = Calendar.current
        var list = moodCheckIns.filter { !calendar.isDate($0.date, inSameDayAs: checkIn.date) }
        list.append(checkIn)
        list.sort { $0.date < $1.date }
        data.moodCheckIns = list
        save()
        refreshIdleFocusLength()
    }

    func deleteCheckIn(_ id: UUID) {
        data.moodCheckIns = moodCheckIns.filter { $0.id != id }
        save()
        refreshIdleFocusLength()
    }

    /// A check-in can change the first block's length, so show it straight away.
    private func refreshIdleFocusLength() {
        if status == .idle, phase == .focus, awaitingNextPhase == nil, !isBreathing { applyIdleDuration() }
    }

    /// Focused seconds per day, for setting mood beside focus.
    var focusSecondsByDay: [Date: Int] {
        let calendar = Calendar.current
        var totals: [Date: Int] = [:]
        for session in sessions where session.outcome != .abandoned && session.focusedSeconds > 0 {
            totals[calendar.startOfDay(for: session.startedAt), default: 0] += session.focusedSeconds
        }
        return totals
    }

    @discardableResult
    func addTodo(title: String, listID: UUID?, minutes: Int?, due: Date?) -> UUID {
        addTodo(ParsedTodo(title: title, minutes: minutes, due: due), defaultList: listID, defaultDue: nil)
    }

    @discardableResult
    func addTodo(_ parsed: ParsedTodo, defaultList: UUID?, defaultDue: Date?) -> UUID {
        // A typed #tag files the task into a list you already have. An unknown tag stays in
        // the title rather than quietly creating a new list.
        let existing = parsed.listName.flatMap { name in
            tasks.first { $0.name.caseInsensitiveCompare(name.trimmingCharacters(in: .whitespaces)) == .orderedSame }?.id
        }
        let title = existing == nil ? parsed.listName.map { "\(parsed.title) #\($0)" } ?? parsed.title : parsed.title
        let item = TodoItem(
            title: title,
            listID: existing ?? defaultList,
            minutes: parsed.minutes,
            due: parsed.due ?? defaultDue,
            isDone: parsed.isDone,
            completedAt: parsed.isDone ? Date() : nil
        )
        data.todos = todos + [item]
        save()
        return item.id
    }

    func addTodos(_ parsed: [ParsedTodo], defaultList: UUID?, defaultDue: Date?) {
        let items = parsed.map { entry in
            TodoItem(title: entry.title, listID: entry.listName.map(list(named:)) ?? defaultList, minutes: entry.minutes,
                     due: entry.due ?? defaultDue, isDone: entry.isDone, completedAt: entry.isDone ? Date() : nil)
        }
        data.todos = todos + items
        save()
    }

    /// Adds tasks picked from past work, each in the list it was timed in.
    func addTodos(fromWork picks: [WorkSuggestion]) {
        guard !picks.isEmpty else { return }
        data.todos = todos + picks.map { TodoItem(title: $0.title, listID: $0.listID) }
        save()
    }

    func updateTodo(_ id: UUID, _ mutate: (inout TodoItem) -> Void) {
        guard var list = data.todos, let index = list.firstIndex(where: { $0.id == id }) else { return }
        let oldTitle = list[index].title
        mutate(&list[index])
        data.todos = list
        if selectedTodoID == id, status == .idle, phase == .focus, list[index].title != oldTitle { intention = list[index].title }
        save()
    }

    func toggleDone(_ id: UUID) {
        updateTodo(id) { todo in
            todo.isDone.toggle()
            todo.completedAt = todo.isDone ? Date() : nil
        }
        // While a block is running it still counts toward the task; the link clears when it ends.
        if selectedTodoID == id, status == .idle, todos.first(where: { $0.id == id })?.isDone == true { unlinkTodo() }
    }

    /// Removes a list and its tasks. Focus history keeps the list's name.
    func deleteList(_ id: UUID) {
        data.tasks.removeAll { $0.id == id }
        let removed = todos.filter { $0.listID == id }.map(\.id)
        data.todos = todos.filter { $0.listID != id }
        if let linked = selectedTodoID, removed.contains(linked) { unlinkTodo() }
        if selectedTaskID == id { selectedTaskID = tasks.first?.id }
        save()
    }

    /// Asks before deleting a list, unless "Do not ask again" was ticked.
    @discardableResult
    func confirmDeleteList(_ id: UUID) -> Bool {
        guard let list = data.tasks.first(where: { $0.id == id }) else { return false }
        let count = todos.filter { $0.listID == id }.count
        let detail = count == 0
            ? "Your focus history keeps it."
            : "Its \(count) \(count == 1 ? "task is" : "tasks are") deleted too. Your focus history keeps it."
        if DeleteConfirmation.ask(key: "confirmDeleteList", title: "Delete \u{201C}\(list.name)\u{201D}?", detail: detail) {
            deleteList(id)
            return true
        }
        return false
    }

    /// Asks before deleting a task, unless "Do not ask again" was ticked.
    func confirmDeleteTodo(_ id: UUID) {
        guard let todo = todos.first(where: { $0.id == id }) else { return }
        if DeleteConfirmation.ask(key: "confirmDeleteTodo", title: "Delete \u{201C}\(todo.title)\u{201D}?", detail: "This can't be undone.") {
            deleteTodo(id)
        }
    }

    func deleteTodo(_ id: UUID) {
        data.todos = todos.filter { $0.id != id }
        if selectedTodoID == id { unlinkTodo() }
        save()
    }

    /// Links a task to the timer: its list and title become the block's list and intention.
    func linkTodo(_ id: UUID) {
        guard let todo = todos.first(where: { $0.id == id }) else { return }
        // Mid-block with a task already linked: the time so far belongs to that task, so
        // this one waits for the next block.
        if status != .idle, phase == .focus, selectedTodoID != nil, selectedTodoID != id {
            queuedTodoID = id
            return
        }
        queuedTodoID = nil
        splitBlockIfSwitching(toList: todo.listID ?? selectedTaskID, intention: todo.title, todo: id)
        selectedTodoID = id
        if let listID = todo.listID { selectedTaskID = listID }
        intention = todo.title
        workChanged()
    }

    /// Picks the list the timer is counting toward. Mid-block, the time so far stays with
    /// the old list and the rest goes to the new one.
    func selectList(_ id: UUID) {
        guard id != selectedTaskID else { return }
        splitBlockIfSwitching(toList: id, intention: intention, todo: selectedTodoID)
        selectedTaskID = id
        workChanged()
    }

    /// Earlier parts of the running block, oldest first; the current part is the live state.
    private(set) var blockSegments: [BlockSegment] = []

    /// What the timer is counting toward right now.
    private var currentWork: TaskSwitch.Work {
        typing?.from ?? TaskSwitch.Work(taskID: selectedTaskID, taskName: selectedTask?.name ?? "Uncategorized",
                        intention: intention, todoID: selectedTodoID)
    }

    /// A focus block is under way, so there's something to switch from.
    var canSwitchTask: Bool { phase == .focus && status != .idle && !isBreathing }

    /// The running block's earlier parts and the time on each.
    var earlierWork: [(work: TaskSwitch.Work, seconds: Int)] {
        guard !blockSegments.isEmpty, let sessionStartedAt else { return [] }
        return TaskSwitch.earlier(blockSegments, startedAt: sessionStartedAt, intervals: activityIntervals)
    }

    /// Time on the current task since the block began or last switched.
    func currentWorkSeconds(at date: Date = Date()) -> Int {
        guard let start = blockSegments.last?.endsAt ?? sessionStartedAt else { return 0 }
        return Int(TaskSwitch.activeSeconds(in: activityIntervals, from: start, to: date))
    }

    /// Moves the running block on to something else. The timer keeps going; the time so far
    /// stays with what it was spent on.
    func switchTask(to text: String, listID: UUID?, todoID: UUID? = nil) {
        guard canSwitchTask else { return }
        if queuedTodoID == todoID { queuedTodoID = nil }
        splitBlockIfSwitching(toList: listID, intention: text, todo: todoID)
        selectedTaskID = listID
        selectedTodoID = todoID
        intention = text.trimmingCharacters(in: .whitespacesAndNewlines)
        workChanged()
    }

    private func splitBlockIfSwitching(toList listID: UUID?, intention text: String, todo: UUID?) {
        defer { typing = nil }
        typedSwitch = false
        guard phase == .focus, status != .idle, let started = sessionStartedAt else { return }
        let next = TaskSwitch.Work(taskID: listID, taskName: data.tasks.first { $0.id == listID }?.name ?? "Uncategorized",
                                   intention: text, todoID: todo)
        blockSegments = TaskSwitch.segments(blockSegments, from: currentWork, to: next, startedAt: started,
                                            intervals: activityIntervals, now: typing?.since ?? Date())
    }

    // MARK: Typing over the running task

    /// While the box is being typed in mid-block: what the block was on, and when it started
    /// changing, so the new work counts from the first key.
    private var typing: (from: TaskSwitch.Work, since: Date)?
    /// The last switch came from typing, so it can be turned into a rename.
    private(set) var typedSwitch = false

    /// The text in the box on the Focus screen.
    func typeIntention(_ text: String) {
        guard text != intention else { return }
        if typing == nil, canSwitchTask { typing = (currentWork, Date()) }
        intention = text
    }

    /// Return would move the block on, not just rename it.
    var typingSwitches: Bool {
        guard let typing, canSwitchTask, !TaskSwitch.isRename(from: typing.from.intention, to: intention) else { return false }
        return currentWorkSeconds(at: typing.since) >= Int(TaskSwitch.minimumSeconds)
    }

    /// Done typing: new work becomes a switch, and a small fix renames what you're on.
    func settleTyping() {
        guard let typing else { return }
        let text = intention.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return cancelTyping() }
        guard !TaskSwitch.isRename(from: typing.from.intention, to: text) else {
            self.typing = nil
            intention = text
            return workChanged()
        }
        let choices = workChoices(excluding: typing.from.intention)
        let match = ListCompletion.existing(text, among: choices.map(\.text)).map { choices[$0] }
        let parts = blockSegments.count
        switchTask(to: match?.text ?? text, listID: match?.listID ?? selectedTaskID, todoID: match?.todoID)
        typedSwitch = blockSegments.count > parts
    }

    /// Puts back what was there before typing.
    func cancelTyping() {
        guard let typing else { return }
        intention = typing.from.intention
        self.typing = nil
    }

    /// Turns a typed switch into a rename: the time before it moves to the new name.
    func renameInstead() {
        guard typedSwitch, !blockSegments.isEmpty else { return }
        blockSegments.removeLast()
        typedSwitch = false
        workChanged()
    }

    /// Mid-block, keeps the switch if the app closes, and tells the timelapse.
    private func workChanged() {
        guard status != .idle else { return persistDraft() }
        persistActiveTimer()
        updateTimelapse()
    }

    /// Raised to open Switch task on the Focus screen, from the menu or the menu bar.
    var showsTaskSwitch = false

    /// A task picked while another one's block was running; it's linked when that block ends.
    var queuedTodoID: UUID?

    /// Bumped to ask the window to show the timer, e.g. after starting a task from Tasks.
    var focusScreenRequest = 0
    /// Bumped to show the Focus reset section, from the button beside Begin focus.
    var resetScreenRequest = 0
    /// Bumped to show Settings, e.g. to set up site blocking.
    var settingsScreenRequest = 0
    /// Progress's open tab (0 overview, 1 history, 2 your plan, 4 mood) and the Reset sheet.
    var progressTab = 0
    var showsResetSheet = false
    /// The focus reset filling the window, while one is under way.
    var activeReset: FocusResetSession?

    // MARK: - When focus slips

    /// One suggestion after a rough block, matched to what went wrong.
    enum CoachSuggestion: Equatable {
        /// Restless, or the block was cut short: the body wants to move.
        case move
        /// Distracted, and sites aren't blocked yet.
        case blockSites
        /// The work was too hard: name a smaller first step.
        case smallStep
        /// Tired: rest properly.
        case rest
        /// Scattered: the head is full; get it out of your head and onto the page.
        case unload
        /// Two rough blocks in a row: a real rest helps more than a third push.
        case callIt
    }

    /// What to suggest on this break, and for which block, after a rough one. Nothing after a
    /// block that went fine, so the suggestion means something when it appears.
    var breakSuggestion: (kind: CoachSuggestion, blockID: UUID)? {
        guard phase != .focus || awaitingNextPhase != nil else { return nil }
        let today = FocusSession.mergedBlocks(data.sessions.filter { Calendar.current.isDateInToday($0.startedAt) })
            .sorted { $0.startedAt < $1.startedAt }
        guard let last = today.last, FocusPlan.wasRough(last),
              Date().timeIntervalSince(last.endedAt) < 2 * 3600 else { return nil }
        // What you said got in the way comes before guessing.
        switch last.roughReason {
        case .tooHard: return (.smallStep, last.id)
        case .distracted where !SiteBlocker.shared.enabled: return (.blockSites, last.id)
        case .tired: return (.rest, last.id)
        default: break
        }
        let roughInARow = today.reversed().prefix { FocusPlan.wasRough($0) }.count
        if roughInARow >= 2 { return (.callIt, last.id) }
        return (last.focusRating == 1 ? .unload : .move, last.id)
    }

    /// Shortens the running block so it ends `minutes` from now: finishing something small
    /// beats abandoning something big.
    func finishSmall(minutes: Int = 10) {
        guard phase == .focus, status == .running || status == .paused, !isOvertime else { return }
        let target = elapsedSeconds + minutes * 60
        guard target < plannedSeconds else { return }
        plannedSeconds = target
        refreshTrackedDurations(at: Date())
        persistActiveTimer()
    }

    /// Names the next block after a smaller first step, from the prompt on a break.
    func setNextStep(_ text: String) {
        let step = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !step.isEmpty, phase != .focus || status == .idle else { return }
        intention = step
        if status == .idle { persistDraft() } else { save() }
    }

    // MARK: - Break length

    /// The break length picked on the break itself, until that break is over.
    private var ownBreakMinutes: Int?

    private struct AdviceKey: Equatable {
        let sessions: Int, breaks: Int
        let last: FocusSession?
        let level: FocusPlan.Level?
        let settings: [Int]
    }
    @ObservationIgnored private var cachedAdvice: (key: AdviceKey, advice: BreakAdvice)?

    /// How long the next short break should be and why. Worked out once per block or break,
    /// since the dial and clock both ask for it.
    private var shortBreakAdvice: BreakAdvice {
        guard let plan = focusPlan, plan.level.breakMinutes == settings.shortBreakMinutes else {
            return BreakAdvice(base: settings.shortBreakMinutes, basis: .setting, extra: nil, focusMinutes: settings.focusMinutes)
        }
        let low = min(settings.shortestBreak, settings.longestBreak)
        let key = AdviceKey(sessions: data.sessions.count, breaks: data.breaks?.count ?? 0, last: data.sessions.last, level: plan.level,
                            settings: [settings.learnsBreaks ? 1 : 0, low, settings.longestBreak])
        if let cachedAdvice, cachedAdvice.key == key { return cachedAdvice.advice }
        let advice = plan.breakAdvice(sessions: data.sessions, breaks: data.breaks ?? [], learns: settings.learnsBreaks,
                                      limits: low...settings.longestBreak)
        cachedAdvice = (key, advice)
        return advice
    }

    @ObservationIgnored private var cachedLateness: (key: [Int], minutes: Int?)?

    /// How long after a break ends you usually start again.
    var usualMinutesLate: Int? {
        let key = [data.sessions.count, data.breaks?.count ?? 0]
        if let cachedLateness, cachedLateness.key == key { return cachedLateness.minutes }
        let minutes = BreakLearner.usualMinutesLate(sessions: data.sessions, breaks: data.breaks ?? [])
        cachedLateness = (key, minutes)
        return minutes
    }

    func breakAdvice(for phase: TimerPhase) -> BreakAdvice {
        phase == .longBreak
            ? BreakAdvice(base: settings.longBreakMinutes, basis: .longBreak(every: settings.longBreakEvery), extra: nil, focusMinutes: settings.focusMinutes)
            : shortBreakAdvice
    }

    /// The break can be made longer or shorter: one is coming up or running, and nobody else
    /// leads the timer.
    var canAdjustBreak: Bool {
        phase != .focus && !isOvertime && !isBreathing && awaitingNextPhase == nil && !StudyGroup.shared.isFollowing
    }

    /// Makes this break longer or shorter. Only this one: what it does for the next block is
    /// what the app learns from.
    func adjustBreak(by minutes: Int) {
        guard canAdjustBreak else { return }
        let least = status == .idle ? 1 : elapsedSeconds / 60 + 1
        setBreak(minutes: min(60, max(least, plannedSeconds / 60 + minutes)))
        ownBreakMinutes = plannedSeconds / 60
        if status == .idle { persistDraft() } else { persistActiveTimer() }
    }

    private func setBreak(minutes: Int) {
        plannedSeconds = minutes * 60
        if status == .idle { remainingSeconds = plannedSeconds } else { refreshTrackedDurations(at: Date()) }
    }

    /// The rating arrives once the break is already running, so the break changes then, unless
    /// you've set it yourself or it's nearly over.
    private func applyRatingToBreak() {
        guard canAdjustBreak, ownBreakMinutes == nil, phase == .shortBreak else { return }
        let minutes = shortBreakAdvice.minutes
        guard minutes * 60 != plannedSeconds, minutes * 60 > elapsedSeconds + 60 else { return }
        setBreak(minutes: minutes)
        if status != .idle { persistActiveTimer() }
    }

    /// Starts one of the guided resets straight away, with the ambience chosen last time.
    func startQuickReset(_ reset: FocusReset) {
        let audio = ResetAmbience(rawValue: settings.resetAmbience).flatMap { $0.isAvailable ? $0 : nil } ?? .rain
        activeReset = FocusResetSession(reset: reset, ambience: audio)
    }

    /// Parks what's on your mind as to-dos, one per line, so it can wait until later.
    func parkThoughts(_ text: String) -> Int {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for line in lines { addTodo(title: line, listID: nil, minutes: nil, due: nil) }
        return lines.count
    }

    func unlinkTodo() {
        if canSwitchTask {
            // Mid-block, the time so far stays with the task and the box is ready for what's next.
            switchTask(to: "", listID: selectedTaskID)
            return
        }
        selectedTodoID = nil
        if status == .idle { persistDraft() }
    }

    /// Starts a focus block on a task (only when nothing is timing).
    func startFocus(on id: UUID) {
        guard status == .idle, !isBreathing else { return }
        if phase != .focus { selectPhase(.focus) }
        awaitingNextPhase = nil
        data.pendingPhase = nil
        linkTodo(id)
        start()
    }

    /// Finds a list by name, ignoring case, or makes a new one.
    func list(named name: String) -> UUID {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let existing = tasks.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) { return existing.id }
        // An archived list with that name comes back rather than being duplicated.
        if let index = data.tasks.firstIndex(where: { $0.isArchived && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            data.tasks[index].isArchived = false
            return data.tasks[index].id
        }
        let palette = ["BDA56F", "738B80", "A9A4B5", "788897", "8F7581", "6F858F", "837765"]
        let task = FocusTask(name: trimmed, colorHex: palette[data.tasks.count % palette.count])
        data.tasks.append(task)
        return task.id
    }

    func renameList(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = data.tasks.firstIndex(where: { $0.id == id }), data.tasks[index].name != trimmed else { return }
        data.tasks[index].name = trimmed
        save()
    }

    func setListColor(_ id: UUID, to hex: String) {
        guard let index = data.tasks.firstIndex(where: { $0.id == id }), data.tasks[index].colorHex != hex else { return }
        data.tasks[index].colorHex = hex
        save()
    }

    // MARK: - Theme and welcome

    private func applyTheme() {
        ThemeManager.shared.apply(themeID: data.settings.themeID, custom: data.settings.customTheme, saved: data.settings.savedThemes)
    }

    /// Set once the saved data has been read. Until then `data` is the blank starter,
    /// which must not be mistaken for a fresh install.
    private(set) var hasLoaded = false
    /// A widget button or link that arrived while the app was still starting up.
    @ObservationIgnored var pendingControl: PomofocusControl?

    /// True on a fresh install until the welcome screen is finished.
    var needsOnboarding: Bool { hasLoaded && !data.settings.hasCompletedOnboarding }

    func completeOnboarding() {
        updateSettings { $0.hasCompletedOnboarding = true }
    }

    // MARK: - Focus plan

    /// Set when the plan changes level; the Focus and Plan screens show it until dismissed.
    var planChange: PlanChange?

    struct PlanChange: Equatable {
        let adjustment: FocusPlan.Adjustment
        let level: FocusPlan.Level
        let isFinal: Bool
        /// The focus length set in Settings, when it differs from the plan's and stays.
        var ownMinutes: Int? = nil

        /// What changed, in a sentence, for the banner and the notification.
        var message: String {
            let up = adjustment == .levelUp
            if let ownMinutes {
                return up
                    ? "You've earned \(level.focusMinutes)-minute blocks. Yours stay at \(ownMinutes) minutes, as set in Settings."
                    : "Your plan stepped back to \(level.focusMinutes)-minute blocks. Yours stay at \(ownMinutes) minutes, as set in Settings."
            }
            if !up { return "The last level was a stretch, so you're back to \(level.focusMinutes)-minute blocks. A few wins here and you'll climb again." }
            return isFinal
                ? "\(level.focusMinutes)-minute blocks are yours now."
                : "You're up to \(level.focusMinutes)-minute blocks with \(level.breakMinutes)-minute breaks, starting with your next block."
        }
    }

    var focusPlan: FocusPlan? { data.focusPlan }

    func startPlan(with answers: FocusPlanAnswers) {
        let plan = FocusPlan.build(from: answers)
        data.focusPlan = plan
        planChange = nil
        applyPlanSettings(plan)
    }

    func setPlanReward(_ reward: String) {
        guard var plan = data.focusPlan, plan.answers.reward != reward else { return }
        plan.answers.reward = reward
        data.focusPlan = plan
        save()
    }

    func removePlan() {
        data.focusPlan = nil
        planChange = nil
        save()
    }

    /// Points the timer at the plan's current level. The breathing ritual stays on: a
    /// calm, identical start is part of the plan.
    /// When the plan moves on its own (`from` the old level), a focus or break length the
    /// person set themselves in Settings stays; only one still matching the old level moves.
    private func applyPlanSettings(_ plan: FocusPlan, from old: FocusPlan.Level? = nil) {
        updateSettings { settings in
            if old == nil || settings.focusMinutes == old?.focusMinutes {
                settings.focusMinutes = plan.level.focusMinutes
            }
            if old == nil || settings.shortBreakMinutes == old?.breakMinutes {
                settings.shortBreakMinutes = plan.level.breakMinutes
            }
            settings.longBreakMinutes = plan.longBreakMinutes
            settings.longBreakEvery = plan.longBreakEvery
            settings.dailyGoalMinutes = plan.dailyGoalMinutes
            settings.breathingEnabled = true
        }
    }

    /// After each recorded block: climb a rung once it has been earned, or step back one
    /// if the current length keeps beating you.
    /// The plan judges a block on how it felt as well as whether it ran its length, so it
    /// waits for the rating when one is going to be asked for, and decides once it's given or
    /// skipped (`saveReflection`, `skipReflection`). Deciding first used to count every
    /// block as a good one, and climb on blocks that were then rated Restless.
    private func evaluatePlanProgressUnlessRatingIsComing() {
        guard settings.rateFocus == .never else { return }
        evaluatePlanProgress()
    }

    /// Moves the plan to a shorter length chosen on the ladder. Longer ones are earned.
    func stepPlan(toLevel index: Int) {
        guard var plan = data.focusPlan, index >= 0, index < plan.levelIndex else { return }
        plan.levelIndex = index
        plan.levelStartedAt = Date()
        data.focusPlan = plan
        applyPlanSettings(plan)
        save()
    }

    private func evaluatePlanProgress() {
        guard var plan = data.focusPlan, let adjustment = plan.adjustment(sessions: data.sessions) else { return }
        let old = plan.level
        plan.levelIndex += adjustment == .levelUp ? 1 : -1
        plan.levelStartedAt = Date()
        data.focusPlan = plan
        applyPlanSettings(plan, from: old)
        let change = PlanChange(adjustment: adjustment, level: plan.level, isFinal: plan.isFinalLevel,
                                ownMinutes: settings.focusMinutes == plan.level.focusMinutes ? nil : settings.focusMinutes)
        planChange = change
        let content = UNMutableNotificationContent()
        content.title = adjustment == .levelUp ? (plan.isFinalLevel ? "Target reached" : "Level up") : "Consolidating at \(plan.level.focusMinutes) minutes"
        content.body = change.message
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Whether there is anything for End session to end.
    var canEndSession: Bool { status != .idle || isBreathing || awaitingNextPhase != nil || hasOpenRun }

    /// A sitting is under way: at least one block has started since the last End session.
    /// It stays open through midnight and through any running or paused timer; it lapses
    /// only after `sittingIdleLimit` with nothing timing.
    var hasOpenRun: Bool {
        guard let started = data.runStartedAt else { return false }
        if status != .idle || isBreathing || awaitingNextPhase != nil { return true }
        let lastActivity = max(
            started,
            data.sessions.last?.endedAt ?? .distantPast,
            data.breaks?.last?.endedAt ?? .distantPast
        )
        return Date().timeIntervalSince(lastActivity) < Self.sittingIdleLimit
    }

    static let sittingIdleLimit: TimeInterval = 8 * 3600

    /// Ends the whole sitting without losing anything. Whatever was tracked is kept (a
    /// focus block is saved as completed or finished early, a break as a break record),
    /// nothing new starts, and the sitting's breakdown is celebrated.
    func endSession() {
        isEndingSession = true
        defer {
            isEndingSession = false
            showNextAward()
        }
        StudyGroup.shared.hostEndedSession()
        if isBreathing {
            // Nothing has been tracked in this block; keep the intention and notes as a draft.
            cancelBreathing()
            if hasOpenRun { closeRun() }
            return
        }
        if status != .idle {
            if phase == .focus {
                finish(outcome: elapsedSeconds >= plannedSeconds ? .completed : .finishedEarly)
            } else {
                finish(showsReflection: false)
            }
        }
        // With "every block" chosen, the last block's rating is held back so it doesn't
        // stack on the celebration, and asked once that has gone.
        let blockRating = reflectionSession.map { ($0, reflectionRunIDs) }
        reflectionSession = nil
        awaitingNextPhase = nil
        data.pendingPhase = nil
        if phase != .focus { phase = .focus }
        applyIdleDuration()
        let runStart = data.runStartedAt
        closeRun(ratingIsComing: blockRating != nil || sessionToRate(since: runStart) != nil)
        persistDraft()
        stopTickingIfIdle()
        if let (session, runIDs) = blockRating {
            presentRating(session, runIDs: runIDs)
        } else {
            askForSessionRating(since: runStart)
        }
    }

    /// Shows the rating sheet, after the celebration if one is playing.
    private func presentRating(_ session: FocusSession, runIDs: [UUID]) {
        let present = { [weak self] in
            self?.reflectionRunIDs = runIDs
            self?.reflectionSession = session
        }
        if CelebrationController.shared.isShowing {
            CelebrationController.shared.onDismiss = present
        } else {
            present()
        }
    }

    /// One rating for the whole sitting, when the user prefers that to rating every block.
    private func askForSessionRating(since runStart: Date?) {
        guard let (last, ids) = sessionToRate(since: runStart) else { return }
        presentRating(last, runIDs: ids)
    }

    private func sessionToRate(since runStart: Date?) -> (last: FocusSession, ids: [UUID])? {
        guard settings.rateFocus == .endOfSession, let runStart else { return nil }
        let blocks = data.sessions.filter { $0.startedAt >= runStart && $0.outcome != .abandoned && $0.focusedSeconds > 0 }
        return blocks.last.map { ($0, blocks.map(\.id)) }
    }

    /// For data saved before sittings were tracked: walk back from the current block
    /// through recent blocks and breaks while each follows the last within 20 minutes.
    private func inferredRunStart() -> Date {
        var start = data.activeTimer?.startedAt ?? Date()
        let records = (data.sessions.map { ($0.startedAt, $0.endedAt) } + (data.breaks ?? []).map { ($0.startedAt, $0.endedAt) })
            .filter { start.timeIntervalSince($0.0) < 18 * 3600 && $0.0 < start }
            .sorted { $0.1 > $1.1 }
        for (startedAt, endedAt) in records {
            guard start.timeIntervalSince(endedAt) < 20 * 60 else { break }
            start = min(start, startedAt)
        }
        return start
    }

    /// Celebrates the sitting that just ended and starts counting a fresh one.
    private func closeRun(ratingIsComing: Bool = false) {
        guard let started = data.runStartedAt else { return }
        data.runStartedAt = nil
        ratedRunStart = ratingIsComing ? started : nil
        Timelapse.shared.finishSession(card: Timelapse.shared.filmedThisSession ? timelapseEndCard(since: started) : nil,
                                       ratingIsComing: ratingIsComing)
        celebrateRun(since: started)
        Timelapse.shared.showRevealIfPending()
    }

    func abandon() {
        guard status != .idle else { return }
        discardWorkingImages()
        clearTimer()
        save()
    }

    func advanceToNextPhase() {
        if phase == .focus, isOvertime {
            let breakPhase = upcomingBreakPhase()
            // With "every block" chosen, ask about the block here too; the sheet waits
            // over the break that has just started.
            finish(outcome: .completed)
            phase = breakPhase
            applyIdleDuration()
            beginTimer()
            return
        }

        if phase != .focus, isOvertime {
            finish(showsReflection: false)
            phase = .focus
            applyIdleDuration()
            beginTimer()
            return
        }

        guard awaitingNextPhase == .focus else { return }
        awaitingNextPhase = nil
        data.pendingPhase = nil
        phase = .focus
        applyIdleDuration()
        beginTimer()
    }

    func skipBreakAndStartFocus() {
        guard phase != .focus || isOvertime else { return }

        if phase == .focus, isOvertime {
            finish(outcome: .completed)
        } else if status != .idle {
            finish(showsReflection: false)
        }

        awaitingNextPhase = nil
        data.pendingPhase = nil
        phase = .focus
        applyIdleDuration()
        beginTimer()
    }

    func startBreak() {
        if status != .idle && phase == .focus { finish() }
        phase = nextBreakPhase()
        applyIdleDuration()
        start()
    }

    func startFocus() {
        if status != .idle && phase != .focus { finish(showsReflection: false) }
        phase = .focus
        applyIdleDuration()
        start()
    }

    /// Starts a focus block named after a calendar event. Reads the title only; nothing is written back.
    func startFocus(fromEventTitle title: String) {
        guard status == .idle, !isBreathing else { return }
        if phase != .focus { selectPhase(.focus) }
        awaitingNextPhase = nil
        data.pendingPhase = nil
        intention = title.trimmingCharacters(in: .whitespacesAndNewlines)
        persistDraft()
        start()
    }

    func skipToNextPhase() {
        if phase == .focus { startBreak() } else { skipBreakAndStartFocus() }
    }

    func saveReflection(rating: Int, reason: RoughReason? = nil) {
        guard let reflected = reflectionSession,
              data.sessions.contains(where: { $0.id == reflected.id }) else {
            skipReflection()
            return
        }
        // A session rating covers every block in the sitting, and counts once.
        FocusSession.rate(reflected.id, along: reflectionRunIDs, rating: rating, reason: reason, in: &data.sessions)
        reflectionRunIDs = []
        reflectionSession = nil
        save()
        // Now the plan knows how the block felt, it can decide whether to climb or step back.
        evaluatePlanProgress()
        // A Scattered or Restless rating can shorten the next block; show it straight away.
        if status == .idle, phase == .focus, awaitingNextPhase == nil, !isBreathing { applyIdleDuration() }
        applyRatingToBreak()
    }

    // MARK: - After days away

    /// The next focus block is the short one that was offered.
    private(set) var isWarmingUp = false
    /// The last block before the gap whose offer has been answered, so it's made once.
    private var answeredWarmup = UserDefaults.standard.object(forKey: "answeredWarmup") as? Date

    /// Days away, while a short first block is worth offering.
    var warmupOffer: Int? {
        guard settings.offersWarmup, focusPlan == nil, phase == .focus, status == .idle, !isBreathing, !StudyGroup.shared.isInGroup,
              isWarmingUp || settings.focusMinutes > Warmup.minutes else { return nil }
        let last = Warmup.lastBlock(data.sessions)
        guard last != answeredWarmup else { return nil }
        return Warmup.daysAway(since: last)
    }

    /// Takes or undoes the short block. Nothing starts until Begin focus.
    func setWarmup(_ on: Bool) {
        guard status == .idle else { return }
        isWarmingUp = on
        applyIdleDuration()
    }

    /// Hides the offer until the next time away.
    func answerWarmup() {
        guard let last = Warmup.lastBlock(data.sessions), last != answeredWarmup else { return }
        answeredWarmup = last
        UserDefaults.standard.set(last, forKey: "answeredWarmup")
    }

    /// Today's check-in, when it's allowed to shorten the first block.
    private var moodForFirstBlock: Int? { settings.moodSetsFirstBlock ? todaysCheckIn?.level : nil }

    /// Why the next focus block is shorter than usual, if it is.
    var easedFocusReason: String? {
        if isWarmingUp, phase == .focus, status == .idle { return "A short block to start with. The next one is your usual length." }
        guard let plan = focusPlan, phase == .focus, status == .idle, awaitingNextPhase == nil else { return nil }
        if plan.easing(sessions: data.sessions) > 0 { return "Shorter after a tough block. Finish it to get your usual length back." }
        if let reentry = plan.reentry(sessions: data.sessions) {
            return "Easing back in after \(reentry.daysAway) days away. Each block you finish adds five minutes."
        }
        if plan.moodEasing(moodForFirstBlock, sessions: data.sessions) > 0 {
            return "A shorter first block, going by your check-in. The next one is your usual length."
        }
        return nil
    }

    /// Closes the rating without one; the blocks stay unrated.
    func skipReflection() {
        reflectionRunIDs = []
        reflectionSession = nil
        evaluatePlanProgress()
    }

    /// Fixes a finished block's name or list, e.g. when it was started under the wrong one.
    func updateSession(id: UUID, intention: String, taskID: UUID?) {
        guard let index = data.sessions.firstIndex(where: { $0.id == id }) else { return }
        var session = data.sessions[index]
        session.intention = intention.trimmingCharacters(in: .whitespacesAndNewlines)
        if session.taskID != taskID {
            session.taskID = taskID
            session.taskName = data.tasks.first { $0.id == taskID }?.name ?? "Uncategorized"
        }
        guard session != data.sessions[index] else { return }
        data.sessions[index] = session
        save()
    }

    func deleteSessions(at offsets: IndexSet) {
        let visible = sessions
        let removed = offsets.map { visible[$0] }
        let ids = removed.map(\.id)
        data.sessions.removeAll { ids.contains($0.id) }
        let stillUsed = Set(data.sessions.flatMap { $0.attachments ?? [] }.map(\.fileName))
        let fileNames = removed.flatMap { $0.attachments ?? [] }.map(\.fileName).filter { !stillUsed.contains($0) }
        Task {
            for fileName in fileNames {
                try? await LocalStore.shared.deleteImage(named: fileName)
            }
        }
        save()
    }

    func exportCSV() throws -> URL {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Pomofocus-Export.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        guard panel.runModal() == .OK, let url = panel.url else {
            throw CocoaError(.userCancelled)
        }
        let formatter = ISO8601DateFormatter()
        let focusRows: [(Date, String)] = data.sessions.map { session -> (Date, String) in
            let columns: [String] = [
                "focus",
                formatter.string(from: session.startedAt),
                formatter.string(from: session.endedAt),
                csvEscape(session.taskName),
                csvEscape(session.intention),
                String(session.focusedSeconds),
                String(session.pausedSeconds),
                String(session.plannedSeconds),
                String(max(0, session.focusedSeconds - session.plannedSeconds)),
                session.outcome.rawValue,
                session.focusRating.map(String.init) ?? "",
                csvEscape(session.note),
                String(session.attachments?.count ?? 0)
            ]
            return (session.startedAt, columns.joined(separator: ","))
        }
        let breakRows: [(Date, String)] = (data.breaks ?? []).map { session -> (Date, String) in
            let columns: [String] = [
                "break",
                formatter.string(from: session.startedAt),
                formatter.string(from: session.endedAt),
                csvEscape(session.phase.title),
                "\"\"",
                String(session.restedSeconds),
                String(session.pausedSeconds),
                String(session.plannedSeconds),
                String(session.overtimeSeconds),
                session.wasSkipped ? "skipped" : "completed",
                "",
                "\"\"",
                "0"
            ]
            return (session.startedAt, columns.joined(separator: ","))
        }
        let rows = (focusRows + breakRows).sorted { $0.0 < $1.0 }.map { $0.1 }
        let header = "record_type,started_at,ended_at,task_or_break,intention,duration_seconds,paused_seconds,planned_seconds,overtime_seconds,outcome,focus_rating,note,image_count"
        try ([header] + rows).joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func revealDataFile() async {
        do {
            let url = try await LocalStore.shared.url()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            storageError = error.localizedDescription
        }
    }

    func persistActiveTimer(synchronizesWidget: Bool = true) {
        guard status != .idle, let started = sessionStartedAt else {
            data.activeTimer = nil
            syncDraft()
            save()
            return
        }
        refreshTrackedDurations(at: Date())
        data.activeTimer = ActiveTimerSnapshot(
            phase: phase,
            status: status,
            taskID: selectedTaskID,
            intention: intention,
            note: note,
            startedAt: started,
            lastSavedAt: Date(),
            remainingSeconds: remainingSeconds,
            elapsedSeconds: elapsedSeconds,
            pausedSeconds: pausedSeconds,
            plannedSeconds: plannedSeconds,
            isOvertime: isOvertime,
            attachments: noteImages.isEmpty ? nil : noteImages,
            activeIntervals: activityIntervals,
            todoID: selectedTodoID,
            segments: blockSegments.isEmpty ? nil : blockSegments
        )
        save(synchronizesWidget: synchronizesWidget)
    }

    private func tick() {
        defer { stopTickingIfIdle() }
        syncMenuPulse()
        if breathingRemaining > 0 {
            let now = Date()
            let remaining = breathingEndsAt.map { max(0, Int(ceil($0.timeIntervalSince(now)))) } ?? 0
            if remaining != breathingRemaining { breathingRemaining = remaining }
            lastTick = now
            if breathingRemaining == 0 {
                if StudyGroup.shared.isFollowing {
                    // Breathed in step with the leader: their block starts this one, a moment
                    // from now, so both begin together instead of this Mac starting its own.
                    breathingEndsAt = nil
                    return
                }
                beginTimer()
                return
            }
            if let end = breathingEndsAt {
                let left = end.timeIntervalSince(now)
                alignNextTick(now: now, untilNextSecond: left - left.rounded(.down))
            }
            return
        }
        let now = Date()
        guard status == .running || status == .overtime else {
            if status == .paused { refreshTrackedDurations(at: now) }
            lastTick = now
            return
        }
        lastTick = now
        refreshTrackedDurations(at: now)
        let active = exactActiveSeconds(at: now)
        alignNextTick(now: now, untilNextSecond: 1 - (active - active.rounded(.down)))

        if isOvertime {
            if status != .overtime { status = .overtime }
            checkAway(now: now)
            if status == .paused { return }
        } else {
            if remainingSeconds == 0 { timerReachedZero() }
        }

        let chimeEvery = settings.presenceChimeMinutes * 60
        if phase == .focus, settings.playSounds, chimeEvery > 0,
           elapsedSeconds > 0, elapsedSeconds % chimeEvery == 0 {
            play(.presence)
        }
        if isOvertime, settings.overtimeReminderMinutes > 0 {
            let marks = overtimeReminderMarks()
            if marks.chime > lastOvertimeReminderMarks.chime { play(.overtimeReminder) }
            if marks.glow > lastOvertimeReminderMarks.glow { glowIfWanted() }
            lastOvertimeReminderMarks = marks
        }
        if elapsedSeconds - lastPersistSecond >= 15 {
            lastPersistSecond = elapsedSeconds
            // Crash recovery wants a fresh snapshot often; the widget already counts
            // down from its end date, so it only needs a nudge once a minute.
            let refreshWidget = elapsedSeconds - lastWidgetSyncSecond >= 60
            if refreshWidget { lastWidgetSyncSecond = elapsedSeconds }
            persistActiveTimer(synchronizesWidget: refreshWidget)
        }
    }

    private func timerReachedZero() {
        play(.complete)
        sendCompletionNotification()
        glowIfWanted()
        if phase == .focus, settings.allowOvertime, !settings.autoStartBreaks {
            isOvertime = true
            status = .overtime
            lastOvertimeReminderMarks = .zero
            persistActiveTimer()
            return
        }

        if phase == .focus {
            finish(outcome: .completed)
            if settings.autoStartBreaks { startBreak() }
        } else if settings.autoStartFocus {
            completeBreak()
            advanceToNextPhase()
        } else {
            isOvertime = true
            status = .overtime
            lastOvertimeReminderMarks = .zero
            persistActiveTimer()
        }
        syncMenuPulse()
    }

    private func completeBreak() {
        let endedAt = Date()
        closeCurrentActivityInterval(at: endedAt)
        refreshTrackedDurations(at: endedAt)
        if let started = sessionStartedAt { recordBreakSession(startedAt: started, endedAt: endedAt) }
        ambientPlayer.stop()
        ambientPreviewToken = nil
        status = .idle
        awayPausedAt = nil
        isOvertime = false
        sessionStartedAt = nil
        remainingSeconds = 0
        elapsedSeconds = plannedSeconds
        pausedSeconds = 0
        data.activeTimer = nil
        activityIntervals = []
        awaitingNextPhase = .focus
        data.pendingPhase = .focus
        lastPersistSecond = 0
        save()
    }

    private func clearTimer() {
        ownBreakMinutes = nil
        blockSegments = []
        showsTaskSwitch = false
        typing = nil
        typedSwitch = false
        ambientPlayer.stop()
        ambientPreviewToken = nil
        status = .idle
        awayPausedAt = nil
        breathingRemaining = 0
        breathingEndsAt = nil
        isOvertime = false
        sessionStartedAt = nil
        activityIntervals = []
        data.activeTimer = nil
        awaitingNextPhase = nil
        data.pendingPhase = nil
        lastPersistSecond = 0
        lastWidgetSyncSecond = 0
        lastOvertimeReminderMarks = .zero
        if phase == .focus {
            note = ""
            noteImages = []
            data.draft = nil
            // Stay on the linked task, so the next block picks up where this one left off.
            if let queued = queuedTodoID, todos.contains(where: { $0.id == queued && !$0.isDone }) {
                queuedTodoID = nil
                linkTodo(queued)
            } else if let todo = selectedTodo, !todo.isDone {
                intention = todo.title
            } else if selectedTodoID != nil {
                // The linked task is done, so its title no longer describes the next block.
                selectedTodoID = nil
                intention = ""
            }
            // A typed intention carries into the next block until it's changed.
            syncDraft()
        }
        applyIdleDuration()
    }

    private func restore(_ snapshot: ActiveTimerSnapshot) {
        awaitingNextPhase = nil
        data.pendingPhase = nil
        phase = snapshot.phase
        status = snapshot.status
        selectedTaskID = snapshot.taskID
        intention = snapshot.intention
        selectedTodoID = snapshot.todoID
        blockSegments = snapshot.segments ?? []
        note = snapshot.note
        noteImages = snapshot.attachments ?? []
        sessionStartedAt = snapshot.startedAt
        plannedSeconds = snapshot.plannedSeconds
        elapsedSeconds = snapshot.elapsedSeconds
        pausedSeconds = snapshot.pausedSeconds
        remainingSeconds = snapshot.remainingSeconds
        isOvertime = snapshot.isOvertime
        activityIntervals = restoredIntervals(from: snapshot)

        let now = Date()
        refreshTrackedDurations(at: now)
        if snapshot.status == .running || snapshot.status == .overtime {
            let supportsOvertime = phase == .focus ? settings.allowOvertime : true
            if elapsedSeconds >= plannedSeconds && supportsOvertime {
                isOvertime = true
                status = .overtime
            }
        }
        // The app was closed (or crashed) with a timer running: if that was a while ago,
        // treat it like stepping away and stop counting at the last save.
        if settings.pauseWhenAway, status == .running || status == .overtime,
           now.timeIntervalSince(snapshot.lastSavedAt) >= TimeInterval(max(1, settings.awayMinutes) * 60) {
            pauseForAway(leftAt: snapshot.lastSavedAt)
        }
        if isOvertime {
            lastOvertimeReminderMarks = overtimeReminderMarks()
        }
        lastTick = now
        syncAmbientPlayback()
    }

    /// How long a phase would run if it started now, for showing a tab before it starts.
    func previewSeconds(for phase: TimerPhase) -> Int { duration(for: phase) }

    private func duration(for phase: TimerPhase) -> Int {
        switch phase {
        case .focus where isWarmingUp: Warmup.minutes * 60
        case .focus: (focusPlan?.focusMinutes(setting: settings.focusMinutes, sessions: data.sessions, mood: moodForFirstBlock) ?? settings.focusMinutes) * 60
        case .shortBreak, .longBreak:
            ((phase == self.phase ? ownBreakMinutes : nil) ?? breakAdvice(for: phase).minutes) * 60
        }
    }

    private func applyIdleDuration() {
        plannedSeconds = duration(for: phase)
        remainingSeconds = plannedSeconds
        elapsedSeconds = 0
        pausedSeconds = 0
    }

    private func startActivityInterval(at date: Date) {
        if let last = activityIntervals.last, last.endedAt == nil { return }
        activityIntervals.append(ActivityInterval(startedAt: date, endedAt: nil))
    }

    private func closeCurrentActivityInterval(at date: Date) {
        guard let index = activityIntervals.indices.last,
              activityIntervals[index].endedAt == nil else { return }
        activityIntervals[index].endedAt = max(activityIntervals[index].startedAt, date)
    }

    /// Focused time to the fraction of a second, for the widget's end date and the clock's timing.
    func exactActiveSeconds(at date: Date) -> Double {
        activityIntervals.reduce(0.0) { $0 + $1.duration(through: date) }
    }

    /// Moves the next tick to just after the clock's next whole second, so the menu bar
    /// changes at the same moment as the widget instead of up to a second later.
    private func alignNextTick(now: Date, untilNextSecond gap: Double) {
        guard let timer else { return }
        let wait = (gap <= 0.001 ? 1 : gap) + 0.015
        timer.fireDate = now.addingTimeInterval(wait)
    }

    private func refreshTrackedDurations(at date: Date) {
        guard let started = sessionStartedAt else { return }
        let active = activityIntervals.reduce(0.0) { $0 + $1.duration(through: date) }
        let elapsed = max(0, Int(active.rounded(.down)))
        let wallSeconds = max(0, Int(date.timeIntervalSince(started).rounded(.down)))
        let paused = max(0, wallSeconds - elapsed)
        let remaining = max(0, plannedSeconds - elapsed)
        // Only write what moved, so observers are not woken for identical values.
        if elapsed != elapsedSeconds { elapsedSeconds = elapsed }
        if paused != pausedSeconds { pausedSeconds = paused }
        if remaining != remainingSeconds { remainingSeconds = remaining }
    }

    private func restoredIntervals(from snapshot: ActiveTimerSnapshot) -> [ActivityInterval] {
        if var stored = snapshot.activeIntervals, !stored.isEmpty {
            if snapshot.status == .paused,
               let index = stored.indices.last,
               stored[index].endedAt == nil {
                stored[index].endedAt = snapshot.lastSavedAt
            } else if (snapshot.status == .running || snapshot.status == .overtime),
                      stored.last?.endedAt != nil {
                stored.append(ActivityInterval(startedAt: snapshot.lastSavedAt, endedAt: nil))
            }
            return stored
        }

        let tracked = TimeInterval(max(0, snapshot.elapsedSeconds))
        if snapshot.status == .paused {
            let end = min(snapshot.lastSavedAt, snapshot.startedAt.addingTimeInterval(tracked))
            return tracked > 0 ? [ActivityInterval(startedAt: snapshot.startedAt, endedAt: end)] : []
        }

        let inferredStart = snapshot.lastSavedAt.addingTimeInterval(-tracked)
        return [ActivityInterval(startedAt: inferredStart, endedAt: nil)]
    }

    private func nextBreakPhase() -> TimerPhase {
        let interval = max(1, settings.longBreakEvery)
        return completedFocusCycleCount > 0 && completedFocusCycleCount % interval == 0 ? .longBreak : .shortBreak
    }

    private func upcomingBreakPhase() -> TimerPhase {
        let interval = max(1, settings.longBreakEvery)
        let completedAfterCurrentFocus = completedFocusCycleCount + 1
        return completedAfterCurrentFocus % interval == 0 ? .longBreak : .shortBreak
    }

    private func recordBreakSession(startedAt: Date, endedAt: Date = Date()) {
        guard phase != .focus, elapsedSeconds > 0 else { return }
        let record = BreakSession(
            phase: phase,
            startedAt: startedAt,
            endedAt: endedAt,
            restedSeconds: elapsedSeconds,
            pausedSeconds: pausedSeconds,
            plannedSeconds: plannedSeconds,
            wasSkipped: elapsedSeconds < plannedSeconds,
            activeIntervals: activityIntervals
        )
        var records = data.breaks ?? []
        records.append(record)
        data.breaks = records
    }

    @ObservationIgnored private var pendingSave: AppData?
    @ObservationIgnored private var isWriting = false

    /// Writes are coalesced: while one is on disk, further saves just replace the
    /// pending snapshot, and only the newest is written next. Fast typing produces two
    /// writes instead of one per keystroke, and nothing is ever lost or reordered.
    private func save(synchronizesWidget: Bool = true) {
        // Before the data has loaded (or if loading failed), saving would write the empty
        // starter data over the user's file.
        guard hasLoaded else { return }
        if synchronizesWidget {
            widgetSyncTask?.cancel()
            synchronizeWidget()
        }
        pendingSave = data
        guard !isWriting else { return }
        isWriting = true
        Task { await drainPendingSaves() }
    }

    /// Writes everything to disk and waits for it, so the app can quit safely (e.g. to update).
    /// Returns false if the data couldn't be saved (or never loaded), so callers don't quit.
    @discardableResult
    func flushForQuit() async -> Bool {
        guard hasLoaded else { return false }
        storageError = nil
        persistActiveTimer()
        while isWriting || pendingSave != nil {
            try? await Task.sleep(for: .milliseconds(50))
        }
        return storageError == nil
    }

    private func drainPendingSaves() async {
        while let snapshot = pendingSave {
            pendingSave = nil
            do { try await LocalStore.shared.save(snapshot) }
            catch { storageError = "Could not save local data: \(error.localizedDescription)" }
        }
        isWriting = false
    }

    private func importImages(_ images: [NSImage]) {
        let pending = images.compactMap { image -> (SessionImageAttachment, Data)? in
            guard let data = normalizedPNGData(from: image) else { return nil }
            let attachment = SessionImageAttachment(
                fileName: "\(UUID().uuidString).png",
                displayWidth: min(200, max(160, image.size.width)),
                caption: ""
            )
            return (attachment, data)
        }
        guard !pending.isEmpty else {
            storageError = "Pomofocus could not convert that image."
            return
        }

        Task {
            do {
                for (attachment, imageData) in pending {
                    try await LocalStore.shared.saveImage(imageData, named: attachment.fileName)
                    noteImages.append(attachment)
                }
                status == .idle ? persistDraft() : persistActiveTimer()
            } catch {
                storageError = "Could not save the local image: \(error.localizedDescription)"
            }
        }
    }

    private func normalizedPNGData(from image: NSImage) -> Data? {
        var proposedRect = NSRect(origin: .zero, size: image.size)
        guard let source = image.cgImage(forProposedRect: &proposedRect, context: nil, hints: nil) else { return nil }
        let maximumDimension = 2_400.0
        let scale = min(1, maximumDimension / Double(max(source.width, source.height)))
        let width = max(1, Int(Double(source.width) * scale))
        let height = max(1, Int(Double(source.height) * scale))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .high
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let resized = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: resized).representation(using: .png, properties: [:])
    }

    private func discardWorkingImages() {
        let fileNames = noteImages.map(\.fileName)
        Task {
            for fileName in fileNames {
                try? await LocalStore.shared.deleteImage(named: fileName)
            }
        }
        noteImages = []
        data.draft = nil
    }

    private func syncDraft() {
        let hasContent = !intention.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
            !noteImages.isEmpty || selectedTodoID != nil
        data.draft = hasContent
            ? SessionDraft(taskID: selectedTaskID, intention: intention, note: note, attachments: noteImages, todoID: selectedTodoID)
            : nil
    }

    private func syncAmbientPlayback() {
        ambientPreviewToken = nil
        guard phase == .focus, status == .running || status == .overtime else {
            if status != .paused { ambientPlayer.stop() }
            return
        }
        ambientPlayer.start(settings.ambientSound, volume: settings.ambientVolume)
    }

    private func csvEscape(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private enum SoundEvent { case start, pause, resume, complete, presence, overtimeReminder }

    private func play(_ event: SoundEvent) {
        guard settings.playSounds else { return }
        let cue: CueSoundPlayer.Cue = switch event {
        case .start: .start
        case .pause: .pause
        case .resume: .resume
        case .complete: .complete
        case .presence: .presence
        case .overtimeReminder: .overtimeReminder
        }
        cuePlayer.play(cue, voice: chime)
    }

    /// The silent alert: a glow around every screen, over full-screen apps too, in the
    /// menu bar's colour when one is chosen, otherwise the theme's.
    private func overtimeReminderMarks() -> OvertimeReminder.Marks {
        OvertimeReminder.marks(
            overtimeSeconds: elapsedSeconds - plannedSeconds,
            everyMinutes: settings.overtimeReminderMinutes,
            fasterAfterMinutes: settings.overtimeFasterAfterMinutes
        )
    }

    private func glowIfWanted() {
        guard settings.screenGlow else { return }
        var color: NSColor?
        if settings.menuBarColor != "auto" {
            let rgb = RGB(hex: settings.menuBarColor)
            color = NSColor(srgbRed: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
        }
        ScreenGlow.shared.show(color: color)
    }

    private func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func sendCompletionNotification() {
        let content = UNMutableNotificationContent()
        content.title = phase == .focus ? "Time for a break" : "Break's over"
        content.body = phase == .focus
            ? "Your focus block is done. Choose Next when you're ready."
            : "Choose Next to start your next focus block."
        // The ding already marks the moment, so the banner stays silent unless cues are off.
        content.sound = settings.playSounds ? nil : .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}

/// A counter the menu-bar label watches. Kept apart from `AppModel` so its fast ticks
/// (12 Hz while breathing, 2 Hz while blinking) never touch any other view.
@MainActor
@Observable
final class MenuPulse {
    var tick = 0
}

// MARK: - Away guard

extension AppModel {
    /// Seconds since the last keyboard, mouse or trackpad input anywhere on the Mac.
    nonisolated static func secondsSinceLastInput() -> TimeInterval {
        let anyInput = CGEventType(rawValue: ~0) ?? .mouseMoved
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    /// When this block's planned time ran (or will run) out, following its active stretches.
    /// For a block still short of its length, it's when the running stretch reaches it.
    /// (Returning nothing there used to pause a block at the moment the screen locked, so
    /// reading away from the Mac lost all the time since.)
    private func plannedEndDate(now: Date = Date()) -> Date? {
        var left = TimeInterval(plannedSeconds)
        for interval in activityIntervals {
            if interval.endedAt == nil { return interval.startedAt.addingTimeInterval(left) }
            let length = interval.duration(through: now)
            if length >= left { return interval.startedAt.addingTimeInterval(left) }
            left -= length
        }
        return nil
    }

    /// Called every second while a timer runs over: if nobody has touched the Mac for a
    /// while, stop counting from the moment they left.
    fileprivate func checkAway(now: Date) {
        guard settings.pauseWhenAway, status == .overtime else { return }
        let idle = Self.secondsSinceLastInput()
        guard idle >= TimeInterval(max(1, settings.awayMinutes) * 60) else { return }
        pauseForAway(leftAt: now.addingTimeInterval(-idle))
    }

    /// Pauses the timer as of `leftAt`, but never before the planned time ran out, so a
    /// block always keeps its full length.
    func pauseForAway(leftAt: Date) {
        guard status == .running || status == .overtime else { return }
        let now = Date()
        let cutoff = max(leftAt, plannedEndDate(now: now) ?? leftAt)
        guard cutoff < now else { return }
        closeCurrentActivityInterval(at: cutoff)
        refreshTrackedDurations(at: now)
        status = .paused
        awayPausedAt = cutoff
        ambientPlayer.pause()
        lastTick = now
        syncMenuPulse()
        persistActiveTimer()
    }

    /// "I was here": count the time after an away pause after all and keep going.
    func countAwayTime() {
        guard awayPausedAt != nil, status == .paused,
              let index = activityIntervals.indices.last else { return }
        activityIntervals[index].endedAt = nil
        let now = Date()
        refreshTrackedDurations(at: now)
        if remainingSeconds == 0 { isOvertime = true }
        status = isOvertime ? .overtime : .running
        awayPausedAt = nil
        lastTick = now
        syncAmbientPlayback()
        syncMenuPulse()
        persistActiveTimer()
        ensureTicking()
    }

    /// Sleep and screen lock are the clearest "I've left" signals; the input check above
    /// covers a Mac that just sits there awake.
    fileprivate func startAwayObservers() {
        guard !awayObserversStarted else { return }
        awayObserversStarted = true
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.wentAway() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.cameBack() }
        }
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.wentAway() }
        }
        distributed.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.cameBack() }
        }
    }

    private func wentAway() {
        if awayStartedAt == nil { awayStartedAt = Date() }
    }

    private func cameBack() {
        guard let left = awayStartedAt else { return }
        awayStartedAt = nil
        guard settings.pauseWhenAway, status == .running || status == .overtime,
              Date().timeIntervalSince(left) >= TimeInterval(max(1, settings.awayMinutes) * 60) else { return }
        pauseForAway(leftAt: left)
    }

    // MARK: Runaway records

    /// Blocks and breaks from before the guard existed that ran for hours unattended.
    var runawayTimerCount: Int {
        data.sessions.filter { RunawayTimers.isRunaway($0) }.count
            + (data.breaks ?? []).filter { RunawayTimers.isRunaway($0) }.count
    }

    /// Cuts every runaway block and break back to its planned length.
    func trimRunawayTimers() {
        data.sessions = data.sessions.map { RunawayTimers.isRunaway($0) ? RunawayTimers.trimmed($0) : $0 }
        data.breaks = data.breaks?.map { RunawayTimers.isRunaway($0) ? RunawayTimers.trimmed($0) : $0 }
        save()
    }

    // MARK: Focus score

    func focusScore(on day: Date = Date()) -> FocusScore? {
        FocusScore.compute(day: day, sessions: data.sessions, breaks: data.breaks ?? [], goalMinutes: settings.dailyGoalMinutes)
    }

    func focusScoreHistory(days: Int) -> [(day: Date, score: FocusScore?)] {
        FocusScore.history(days: days, sessions: data.sessions, breaks: data.breaks ?? [], goalMinutes: settings.dailyGoalMinutes)
    }
}

/// The standard Mac "are you sure?" alert, with a "Do not ask again" box that is remembered.
@MainActor
enum DeleteConfirmation {
    static func ask(key: String, title: String, detail: String) -> Bool {
        let skipKey = key + ".skip"
        if UserDefaults.standard.bool(forKey: skipKey) { return true }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Do not ask again"
        let confirmed = alert.runModal() == .alertFirstButtonReturn
        if confirmed, alert.suppressionButton?.state == .on {
            UserDefaults.standard.set(true, forKey: skipKey)
        }
        return confirmed
    }
}

// MARK: - Theme codes

extension AppModel {
    /// Adds the theme in a pasted code and switches to it. Returns a sentence for the UI.
    func addTheme(fromCode code: String) -> (ok: Bool, message: String) {
        switch ThemeCodes.theme(from: code) {
        case .failure(let problem):
            return (false, problem.message)
        case .success(let theme):
            updateSettings { settings in
                settings.savedThemes.removeAll { $0.id == theme.id }
                settings.savedThemes.append(theme)
                settings.themeID = theme.themeID
            }
            return (true, theme.isRare ? "A rare theme: \(theme.name)." : "Added \(theme.name).")
        }
    }

    func removeSavedTheme(_ id: UUID) {
        updateSettings { settings in
            settings.savedThemes.removeAll { $0.id == id }
            if settings.themeID == SharedTheme.prefix + id.uuidString { settings.themeID = ThemeChoice.obsidian.rawValue }
        }
    }

    /// A code for the custom theme being built, named after whoever made it.
    func shareCodeForCustomTheme() -> String {
        let name = (UserDefaults.standard.string(forKey: "displayName") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let theme = SharedTheme(id: UUID(), name: name.isEmpty ? "Shared theme" : "\(name)\u{2019}s theme",
                                note: nil, spec: settings.customTheme, isRare: false)
        return ThemeCodes.code(for: theme)
    }
}

// MARK: - Studying together

extension AppModel {
    /// This Mac's timer as a group host shares it.
    func groupTimer(hostName: String, members: [String]) -> GroupTimer {
        let now = Date()
        let state: GroupTimer.State = isBreathing || status == .idle ? .idle : (status == .paused ? .paused : .running)
        return GroupTimer(
            blockID: state == .idle ? nil : sessionStartedAt.map { String(Int($0.timeIntervalSince1970 * 1000)) },
            phase: awaitingNextPhase ?? phase,
            state: state,
            planned: plannedSeconds,
            elapsed: state == .idle ? 0 : exactActiveSeconds(at: now),
            sentAt: now,
            hostName: hostName,
            members: members,
            breathingLeft: breathingLeftExactly(at: now)
        )
    }

    /// Seconds focused here since joining a group, for its shared goal.
    func focusSeconds(since joined: Date) -> Int {
        let now = Date()
        var blocks = data.sessions.filter { $0.endedAt > joined }
            .map { GroupGoal.Block(endedAt: $0.endedAt, focused: $0.focusedSeconds, intervals: $0.activeIntervals) }
        if phase == .focus, !isBreathing, status != .idle {
            blocks.append(GroupGoal.Block(endedAt: now, focused: elapsedSeconds, intervals: activityIntervals))
        }
        return GroupGoal.focusSeconds(since: joined, blocks: blocks)
    }

    /// This Mac's timer as a friend following a group sees it.
    func groupLocal(following block: String?) -> GroupSync.Local {
        let state: GroupTimer.State = isBreathing || status == .idle ? .idle : (status == .paused ? .paused : .running)
        let now = Date()
        return GroupSync.Local(followingBlock: block, phase: phase, state: state, planned: plannedSeconds,
                               elapsed: state == .idle ? 0 : exactActiveSeconds(at: now),
                               breathingLeft: breathingLeftExactly(at: now) ?? 0)
    }

    /// Seconds left in the opening breaths, to the fraction, while they run.
    private func breathingLeftExactly(at now: Date) -> Double? {
        guard isBreathing, let end = breathingEndsAt else { return nil }
        return max(0, end.timeIntervalSince(now))
    }

    /// Follows the host: does what `GroupSync` decided. Blocks still save here as usual.
    func applyGroup(_ action: GroupSync.Action) {
        let now = Date()
        switch action {
        case .none:
            return
        case let .stop(nextPhase):
            if isBreathing { cancelBreathing() }
            if status != .idle { finish() }
            awaitingNextPhase = nil
            data.pendingPhase = nil
            if phase != nextPhase { phase = nextPhase }
            applyIdleDuration()
            save()
        case let .select(next):
            selectPhase(next)
        case let .start(_, nextPhase, planned, elapsed, paused):
            if isBreathing { cancelBreathing() }
            if status != .idle { finish() }
            awaitingNextPhase = nil
            data.pendingPhase = nil
            if phase != nextPhase { phase = nextPhase }
            if !hasOpenRun { data.runStartedAt = now }
            let started = now.addingTimeInterval(-max(0, elapsed))
            sessionStartedAt = started
            lastTick = now
            plannedSeconds = max(60, planned)
            activityIntervals = [ActivityInterval(startedAt: started, endedAt: paused ? now : nil)]
            pausedSeconds = 0
            lastOvertimeReminderMarks = .zero
            isOvertime = elapsed >= Double(plannedSeconds)
            refreshTrackedDurations(at: now)
            status = paused ? .paused : (isOvertime ? .overtime : .running)
            play(.start)
            syncAmbientPlayback()
            persistActiveTimer()
            ensureTicking()
        case .pause:
            if status == .running || status == .overtime { togglePause() }
        case let .resume(elapsed):
            if status == .paused { togglePause() }
            alignGroup(planned: plannedSeconds, elapsed: elapsed)
        case let .align(planned, elapsed):
            alignGroup(planned: planned, elapsed: elapsed)
        case let .breathe(nextPhase, remaining):
            if status != .idle { finish() }
            awaitingNextPhase = nil
            data.pendingPhase = nil
            if phase != nextPhase { phase = nextPhase }
            breathingEndsAt = now.addingTimeInterval(remaining)
            breathingRemaining = max(1, Int(ceil(remaining)))
            lastTick = now
            ensureTicking()
        case .stopBreathing:
            if isBreathing { cancelBreathing() }
        }
    }

    /// Moves the running stretch so this block's progress matches the host's.
    private func alignGroup(planned: Int, elapsed: Double) {
        let now = Date()
        plannedSeconds = max(60, planned)
        let difference = exactActiveSeconds(at: now) - elapsed
        if let last = activityIntervals.indices.last {
            activityIntervals[last].startedAt = activityIntervals[last].startedAt.addingTimeInterval(difference)
        }
        isOvertime = elapsed >= Double(plannedSeconds)
        refreshTrackedDurations(at: now)
        if status != .paused { status = isOvertime ? .overtime : .running }
        persistActiveTimer()
    }
}

// MARK: - Awards

struct ShownAward: Equatable {
    let id: AwardID
    /// True when it was just earned: fireworks. False when opened to look at.
    let celebrate: Bool
}

/// What the rank view opened with.
struct ShownRank: Equatable {
    var standing: RankStanding
    var hours: Double?
    /// The rank last shown this season.
    var before: Rank?
    var celebrate = false
    /// Pack colours on your emblem.
    var look: PackItem?
}

/// A sitting's effect on your rank and packs, for the summary.
struct SessionGain: Equatable, Sendable {
    struct Packs: Equatable, Sendable {
        /// The roll that won a pack, or the last one that didn't. Nil if there wasn't enough
        /// focus for one.
        var roll: PackState.Roll?
        var won: Int
        var chance: Double
        var secondsToRoll: Int
        /// Everything has been found.
        var isDone: Bool
    }

    var before: RankStanding
    var after: RankStanding
    var showsRank = true
    var look: PackItem?
    var packs: Packs?
}

extension AppModel {
    var awards: [AwardID: EarnedAward] {
        var result: [AwardID: EarnedAward] = [:]
        for (key, value) in data.awards ?? [:] {
            if let id = AwardID(rawValue: key) { result[id] = value }
        }
        return result
    }

    var awardSessions: [Awards.Session] {
        data.sessions.map {
            Awards.Session(start: $0.startedAt, end: $0.endedAt, seconds: $0.focusedSeconds,
                           completed: $0.outcome == .completed, withFriends: !($0.studiedWith ?? []).isEmpty, block: $0.blockID,
                           list: $0.taskID)
        }
    }

    /// This month's challenge: the goal and the focus so far. Nil in your first month.
    var monthlyChallenge: (goal: Int, done: Int)? {
        let totals = Awards.monthTotals(awardSessions)
        guard let month = Calendar.current.dateInterval(of: .month, for: Date())?.start,
              let goal = Awards.challengeGoal(for: month, totals: totals) else { return nil }
        return (goal, totals[month] ?? 0)
    }

    /// Works out awards from the history and queues any new ones to be shown.
    func evaluateAwards(reveal: Bool = true) {
        let old = awards
        var merged = Awards.earned(from: awardSessions, kept: old)
        // Earned stays earned.
        for (id, award) in old {
            if let now = merged[id] {
                if award.count > now.count { merged[id] = award }
            } else {
                merged[id] = award
            }
        }
        guard merged != old else { return }
        store(merged)
        if reveal {
            awardQueue += Awards.newlyEarned(old: old, new: merged)
            showNextAward()
        }
    }

    /// The study group reached its shared goal.
    func recordTeamGoal() {
        var all = awards
        if all[.teamGoal] == nil { all[.teamGoal] = EarnedAward(Date()) } else { all[.teamGoal]?.add(Date()) }
        store(all)
        awardQueue.append(.teamGoal)
        showNextAward()
    }

    /// Shows the next new award once nothing else needs the screen: not during a focus
    /// block, and not while the reflection sheet is up.
    func showNextAward() {
        guard shownAward == nil, shownRank == nil, shownPack == nil, reflectionSession == nil,
              !isEndingSession, !CelebrationController.shared.isShowing,
              !(phase == .focus && status != .idle) else { return }
        guard !awardQueue.isEmpty else {
            // Medals first, then the rank.
            if rankIsWaiting { openRank() }
            return
        }
        shownAward = ShownAward(id: awardQueue.removeFirst(), celebrate: true)
    }

    func openAward(_ id: AwardID) {
        shownAward = ShownAward(id: id, celebrate: false)
    }

    func closeAward() {
        shownAward = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            showNextAward()
        }
    }

    // MARK: Ranks

    private var rankNow: (standing: RankStanding, hours: Double?) {
        let sessions = data.sessions
        let day = Calendar.current.startOfDay(for: Date())
        // The same history on the same day: comparing an unchanged array costs nothing.
        if let cached = rankCache, cached.day == day, cached.sessions == sessions { return (cached.standing, cached.hours) }
        let blocks = rankBlocks
        let standing = Ranks.standing(blocks)
        let hours = StudyComparison.weeklyHours(blocks)
        rankCache = (sessions, day, standing, hours)
        return (standing, hours)
    }

    private var rankBlocks: [Ranks.Block] {
        FocusSession.mergedBlocks(data.sessions).map {
            Ranks.Block(start: $0.startedAt, seconds: $0.focusedSeconds, planned: $0.plannedSeconds,
                        finished: $0.outcome == .completed, abandoned: $0.outcome == .abandoned)
        }
    }

    /// What a sitting did for your rank and your packs. Nil with both off.
    func sessionGain(since start: Date) -> SessionGain? {
        let sitting = sittingPacks.flatMap { $0.run == start ? $0 : nil }
        let packs = settings.showsPacks ? data.packs : nil
        let now = packs.map { state in
            let before = sitting?.before ?? state
            return SessionGain.Packs(
                roll: sitting.flatMap { $0.rolls.first(where: \.won) ?? $0.rolls.last },
                won: max(0, state.waiting.count + state.owned.count - before.waiting.count - before.owned.count),
                chance: state.chance, secondsToRoll: state.secondsToRoll, isDone: state.left.isEmpty)
        }
        guard settings.showsRanks || now.map({ !$0.isDone || $0.won > 0 }) == true else { return nil }
        return SessionGain(before: Ranks.standing(rankBlocks.filter { $0.start < start }), after: rankStanding,
                           showsRank: settings.showsRanks, look: emblemLook, packs: now)
    }

    /// Where you stand this season.
    var rankStanding: RankStanding { rankNow.standing }
    /// Your average week, for comparing with other students.
    var weeklyFocusHours: Double? { rankNow.hours }

    /// After a block: a placement or a move up waits its turn to be shown.
    func evaluateRank() {
        guard settings.showsRanks else { return }
        let now = rankStanding
        guard let points = now.points, let rank = now.rank else { return }
        let seen = data.rankSeen.flatMap { $0.season == now.season.start ? $0 : nil }
        if let seen, rank <= Rank(points: seen.points) {
            if seen.points != points { markRankSeen(now) }
            return
        }
        rankIsWaiting = true
        showNextAward()
    }

    /// Opens the rank view. The first look at a new rank gets the celebration.
    func openRank() {
        let now = rankStanding
        let seen = data.rankSeen.flatMap { $0.season == now.season.start ? $0 : nil }
        let before = seen.map { Rank(points: $0.points) }
        let isNew = now.rank.map { rank in before.map { rank > $0 } ?? true } ?? false
        shownRank = ShownRank(standing: now, hours: weeklyFocusHours, before: before, celebrate: isNew, look: emblemLook)
        rankIsWaiting = false
        markRankSeen(now)
    }

    func closeRank() {
        shownRank = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            showNextAward()
        }
    }

    private func markRankSeen(_ standing: RankStanding) {
        guard let points = standing.points else { return }
        data.rankSeen = RankSeen(season: standing.season.start, points: points)
        save()
    }

    // MARK: Packs

    /// The pack colours on your emblem, and the chime on the timer, once you own them.
    var emblemLook: PackItem? { owned(settings.emblemID).flatMap { $0.kind == .emblem ? $0 : nil } }
    private var chime: String { owned(settings.chimeID).flatMap { $0.kind == .chime ? $0.id : nil } ?? "" }
    private func owned(_ id: String) -> PackItem? {
        guard !id.isEmpty, data.packs?.owned.contains(id) == true else { return nil }
        return PackItem.named(id)
    }

    /// Adds a block's focus to the next pack.
    private func earnPacks(focused: Int, planned: Int, on start: Date) {
        guard settings.showsPacks else { return }
        let before = data.packs ?? PackState()
        settlePacks(starting: before)
        guard var state = data.packs else { return }
        let rolls = state.add(focused: focused, planned: planned, on: start)
        let sitting = sittingPacks.flatMap { $0.run == data.runStartedAt ? $0 : nil }
        sittingPacks = (data.runStartedAt, sitting?.before ?? before, (sitting?.rolls ?? []) + rolls)
        data.packs = state
        save()
    }

    /// Packs that don't depend on luck: the first one, once there's 25 minutes of focus to
    /// show for it, then one for placement, each new tier and each monthly challenge.
    private func settlePacks(starting fresh: PackState = PackState()) {
        guard settings.showsPacks else { return }
        var state: PackState
        if let saved = data.packs { state = saved } else {
            guard data.sessions.reduce(0, { $0 + $1.focusedSeconds }) >= PackState.secondsPerRoll else { return }
            state = fresh
            state.give(.welcome)
        }
        let standing = rankStanding
        if settings.showsRanks, let rank = standing.rank { state.reached(tier: rank.tier.rawValue, season: standing.season.start) }
        if let challenge = monthlyChallenge, challenge.done >= challenge.goal,
           let month = Calendar.current.dateInterval(of: .month, for: Date())?.start { state.metChallenge(month: month) }
        guard state != data.packs else { return }
        data.packs = state
        save()
    }

    func openNextPack() { shownPack = data.packs?.waiting.first }

    func closePack() {
        shownPack = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            showNextAward()
        }
    }

    /// The seal has torn: what's inside is yours.
    func tearOpen(_ pack: Pack) {
        guard var state = data.packs, state.open(pack.id) != nil else { return }
        data.packs = state
        save()
        if settings.playSounds { cuePlayer.playTear() }
    }

    func isUsing(_ item: PackItem) -> Bool {
        switch item.kind {
        case .chime: settings.chimeID == item.id
        case .emblem: settings.emblemID == item.id
        case .theme: settings.themeID == item.id
        }
    }

    /// Puts something you own to use, or goes back to the usual if it's already in use.
    func toggle(_ item: PackItem) {
        guard data.packs?.owns(item) == true else { return }
        let off = isUsing(item)
        updateSettings { settings in
            switch item.kind {
            case .chime: settings.chimeID = off ? "" : item.id
            case .emblem: settings.emblemID = off ? "" : item.id
            case .theme: settings.themeID = off ? ThemeChoice.obsidian.rawValue : item.id
            }
        }
    }

    /// Plays the end-of-block chime.
    func hearChime(_ id: String) { cuePlayer.play(.complete, voice: id) }

    private func store(_ awards: [AwardID: EarnedAward]) {
        data.awards = Dictionary(uniqueKeysWithValues: awards.map { ($0.key.rawValue, $0.value) })
        save()
    }
}
