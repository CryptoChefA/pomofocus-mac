import SwiftUI

struct FocusView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingNewTask = false
    @AppStorage("pomofocus.timelineCollapsed") private var timelineCollapsed = false
    /// Set when an earlier version folded the planner away for a focus block, so it can be
    /// brought back; the timeline no longer folds by itself.
    @AppStorage("pomofocus.timelineAutoCollapsed") private var timelineAutoCollapsed = false
    @Environment(\.compactLayout) private var compact
    @Environment(\.windowIsVisible) private var windowIsVisible
    /// On a narrow window the timeline slides out over the timer instead of beside it.
    @State private var timelineDrawerOpen = false
    @State private var confirmsAbandon = false
    /// A tab clicked while a timer runs: it's only shown, and the running block carries on
    /// until "Start" is pressed for it.
    @State private var browsedPhase: TimerPhase?
    @State private var showsStudyTogether = false
    /// The rough block whose suggestion was dismissed, so it doesn't come back.
    @State private var dismissedCoach: UUID?
    @Namespace private var phaseSelection
    /// Height of the timer column, so the dial can shrink and keep the controls in view.
    @State private var columnHeight: CGFloat = 860

    /// The pointer over the Rings theme's dial.
    @State private var ringHover = RingHover()

    /// Up to 300pt on tall windows, down to 140pt on short ones, so the controls stay in view.
    private var dialSize: CGFloat { min(300, max(140, columnHeight - 600)) }

    private var accent: Color { isAlerting ? NonnaTheme.alert : NonnaTheme.accent(for: model.phase) }

    /// Past the planned time, with the alert switched on.
    private var isAlerting: Bool { model.isOvertime && model.settings.overtimeAlert }
    /// Only flash while the clock is actually running over. Paused overtime holds steady red.
    private var isFlashing: Bool { isAlerting && model.status == .overtime }

    @AppStorage("displayName") private var displayName = ""
    @AppStorage(QuietClock.enabledKey) private var showsClock = true
    private var isBlackIce: Bool { ThemeManager.shared.themeID == ThemeChoice.blackIce.rawValue }
    private var isBespoke: Bool { ThemeManager.shared.themeID == ThemeChoice.bespoke.rawValue }

    /// "Good morning, Layla" once a name is set in Settings.
    private var greeting: String {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "Pomofocus" }
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        return "\(part), \(name)"
    }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 24) {
                    HStack {
                        if isBespoke, !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            // Bespoke greets you in a quick handwritten note.
                            Text(greeting)
                                .font(.custom("Bradley Hand", size: 18).weight(.bold))
                                .foregroundStyle(NonnaTheme.ink.opacity(0.88))
                        } else if isBlackIce {
                            // Black Ice signs its name in an icy script, glowing like frost.
                            IcyGreeting(text: greeting)
                        } else {
                            Text(greeting)
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(NonnaTheme.terracotta)
                        }
                        Spacer()
                        if showsClock {
                            QuietClock()
                                .padding(.trailing, 4)
                        }
                        TimelapseButton()
                        if model.settings.showsPacks, model.data.packs?.waiting.isEmpty == false { PackButton() }
                        if model.settings.showsRanks { RankButton() }
                        TogetherButton { showsStudyTogether = true }
                        Button {
                            CinematicController.shared.enter(model: model)
                        } label: {
                            Label("Cinema", systemImage: "tv")
                        }
                        .buttonStyle(NonnaButtonStyle(prominent: false))
                        .help("Show the timer full screen (⇧⌘F)")
                    }

                    if let change = model.planChange {
                        PlanChangeBanner(change: change) {
                            withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.planChange = nil }
                        }
                        .frame(maxWidth: 690)
                        .transition(.banner(reduceMotion: reduceMotion))
                    }

                    if let pausedAt = model.awayPausedAt {
                        AwayBanner(pausedAt: pausedAt)
                            .frame(maxWidth: 690)
                            .transition(.banner(reduceMotion: reduceMotion))
                    }

                    if StudyGroup.shared.isInGroup {
                        StudyGroupBar { showsStudyTogether = true }
                            .frame(maxWidth: 690)
                            .transition(.banner(reduceMotion: reduceMotion))
                    }

                    if !CrewStrip.focusing(CrewLink.shared.members, now: Date()).isEmpty {
                        CrewStrip { showsStudyTogether = true }
                            .frame(maxWidth: 690)
                            .transition(.banner(reduceMotion: reduceMotion))
                    }

                    // After a rough block: one suggestion for the break, matched to how it went.
                    if let suggestion = model.breakSuggestion, suggestion.blockID != dismissedCoach {
                        BreakNudge(kind: suggestion.kind) {
                            withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { dismissedCoach = suggestion.blockID }
                        }
                        .frame(maxWidth: 690)
                        .transition(.banner(reduceMotion: reduceMotion))
                    }

                    if let days = model.warmupOffer {
                        WarmupOffer(days: days)
                            .frame(maxWidth: 690)
                            .transition(.banner(reduceMotion: reduceMotion))
                    }

                    HardTaskBanner()
                        .frame(maxWidth: 690)

                    ThemeTip()
                        .frame(maxWidth: 690)

                    if model.status == .idle {
                        MoodCheckInBanner()
                            .frame(maxWidth: 690)
                        WeekReadyBanner()
                            .frame(maxWidth: 690)
                        YearReadyBanner()
                            .frame(maxWidth: 690)
                        WrapUpBanner()
                            .frame(maxWidth: 690)
                    }

                    VStack(spacing: 13) {
                        Text(isFocusing && model.settings.simpleTasks ? "Right now" : "What's your focus?")
                            .font(.system(size: 28, weight: .semibold))
                        focusSetup
                    }

                    timerCard
                        .frame(minWidth: 380, maxWidth: 690)
                }
                .frame(maxWidth: .infinity)
                .padding(28)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { columnHeight = $0 }
            .overlay(alignment: .bottomTrailing) {
                TimelapsePreview()
                    .padding(16)
                    .animation(reduceMotion ? nil : NonnaMotion.quick, value: Timelapse.shared.isRecording)
            }

            Rectangle().fill(NonnaTheme.line).frame(width: 1).ignoresSafeArea()

            if compact {
                TimelineRail(onExpand: toggleDrawer)
            } else {
                // The timeline stays built and slides by width, so opening it is one smooth
                // motion instead of building the whole day mid-animation.
                HStack(spacing: 0) {
                    if timelineCollapsed {
                        TimelineRail(onExpand: toggleTimeline)
                            .transition(.opacity)
                    }
                    DayTimelineView(onCollapse: toggleTimeline)
                        .frame(width: 540)
                        .frame(width: timelineCollapsed ? 0 : 540, alignment: .leading)
                        .clipShape(SidesOnly())
                        .allowsHitTesting(!timelineCollapsed)
                        .accessibilityHidden(timelineCollapsed)
                }
            }
        }
        .clipShape(SidesOnly())
        .overlay(alignment: .trailing) {
            if compact && timelineDrawerOpen {
                ZStack(alignment: .trailing) {
                    // The shade and the drawer run up under the title bar too, so no light
                    // band is left across the top.
                    Color.black.opacity(NonnaTheme.isDark ? 0.4 : 0.15)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture(perform: toggleDrawer)
                        .transition(.opacity)
                    DayTimelineView(onCollapse: toggleDrawer)
                        .frame(width: 460)
                        .background(NonnaTheme.cream.ignoresSafeArea())
                        .overlay(alignment: .leading) { Rectangle().fill(NonnaTheme.line).frame(width: 1) }
                        .shadow(color: .black.opacity(0.35), radius: 30, x: -8)
                        .transition(.move(edge: .trailing))
                }
            }
        }
        .onAppear(perform: unfoldPlannerFoldedByApp)
        .onChange(of: compact) { _, isCompact in
            if !isCompact { timelineDrawerOpen = false }
        }
        // A join link opens Study together with its code ready.
        .onChange(of: StudyGroup.shared.pendingCode) { _, code in
            if code != nil { showsStudyTogether = true }
        }
        .onAppear { if StudyGroup.shared.pendingCode != nil { showsStudyTogether = true } }
        // A crew link opens Study together, where the crew is, with its code ready.
        .onChange(of: CrewLink.shared.pendingCode) { _, code in
            if code != nil { showsStudyTogether = true }
        }
        .onAppear { if CrewLink.shared.pendingCode != nil { showsStudyTogether = true } }
        .sheet(isPresented: $showsStudyTogether) {
            StudyTogetherSheet { showsStudyTogether = false }
                .environment(model)
        }
        .sheet(isPresented: $showingNewTask) {
            NewTaskView()
                .environment(model)
        }
        // A looked-at tab is let go once the timer stops or moves on by itself.
        .onChange(of: model.phase) { _, _ in browsedPhase = nil }
        .onChange(of: model.status) { _, status in if status == .idle { browsedPhase = nil } }
        .onChange(of: model.intention) { _, _ in model.persistDraft() }
        .onChange(of: model.note) { _, _ in model.persistDraft() }
    }

    private var isFocusing: Bool { model.status != .idle && model.phase == .focus }

    /// The timeline stays open through a block, so its shaded run-out stays in view. Versions
    /// 0.22.3 to 0.22.6 folded it away during focus; bring back one they left folded.
    private func unfoldPlannerFoldedByApp() {
        guard !compact, timelineAutoCollapsed else { return }
        timelineAutoCollapsed = false
        if timelineCollapsed { toggleTimeline() }
    }

    private func toggleDrawer() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.06)) {
            timelineDrawerOpen.toggle()
        }
    }

    private func toggleTimeline() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.08)) {
            timelineCollapsed.toggle()
        }
    }

    private var focusSetup: some View {
        FocusPicker(showingNewList: $showingNewTask)
    }

    private var todayProgress: some View {
        // Includes the block that's running, like the menu bar and Cinema do. Minutes only,
        // so this redraws once a minute rather than every second.
        let live = model.phase == .focus && model.status != .idle ? model.elapsedSeconds / 60 * 60 : 0
        let todaySeconds = model.todayRecordedFocusSeconds + live
        let goal = max(1, model.settings.dailyGoalMinutes * 60)
        return VStack(alignment: .trailing, spacing: 5) {
            Text("Today")
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(NonnaTheme.secondaryInk)
            Text("\(todaySeconds.focusDurationString) / \((goal).focusDurationString)")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
            ProgressView(value: min(1, Double(todaySeconds) / Double(goal)))
                .tint(NonnaTheme.terracotta)
                .frame(width: 130)
        }
        .padding(.trailing, 4)
    }

    private var timerCard: some View {
        NonnaCard(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(TimerPhase.allCases, id: \.self) { phase in
                        Button {
                            withAnimation(reduceMotion ? nil : NonnaMotion.selection) {
                                // Following a group: the host chooses the phase.
                                if StudyGroup.shared.isFollowing { return }
                                if model.status == .idle && !model.isBreathing {
                                    browsedPhase = nil
                                    model.selectPhase(phase)
                                } else {
                                    // A timer is going: just show this tab, and offer to start it.
                                    browsedPhase = phase == model.phase ? nil : phase
                                }
                            }
                        } label: {
                            ZStack {
                                if shownPhase == phase {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(NonnaTheme.pane(NonnaTheme.raisedPaper))
                                        .matchedGeometryEffect(id: "phase-surface", in: phaseSelection)
                                        .padding(4)
                                }
                                Text(phase == .focus ? "Focus" : phase == .shortBreak ? "Short rest" : "Long rest")
                                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                                    .foregroundStyle(shownPhase == phase ? NonnaTheme.ink : NonnaTheme.secondaryInk)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .contentShape(Rectangle())
                            .overlay(alignment: .bottom) {
                                if shownPhase == phase {
                                    Capsule()
                                        .fill(NonnaTheme.accent(for: phase))
                                        .frame(width: 28, height: 1.5)
                                        .matchedGeometryEffect(id: "phase-indicator", in: phaseSelection)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .background(NonnaTheme.pane(NonnaTheme.sunken, 0.72))
                .overlay(alignment: .bottom) { Rectangle().fill(NonnaTheme.line).frame(height: 0.8) }

                VStack(spacing: 22) {
                    ZStack {
                        if model.isBreathing {
                            BreathingRitualView(
                                stage: model.breathingStage,
                                cycle: model.breathingCycle,
                                accent: accent
                            )
                            .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        } else if let preview {
                            // The break (or focus) as it would start now, still and unstarted.
                            PremiumTimerDial(
                                progress: min(1, Double(model.previewSeconds(for: preview)) / 3_600),
                                accent: NonnaTheme.accent(for: preview),
                                isActive: false,
                                isPaused: false,
                                reduceMotion: reduceMotion,
                                rings: RingValues.isOn ? model.ringValues(block: 0, elapsed: elapsed(at: Date())) : nil,
                                ringHover: ringHover
                            )
                            .transition(.opacity)
                        } else {
                            TimelineView(.animation(minimumInterval: dialFrameInterval, paused: !shouldAnimateDial)) { context in
                                PremiumTimerDial(
                                    progress: smoothDialFraction(at: context.date),
                                    accent: accent,
                                    isActive: model.status != .idle,
                                    isPaused: model.status == .paused,
                                    reduceMotion: reduceMotion,
                                    rings: RingValues.isOn ? rings(at: context.date) : nil,
                                    ringHover: ringHover
                                )
                            }
                            .overlay {
                                // In Black Ice a paused block frosts over.
                                if isBlackIce, model.status == .paused {
                                    FrostOverlay()
                                        .padding(40)
                                        .transition(.opacity)
                                }
                            }
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.8), value: model.status == .paused)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        }
                    }
                    .frame(width: 300, height: 300)
                    .scaleEffect(dialSize / 300)
                    .frame(width: dialSize, height: dialSize)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        if RingValues.isOn, !model.isBreathing {
                            RingsHoverLayer(hover: ringHover, dialSize: dialSize, preview: preview)
                        }
                    }
                    .animation(reduceMotion ? nil : NonnaMotion.settle, value: model.isBreathing)

                    if !model.isBreathing {
                        // Its own view, so the once-a-second change redraws these three lines
                        // and not the whole screen around them.
                        ClockReadout(accent: preview.map { NonnaTheme.accent(for: $0) } ?? accent,
                                     isAlerting: preview == nil && isAlerting,
                                     isFlashing: preview == nil && isFlashing,
                                     preview: preview)
                        if shownPhase != .focus { BreakLengthRow(phase: shownPhase, isPreview: preview != nil) }
                    }

                    timerControls
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 24)
            }
            .frame(maxWidth: .infinity, minHeight: dialSize + 300)
        }
    }


    /// How often the dial redraws while it runs. The progress ring (r ≈ 123 pt) is the
    /// fastest-moving edge; redrawing each time it travels a quarter point keeps the sweep
    /// visually continuous. A 25-minute block needs about 2 frames a second, a 5-minute
    /// break about 10, and very short blocks are capped at 30.
    private var dialFrameInterval: Double {
        let pointsPerSecond = 2 * Double.pi * 123 / Double(max(1, model.plannedSeconds))
        return min(1, max(1.0 / 30.0, 0.25 / pointsPerSecond))
    }

    private var shouldAnimateDial: Bool {
        windowIsVisible && !reduceMotion && !model.isBreathing && (model.status == .running || model.status == .overtime)
    }

    /// Exact progress at the frame's date, read from the session's active intervals, so
    /// the hand sweeps continuously without a per-second state anchor (which cost a second
    /// full redraw of this view every tick).
    private func smoothDialFraction(at date: Date) -> Double {
        if model.status == .idle {
            return min(1, Double(model.plannedSeconds) / 3_600)
        }
        if model.isOvertime { return 1 }
        guard model.plannedSeconds > 0 else { return 0 }

        let elapsed = model.activityIntervals.reduce(0.0) { $0 + $1.duration(through: date) }
        return min(1, max(0, elapsed / Double(model.plannedSeconds)))
    }

    private func elapsed(at date: Date) -> Double {
        model.activityIntervals.reduce(0.0) { $0 + $1.duration(through: date) }
    }

    /// The Rings dial starts empty and fills, where the usual one shows the planned minutes.
    private func rings(at date: Date) -> RingValues {
        model.ringValues(block: model.status == .idle ? 0 : smoothDialFraction(at: date), elapsed: elapsed(at: date))
    }

    private var timerControlState: String {
        if model.isBreathing { return "breathing" }
        if model.canAdvanceCycle { return "advance-\(model.phase.rawValue)" }
        if model.status == .idle { return "idle-\(model.phase.rawValue)-\(model.hasOpenRun)" }
        return "\(model.status.rawValue)-\(model.phase.rawValue)"
    }

    /// Stops for now and keeps everything tracked. Shown only while something is running or paused.
    private var endSessionButton: some View {
        Button {
            model.endSession()
        } label: {
            Label("End session", systemImage: "stop.fill")
        }
        .buttonStyle(NonnaButtonStyle(prominent: false))
        .help("Save what you've tracked and stop (⌘.)")
    }

    /// The tab that looks chosen: one being looked at while a timer runs, or the timer's own.
    private var shownPhase: TimerPhase { browsedPhase ?? model.phase }

    /// A tab being looked at while a timer runs: the dial and clock show it, not the timer.
    private var preview: TimerPhase? {
        guard let browsedPhase, browsedPhase != model.phase, model.status != .idle || model.isBreathing else { return nil }
        return browsedPhase
    }

    @ViewBuilder
    private var timerControls: some View {
        HStack(spacing: 10) {
            if case let .following(host) = StudyGroup.shared.role {
                // The host leads; this timer follows, so its own buttons would only fight it.
                Label("\(host) leads the timer", systemImage: "person.2.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                Button("Leave Group") { StudyGroup.shared.leave() }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
            } else if let browsed = browsedPhase, browsed != model.phase, model.status != .idle || model.isBreathing {
                // Looking at another tab while a block runs: nothing has stopped. Starting it
                // ends the current block (saving what was done) and begins this one.
                Button {
                    browsedPhase = nil
                    model.selectPhase(browsed)
                    model.start()
                } label: {
                    Label(browsed == .focus ? "Start focus" : browsed == .shortBreak ? "Start short break" : "Start long break",
                          systemImage: "play.fill")
                }
                .buttonStyle(NonnaButtonStyle(color: NonnaTheme.accent(for: browsed)))
                .help(model.phase == .focus ? "Save this block and start the break" : "End this break and start focusing")

                Button {
                    withAnimation(reduceMotion ? nil : NonnaMotion.selection) { browsedPhase = nil }
                } label: {
                    Label(model.phase == .focus ? "Keep focusing" : "Keep resting", systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(NonnaButtonStyle(prominent: false))
            } else if model.isBreathing {
                Button("Skip breaths") { model.skipBreathing() }
                    .buttonStyle(NonnaButtonStyle(color: accent))
                Button("Cancel") { model.cancelBreathing() }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
            } else if model.canAdvanceCycle {
                Button {
                    model.advanceToNextPhase()
                } label: {
                    Label(model.nextActionTitle, systemImage: "arrow.right")
                }
                .buttonStyle(NonnaButtonStyle(color: model.cycleNextPhase.map { NonnaTheme.accent(for: $0) } ?? accent))

                if model.phase == .focus, model.isOvertime {
                    Button {
                        model.skipBreakAndStartFocus()
                    } label: {
                        Label("Skip break", systemImage: "forward.end.fill")
                    }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                }

                endSessionButton

                if model.status != .idle {
                    Menu {
                        Button(model.status == .paused ? "Resume" : "Pause") { model.togglePause() }
                        Divider()
                        Button("Abandon timer…", role: .destructive) { confirmsAbandon = true }
                    } label: {
                        Image(systemName: "ellipsis")
                            .frame(width: 30, height: 42)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
            } else if model.status == .idle {
                Button {
                    model.start()
                } label: {
                    Label(model.phase == .focus ? "Begin focus" : "Begin rest", systemImage: "play.fill")
                }
                .buttonStyle(NonnaButtonStyle(color: accent))

                Button {
                    model.resetScreenRequest += 1
                } label: {
                    Label("Reset", systemImage: "wind")
                }
                .buttonStyle(NonnaButtonStyle(prominent: false))
                .help("Reset with a walk, a brain dump or a guided breath")
            } else {
                Button {
                    model.togglePause()
                } label: {
                    Label(model.status == .paused ? "Resume" : "Pause", systemImage: model.status == .paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(NonnaButtonStyle(color: accent))

                if model.phase != .focus {
                    Button {
                        model.skipBreakAndStartFocus()
                    } label: {
                        Label("Skip break", systemImage: "forward.end.fill")
                    }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                }

                endSessionButton

                if model.phase == .focus, !model.isOvertime {
                    Button { model.showsResetSheet = true } label: {
                        Label("Drifting?", systemImage: "wind")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .help("Lost focus? Try a reset")
                }

                Menu {
                    if model.phase == .focus {
                        Button("Finish and take a break") {
                            model.skipToNextPhase()
                        }
                        Divider()
                    } else {
                        Button("Reset…") { model.showsResetSheet = true }
                        Divider()
                    }
                    Button("Abandon timer…", role: .destructive) { confirmsAbandon = true }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 38, height: 42)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        .confirmationDialog("Abandon this timer?", isPresented: $confirmsAbandon) {
            Button("Abandon and discard", role: .destructive) { model.abandon() }
            Button("End session and keep it") { model.endSession() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Abandoning throws away the time tracked in this block. End session keeps it.")
        }
        .id(timerControlState)
        .transition(.opacity.combined(with: .scale(scale: 0.97)))
        .animation(reduceMotion ? nil : NonnaMotion.selection, value: timerControlState)
    }
}

private struct PremiumTimerDial: View {
    let progress: Double
    let accent: Color
    let isActive: Bool
    let isPaused: Bool
    let reduceMotion: Bool
    /// Set in the Rings theme, which has a dial of its own.
    var rings: RingValues?
    var ringHover: RingHover?

    private var clampedProgress: Double { min(1, max(0, progress)) }

    var body: some View {
        if let rings {
            RingsDial(values: rings, isActive: isActive, hover: ringHover)
        } else {
            dial
        }
    }

    private var dial: some View {
        ZStack {
            // The face and bezel never change, so they are separate views with no inputs:
            // SwiftUI reuses them as-is and only the moving layers are rebuilt each frame.
            PremiumDialFace()

            PieSlice(progress: clampedProgress)
                .fill(
                    AngularGradient(
                        colors: [accent.opacity(0.18), accent.opacity(0.5), accent.opacity(0.28)],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    )
                )
                .padding(28)
                .opacity(isActive ? 1 : 0.72)

            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(
                    LinearGradient(
                        colors: [accent.opacity(0.36), accent.opacity(0.92)],
                        startPoint: .top,
                        endPoint: .bottomTrailing
                    ),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(27)
                .shadow(color: accent.opacity(isActive ? 0.28 : 0.08), radius: 7)

            if ThemeManager.shared.themeID == ThemeChoice.piano.rawValue {
                RomanDialMarkings()
            }

            PremiumDialBezel()

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [accent.opacity(0.42), accent, NonnaTheme.ink.opacity(0.92)],
                        startPoint: .bottom,
                        endPoint: .top
                    )
                )
                .frame(width: 3, height: 101)
                .offset(y: -50.5)
                .rotationEffect(.degrees(clampedProgress * 360))
                .shadow(color: accent.opacity(isActive && !isPaused ? 0.42 : 0.18), radius: 5)

            Capsule()
                .fill(accent.opacity(0.38))
                .frame(width: 2, height: 20)
                .offset(y: 10)
                .rotationEffect(.degrees(clampedProgress * 360))

            Circle()
                .fill(NonnaTheme.sunken)
                .frame(width: 25, height: 25)
                .overlay {
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [NonnaTheme.ink, accent.opacity(0.82)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 3.5
                        )
                }
                .overlay {
                    Circle()
                        .fill(NonnaTheme.ink)
                        .frame(width: 5, height: 5)
                }
                .shadow(color: accent.opacity(0.28), radius: reduceMotion ? 3 : 7)
        }
        .drawingGroup(opaque: false, colorMode: .linear)
        // Shadow outside the flattened layer, so it isn't clipped into a square.
        .background {
            Circle()
                .fill(NonnaTheme.cream)
                .padding(27)
                .shadow(color: .black.opacity(NonnaTheme.colorScheme == .dark ? 0.42 : 0.14), radius: 20, y: 10)
        }
    }
}

private struct PremiumDialFace: View {
    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        NonnaTheme.raisedPaper.opacity(0.98),
                        NonnaTheme.raisedPaper.opacity(0.9),
                        NonnaTheme.sunken.opacity(0.96)
                    ],
                    center: .center,
                    startRadius: 18,
                    endRadius: 142
                )
            )
            .padding(27)
    }
}

private struct PremiumDialBezel: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.12), NonnaTheme.strongLine.opacity(0.9), .black.opacity(0.22)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
                .padding(27)

            DialTicks(radius: 143, major: false, majorSize: CGSize(width: 1.25, height: 9), minorSize: CGSize(width: 0.7, height: 4))
                .fill(NonnaTheme.line.opacity(0.9))
            DialTicks(radius: 143, major: true, majorSize: CGSize(width: 1.25, height: 9), minorSize: CGSize(width: 0.7, height: 4))
                .fill(NonnaTheme.secondaryInk.opacity(0.62))
        }
    }
}

private struct PieSlice: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addArc(
            center: center,
            radius: radius,
            startAngle: .degrees(-90),
            endAngle: .degrees(-90 + min(1, max(0, progress)) * 360),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

/// The breathing ritual: six petals that bloom outward and turn as you breathe in, then
/// fold back as you breathe out, in the theme's colours. Six shapes and two animated
/// values, so it costs next to nothing to draw.
private struct BreathingRitualView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let stage: BreathingStage
    let cycle: Int
    let accent: Color
    @State private var expanded = false

    var body: some View {
        VStack(spacing: 22) {
            BreathingFlower(expanded: expanded, accent: accent)
                .frame(height: 230)

            VStack(spacing: 8) {
                Text(stage.prompt)
                    .font(.system(size: 22, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(NonnaTheme.ink)
                    .contentTransition(.interpolate)
                    .animation(reduceMotion ? nil : NonnaMotion.quick, value: stage)
                Text("Breath \(cycle) of 3")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
        }
        .onAppear {
            expanded = stage == .exhale
            DispatchQueue.main.async { animate(to: stage) }
        }
        .onChange(of: stage) { _, nextStage in
            animate(to: nextStage)
        }
        .accessibilityElement(children: .combine)
    }

    private func animate(to nextStage: BreathingStage) {
        let duration = nextStage == .inhale
            ? Double(AppModel.breathingInhaleSeconds)
            : Double(AppModel.breathingExhaleSeconds)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: duration)) {
            expanded = nextStage == .inhale
        }
    }
}

/// Six overlapping petals that open on a breath in and close on a breath out. The caller
/// animates `expanded` over the length of the breath.
struct BreathingFlower: View {
    @Environment(\.colorScheme) private var colorScheme
    let expanded: Bool
    let accent: Color

    private static let petals = 6

    private var colors: [Color] {
        // Only the theme's accent and its lighter shade, so the flower always matches the look.
        let palette = [accent, NonnaTheme.darkTerracotta]
        return (0..<Self.petals).map { palette[$0 % palette.count] }
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let petal = size * 0.5
            ZStack {
                ForEach(0..<Self.petals, id: \.self) { index in
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [colors[index].opacity(0.95), colors[index].opacity(0.55)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: petal, height: petal)
                        .offset(y: expanded ? -petal * 0.5 : 0)
                        .rotationEffect(.degrees(Double(index) / Double(Self.petals) * 360))
                        .opacity(colorScheme == .dark ? 0.6 : 0.5)
                        .blendMode(colorScheme == .dark ? .screen : .multiply)
                }
            }
            .compositingGroup()
            .scaleEffect(expanded ? 1 : 0.38)
            .rotationEffect(.degrees(expanded ? 0 : -90))
            .shadow(color: accent.opacity(expanded ? 0.3 : 0.12), radius: expanded ? 24 : 10)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

/// The time of day, small and in the softer ink, in the corner where macOS keeps its own
/// clock. It changes once a minute and never shows seconds, so it answers "am I late?"
/// at a glance without ticking at you. Settings → Experience turns it off.
struct QuietClock: View {
    static let enabledKey = "focus.showClock"

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(NonnaTheme.secondaryInk)
                .contentTransition(.numericText())
                .accessibilityLabel("The time is \(context.date.formatted(date: .omitted, time: .shortened))")
        }
        .help(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
    }
}

/// The New list sheet. Typing finishes the name of a list you already have (Tab takes it),
/// and lists that match show underneath, so you add to one instead of making a copy.
struct NewTaskView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var color = "BDA56F"
    /// What using an existing list does; by default it becomes the timer's list.
    var onUse: ((UUID) -> Void)?

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var existing: FocusTask? {
        let lists = model.tasks
        return ListCompletion.existing(name, among: lists.map(\.name)).map { lists[$0] }
    }

    var body: some View {
        let existing = self.existing
        VStack(alignment: .leading, spacing: 22) {
            SectionHeading(title: "New list")
            VStack(alignment: .leading, spacing: 8) {
                CompletingField(
                    text: $name,
                    placeholder: "List name, like a course or project",
                    font: .systemFont(ofSize: 18, weight: .semibold),
                    suggest: { typed in ListCompletion.suggestion(for: typed, among: model.tasks.map(\.name)) },
                    focusOnAppear: true,
                    onSubmit: submit
                )
                .frame(height: 24)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(NonnaTheme.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(NonnaTheme.strongLine, lineWidth: 0.8) }
                ListSuggestions(query: name) { use($0.id) }
            }
            if existing == nil {
                ListColorPicker(hex: $color, size: 28)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                Button(existing.map { "Use \($0.name)" } ?? "Create list", action: submit)
                    .buttonStyle(NonnaButtonStyle())
                    .disabled(trimmed.isEmpty)
            }
        }
        .padding(28)
        .frame(width: 490)
        .background(NonnaTheme.cream)
    }

    /// Return and the button: an existing name opens that list, a new one is made.
    private func submit() {
        guard !trimmed.isEmpty else { return }
        if let existing {
            use(existing.id)
        } else {
            model.addTask(name: trimmed, colorHex: color)
            dismiss()
        }
    }

    private func use(_ id: UUID) {
        if let onUse { onUse(id) } else { model.selectList(id) }
        dismiss()
    }
}

struct ReflectionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var picked: Int?
    /// Rated Scattered or Restless: one more tap says why.
    @State private var asksWhy = false
    let session: FocusSession

    private static let feelings = FocusQuality.words

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeading(title: asksWhy ? "What got in the way?"
                               : model.settings.rateFocus == .everyBlock ? "How did that block feel?" : "How did this session feel?")
                Label(summary, systemImage: "timer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }

            if asksWhy {
                HStack(spacing: 10) {
                    ForEach(Array(RoughReason.allCases.enumerated()), id: \.element) { index, reason in
                        Button { model.saveReflection(rating: picked ?? 2, reason: reason) } label: {
                            Text(reason.title)
                                .font(.system(size: 12, weight: .medium))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity, minHeight: 74)
                                .padding(.horizontal, 8)
                                .foregroundStyle(NonnaTheme.ink)
                                .background(NonnaTheme.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.line, lineWidth: 1) }
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                        .help("\(reason.title) (⌘\(index + 1))")
                    }
                }
                .transition(.opacity)
            } else {
            // One click rates it and closes; no writing at the end of a sitting.
            HStack(spacing: 10) {
                ForEach(Self.feelings.indices, id: \.self) { index in
                    let value = index + 1
                    let isPicked = picked == value
                    Button { choose(value) } label: {
                        VStack(spacing: 8) {
                            Image(systemName: isPicked ? "circle.inset.filled" : "circle")
                                .font(.system(size: 22))
                            Text(Self.feelings[index])
                                .font(.system(size: 12, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .foregroundStyle(isPicked ? NonnaTheme.terracotta : NonnaTheme.secondaryInk)
                        .background(isPicked ? NonnaTheme.terracotta.opacity(0.12) : NonnaTheme.paper,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isPicked ? NonnaTheme.terracotta.opacity(0.5) : NonnaTheme.line, lineWidth: 1)
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    // ⌘1 to ⌘5, not the bare digits: the sheet can appear while you're typing.
                    .keyboardShortcut(KeyEquivalent(Character(String(value))), modifiers: .command)
                    .help("\(Self.feelings[index]) (⌘\(value))")
                }
            }
            .transition(.opacity)
            }

            HStack {
                Spacer()
                Button("Skip") {
                    if asksWhy, let picked { model.saveReflection(rating: picked) } else { model.skipReflection() }
                }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(30)
        .frame(width: 560)
        .background(NonnaTheme.cream)
    }

    private func choose(_ value: Int) {
        guard picked == nil else { return }
        withAnimation(reduceMotion ? nil : NonnaMotion.selection) { picked = value }
        // A moment to see the choice land before the sheet goes.
        Task {
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 350))
            if value <= 2 {
                withAnimation(reduceMotion ? nil : NonnaMotion.quick) { asksWhy = true }
            } else {
                model.saveReflection(rating: value)
            }
        }
    }

    /// One block's time, or the whole sitting's when rating a session.
    private var summary: String {
        let ids = model.reflectionRunIDs
        guard ids.count > 1 else { return session.focusedSeconds.focusDurationString }
        let rated = model.sessions.filter { ids.contains($0.id) }
        let total = rated.reduce(0) { $0 + $1.focusedSeconds }
        let blocks = FocusSession.mergedBlocks(rated).count
        guard blocks > 1 else { return total.focusDurationString }
        return "\(blocks) blocks, \(total.focusDurationString)"
    }
}

/// Crops what slides past the left and right edges, but leaves the top and bottom alone, so
/// backgrounds still run up under the title bar.
private struct SidesOnly: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -200)) }
}

/// The day timeline, tucked away: a slim strip on the right edge with today's total and
/// a live dot while a timer runs. Click anywhere on it to pull the timeline back out.
private struct TimelineRail: View {
    @Environment(AppModel.self) private var model
    let onExpand: () -> Void
    @State private var hovering = false

    private var todayText: String {
        let live = model.phase == .focus && model.status != .idle ? model.elapsedSeconds : 0
        return (model.todayRecordedFocusSeconds + live).focusDurationString
    }

    var body: some View {
        Button(action: onExpand) {
            VStack(spacing: 22) {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .background(hovering ? NonnaTheme.strongLine : NonnaTheme.raisedPaper)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }

                if model.status != .idle {
                    Circle()
                        .fill(NonnaTheme.accent(for: model.phase))
                        .frame(width: 7, height: 7)
                        .shadow(color: NonnaTheme.accent(for: model.phase).opacity(0.7), radius: 5)
                        .help("A timer is running")
                }

                Text("Timeline")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .fixedSize()
                    .rotationEffect(.degrees(90))
                    .frame(width: 14, height: 80)

                Text(todayText)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(NonnaTheme.terracotta)
                    .fixedSize()
                    .rotationEffect(.degrees(90))
                    .frame(width: 14, height: 70)

                Spacer(minLength: 0)
            }
            .padding(.top, 18)
            .frame(width: 52)
            .frame(maxHeight: .infinity)
            .background(NonnaSurface(shape: Rectangle(), tint: NonnaTheme.sunken, opacity: hovering ? 0.95 : 0.72).ignoresSafeArea())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(NonnaMotion.quick, value: hovering)
        .keyboardShortcut("t", modifiers: [.command, .option])
        .help("Show the timeline (⌥⌘T)")
        .accessibilityLabel("Show the timeline")
    }
}

/// Shown after the away guard paused a timer that was running over.
private struct AwayBanner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model
    let pausedAt: Date

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "moon.zzz.fill")
                .font(.system(size: 20))
                .foregroundStyle(NonnaTheme.sage)
            // Read once a minute, so the "for 18 min" stays right while it waits.
            TimelineView(.everyMinute) { context in
                let minutes = max(1, Int(context.date.timeIntervalSince(pausedAt) / 60))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Were you still focusing?")
                        .font(.system(size: 14, weight: .semibold))
                    Text("The timer paused at \(pausedAt.formatted(date: .omitted, time: .shortened)) because you seemed away from your Mac. If you kept working, count those \(minutes) min.")
                        .font(.system(size: 12))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Button("End session") { withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.endSession() } }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(NonnaTheme.secondaryInk)
            Button("Don't count it") { withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.togglePause() } }
                .buttonStyle(NonnaButtonStyle(prominent: false))
                .help("Resume from where the timer paused")
            Button("Count it") { withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.countAwayTime() } }
                .buttonStyle(NonnaButtonStyle())
                .help("Count the time since it paused, and keep going")
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(NonnaTheme.sage.opacity(0.1))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(NonnaTheme.sage.opacity(0.45), lineWidth: 0.8) }
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

/// Piano's dial furniture: a railway minute track and twelve black Roman numerals set
/// radially, the way a classic dress watch does it. Drawn once; it never moves.
private struct RomanDialMarkings: View {
    private static let numerals = ["XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI"]

    var body: some View {
        ZStack {
            // Railway track: two fine rings with a short bar for every minute.
            Circle().stroke(NonnaTheme.ink.opacity(0.85), lineWidth: 0.7).frame(width: 236, height: 236)
            Circle().stroke(NonnaTheme.ink.opacity(0.85), lineWidth: 0.7).frame(width: 226, height: 226)
            ForEach(0..<60, id: \.self) { minute in
                Rectangle()
                    .fill(NonnaTheme.ink.opacity(0.8))
                    .frame(width: minute % 5 == 0 ? 1.2 : 0.6, height: 5)
                    .offset(y: -115.5)
                    .rotationEffect(.degrees(Double(minute) * 6))
            }
            // The name, engraved under the twelve.
            Text("POMOFOCUS")
                .font(.system(size: 10, weight: .semibold, design: .serif))
                .tracking(1.8)
                .foregroundStyle(NonnaTheme.ink)
                .offset(y: -52)
            ForEach(0..<12, id: \.self) { hour in
                Text(Self.numerals[hour])
                    .font(.system(size: 19, weight: .semibold, design: .serif))
                    .tracking(-0.5)
                    .foregroundStyle(NonnaTheme.ink)
                    .scaleEffect(x: 0.82, y: 1.25)
                    .offset(y: -94)
                    .rotationEffect(.degrees(Double(hour) * 30))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The phase label, the big clock and the start-to-end times under the dial. These change
/// every second, so they read the timer here, where only they redraw; and while the window
/// can't be seen they stop reading it, so a hidden window isn't woken each second.
private struct ClockReadout: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.windowIsVisible) private var windowIsVisible
    let accent: Color
    let isAlerting: Bool
    let isFlashing: Bool
    /// A tab being looked at while the timer runs: shown here instead of the timer.
    var preview: TimerPhase?

    private var seconds: Int { windowIsVisible ? model.displaySeconds : model.unobservedDisplaySeconds }
    private var clockText: String {
        if let preview { return model.previewSeconds(for: preview).clockString }
        return (model.isOvertime ? "+" : "") + seconds.clockString
    }

    var body: some View {
        VStack(spacing: 7) {
            Text(timerStateLabel)
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(accent)
                .help(model.easedFocusReason ?? "")
                .padding(.horizontal, isAlerting ? 9 : 0)
                .frame(height: isAlerting ? 20 : nil)
                .background {
                    if isAlerting {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(NonnaTheme.alert.opacity(0.13))
                    }
                }
                .overlay {
                    if isAlerting {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .stroke(NonnaTheme.alert.opacity(0.75), lineWidth: 0.8)
                    }
                }
                .alertFlash(isFlashing)
            LayerRollingClock(
                text: clockText,
                countsDown: preview != nil || !model.isOvertime,
                travel: 22,
                animated: !reduceMotion,
                size: 56,
                color: isAlerting ? NonnaTheme.alert : NonnaTheme.ink,
                glows: isAlerting,
                flashes: isFlashing
            )
            .accessibilityElement()
            .accessibilityLabel(preview != nil ? clockText : (model.isOvertime ? "Overtime " : "") + seconds.clockString)
            Text(timerRangeText)
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(NonnaTheme.secondaryInk)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper))
                .clipShape(Capsule())
                .overlay { Capsule().stroke(NonnaTheme.line, lineWidth: 0.8) }
            if preview != nil {
                // The block that's really running, so it's clear nothing has stopped.
                Text("\(model.phase == .focus ? "Focus" : "Your break") is still running, \((model.isOvertime ? "+" : "") + seconds.clockString)\(model.isOvertime ? " over" : " left")")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(NonnaTheme.accent(for: model.phase))
                    .padding(.top, 2)
            }
        }
    }

    private var timerStateLabel: String {
        if let preview { return preview.compactTitle }
        if model.awaitingNextPhase != nil { return "Break complete" }
        if model.status == .overtime { return model.phase == .focus ? "Focus overtime" : "Break overtime" }
        if model.easedFocusReason != nil { return "Warm-up" }
        return model.phase.compactTitle
    }

    private var timerRangeText: String {
        let now = Date()
        if let preview {
            // When it would run if started now.
            let end = now.addingTimeInterval(TimeInterval(model.previewSeconds(for: preview)))
            return (now..<end).formatted(date: .omitted, time: .shortened)
        }
        let interval = model.activityIntervals.last
        let start = interval?.startedAt ?? model.activeTimerStartedAt ?? now
        let end: Date
        if model.status == .idle {
            end = now.addingTimeInterval(TimeInterval(model.plannedSeconds))
        } else if model.status == .paused {
            end = interval?.endedAt ?? now
        } else if model.isOvertime {
            end = now
        } else {
            // From the block's exact focused time, so this line doesn't redraw every second.
            end = now.addingTimeInterval(max(0, Double(model.plannedSeconds) - model.exactActiveSeconds(at: now)))
        }
        return (start..<max(end, start)).formatted(date: .omitted, time: .shortened)
    }
}
