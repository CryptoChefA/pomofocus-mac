import PomofocusShared
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable {
    case focus = "Focus"
    case tasks = "Tasks"
    case progress = "Progress"
    case settings = "Settings"

    var id: String { rawValue }
    var icon: String {
        switch self {
        case .focus: "timer"
        case .progress: "chart.bar.xaxis"
        case .tasks: "checklist"
        case .settings: "slider.horizontal.3"
        }
    }
}

extension RootView {
    /// Shows the sidebar now, or hides it a moment after the pointer leaves.
    func revealSidebar(_ show: Bool) {
        hideSidebar?.cancel()
        let motion: Animation? = reduceMotion ? nil : .spring(duration: 0.38, bounce: 0.12)
        if show {
            withAnimation(motion) { sidebarShown = true }
        } else {
            hideSidebar = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                withAnimation(motion) { sidebarShown = false }
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: AppSection = .focus
    /// The sidebar hides until the pointer reaches the window's left edge.
    @State private var sidebarShown = false
    @State private var hideSidebar: Task<Void, Never>?
    @State private var workSuggestions: [WorkSuggestion] = []

    /// Any sheet other than the focus rating.
    private var otherSheetShowing: Bool {
        model.needsOnboarding || Updater.shared.showsSheet || model.showsWrapUp
            || model.weekSheetStart != nil || model.yearSheet != nil || model.showsMoodCheckIn
            || Updater.shared.showsWhatsNew || !workSuggestions.isEmpty || Timelapse.shared.revealing
    }

    /// What the award is for, and when it was earned.
    private func awardDetail(_ shown: ShownAward) -> String {
        guard !shown.celebrate, let earned = model.awards[shown.id] else { return shown.id.detail }
        let date = earned.first.formatted(date: .long, time: .omitted)
        if shown.id.repeats, earned.count > 1 {
            return "\(shown.id.detail)\nFirst earned \(date). Earned \(earned.count) times."
        }
        return "\(shown.id.detail)\nEarned \(date)."
    }

    var body: some View {
        ZStack {
            NonnaBackground()
            // A focus reset replaces the whole window, sidebar included, rather than sitting
            // on top of it: when it ends, the app comes straight back with nothing left over.
            if let session = model.activeReset {
                FocusResetSessionView(session: session)
            } else {
            ZStack(alignment: .leading) {
                GeometryReader { proxy in
                ZStack {
                    Group {
                        switch selection {
                        case .focus: FocusView()
                        case .progress: ProgressSectionView {
                            withAnimation(reduceMotion ? nil : NonnaMotion.page) { selection = .focus }
                            if model.status == .idle, !model.isBreathing, model.awaitingNextPhase == nil { model.startFocus() }
                        }
                        case .tasks: TasksView()
                        case .settings: SettingsView()
                        }
                    }
                    .id(selection)
                    .transition(.opacity.combined(with: .scale(scale: 0.995)))
                }
                .environment(\.compactLayout, proxy.size.width < 980)
                .frame(width: proxy.size.width, height: proxy.size.height)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(reduceMotion ? nil : NonnaMotion.page, value: selection)

                // A strip along the left edge: reach it and the sidebar slides in.
                Color.clear
                    .frame(width: 14)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onHover { if $0 { revealSidebar(true) } }
                // A faint handle, so it's findable.
                Capsule()
                    .fill(NonnaTheme.secondaryInk.opacity(0.3))
                    .frame(width: 3, height: 46)
                    .padding(.leading, 5)
                    .opacity(sidebarShown ? 0 : 1)
                    .allowsHitTesting(false)
                HStack(spacing: 0) {
                    Sidebar(selection: $selection)
                        .frame(width: 82)
                        .frame(maxHeight: .infinity)
                        .background(NonnaSurface(shape: Rectangle(), tint: NonnaTheme.sunken).ignoresSafeArea())
                    Divider().overlay(NonnaTheme.line)
                }
                .shadow(color: .black.opacity(sidebarShown ? 0.28 : 0), radius: 18)
                .offset(x: sidebarShown ? 0 : -92)
                .onHover { revealSidebar($0) }
            }
            }
        }
        .foregroundStyle(NonnaTheme.ink)
        .tint(NonnaTheme.terracotta)
        .tracksWindowVisibility()
        .onChange(of: model.focusScreenRequest) { _, _ in
            withAnimation(reduceMotion ? nil : NonnaMotion.page) { selection = .focus }
        }
        .onChange(of: model.settingsScreenRequest) { _, _ in
            withAnimation(reduceMotion ? nil : NonnaMotion.page) { selection = .settings }
        }
        .onChange(of: model.resetScreenRequest) { _, _ in
            model.showsResetSheet = true
        }
        .sheet(isPresented: Bindable(model).showsResetSheet) {
            ResetSheet { model.showsResetSheet = false }
                .environment(model)
        }
        .sheet(isPresented: Bindable(Timelapse.shared).revealing) {
            TimelapseReveal { Timelapse.shared.revealing = false }
                .closesOnClickOutside { Timelapse.shared.revealing = false }
        }
        .onChange(of: Timelapse.shared.goTo) { _, destination in
            guard let destination else { return }
            if destination == .gallery { model.progressTab = 6 }
            withAnimation(reduceMotion ? nil : NonnaMotion.page) {
                selection = destination == .gallery ? .progress : .settings
            }
            Timelapse.shared.goTo = nil
        }
        .onOpenURL { url in
            // pomofocus://pause and friends, from Shortcuts or from a widget button when the
            // app wasn't open, do their job without bringing the window forward.
            if let control = PomofocusControl(url: url) {
                model.perform(control)
                return
            }
            // pomofocus://join/K7QM-4XRP, from a study group's join link.
            if url.host == "join" {
                StudyGroup.shared.openJoinLink(url)
                selection = .focus
            }
            // pomofocus://crew/K7QM-4XRP, from a crew link.
            if url.host == "crew" {
                CrewLink.shared.openJoinLink(url)
                selection = .focus
            }
            // pomofocus://focus, from a click on the desktop widget.
            if url.host == "focus" { selection = .focus }
            // pomofocus://progress, from the Countdowns widget: the dashboard holds the card.
            if url.host == "progress" { model.progressTab = 0; selection = .progress }
            NSApp.activate()
        }
        .sheet(isPresented: Binding(get: { model.needsOnboarding }, set: { _ in })) {
            QuickSetupView { buildPlan in
                if buildPlan { model.progressTab = 2 }
                withAnimation(reduceMotion ? nil : NonnaMotion.page) { selection = buildPlan ? .progress : .focus }
            }
            .environment(model)
        }
        .overlay {
            if !model.needsOnboarding { LaunchGreeting() }
        }
        .overlay {
            if let shown = model.shownAward {
                AwardReveal(design: shown.id.design, title: shown.id.title,
                            detail: awardDetail(shown), colors: shown.id.sparkColors,
                            celebrate: shown.celebrate, locked: model.awards[shown.id] == nil) {
                    withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.closeAward() }
                }
                .id(shown.id)
                .transition(.opacity)
            }
        }
        .overlay {
            if let shown = model.shownRank {
                RankStage(shown: shown) {
                    withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.closeRank() }
                }
                .transition(.opacity)
            }
        }
        .overlay {
            if let pack = model.shownPack {
                PackStage(pack: pack) {
                    withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { model.closePack() }
                }
                .id(pack.id)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            VStack(spacing: 8) {
                if let invite = CrewLink.shared.invite {
                    CrewInviteBanner(invite: invite)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                if let cheer = CrewLink.shared.incomingCheer {
                    CheerToast(cheer: cheer) {
                        withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { CrewLink.shared.dismissCheer() }
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
            }
            .padding(.top, 14)
        }
        .animation(reduceMotion ? nil : NonnaMotion.settle, value: CrewLink.shared.incomingCheer)
        .animation(reduceMotion ? nil : NonnaMotion.settle, value: CrewLink.shared.invite)
        .onChange(of: model.reflectionSession == nil) { _, _ in model.showNextAward() }
        .onChange(of: model.status) { _, _ in model.showNextAward() }
        .background {
            // Esc in Settings goes back to the timer.
            if selection == .settings {
                Button("Back to the timer") {
                    withAnimation(reduceMotion ? nil : NonnaMotion.page) { selection = .focus }
                }
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
        }
        .sheet(isPresented: Bindable(Updater.shared).showsSheet) {
            UpdateSheet()
        }
        .sheet(isPresented: Bindable(model).showsWrapUp) {
            WrapUpSheet { model.showsWrapUp = false }
                .environment(model)
        }
        .sheet(isPresented: Binding(get: { model.weekSheetStart != nil }, set: { if !$0 { model.weekSheetStart = nil } })) {
            if let start = model.weekSheetStart {
                WeekSheet(initialStart: start) { model.weekSheetStart = nil }
                    .environment(model)
                    .closesOnClickOutside { model.weekSheetStart = nil }
            }
        }
        // The year plays full screen, over everything, in its own window.
        .onChange(of: model.yearSheet, initial: true) { _, year in
            if let year { YearTheater.shared.open(year: year, model: model) }
        }
        .sheet(isPresented: Bindable(model).showsMoodCheckIn) {
            MoodCheckInSheet { model.showsMoodCheckIn = false }
                .environment(model)
        }
        .sheet(isPresented: Bindable(Updater.shared).showsWhatsNew) {
            WhatsNewSheet { Updater.shared.showsWhatsNew = false }
        }
        .task {
            Updater.shared.prepareToQuit = { [model] in
                // Close the timelapse first: if quitting stalls, the app exits without
                // the usual quit steps, and an open movie would be left unplayable.
                Timelapse.shared.closeBeforeQuitting()
                return await model.flushForQuit()
            }
            Updater.shared.timerIsRunning = { [model] in model.status != .idle }
            Updater.shared.quietState = { [model] in
                QuietUpdate(isOn: false,
                            timing: model.status != .idle || model.isBreathing || model.awaitingNextPhase != nil || model.reflectionSession != nil,
                            inGroup: StudyGroup.shared.role != .none,
                            inUse: !model.hasLoaded || model.storageError != nil || Timelapse.shared.isRecording,
                            inFront: false,
                            untouched: AppModel.secondsSinceLastInput(),
                            lastFailure: nil)
            }
            // Decide about onboarding vs What's new only once the data has loaded.
            while !model.hasLoaded, model.storageError == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard model.hasLoaded else { return }
            Updater.shared.startSchedule()
            let defaults = UserDefaults.standard
            let current = Updater.shared.currentVersion
            if model.needsOnboarding {
                // A fresh install has nothing "new" to announce, and no past work to bring in.
                defaults.set(current, forKey: WhatsNew.lastSeenKey)
                defaults.set(true, forKey: WorkImport.offeredKey)
            } else if defaults.string(forKey: WhatsNew.lastSeenKey) != current {
                defaults.set(current, forKey: WhatsNew.lastSeenKey)
                // After the welcome greeting and its note have had their moment.
                try? await Task.sleep(for: .seconds(4))
                await waitForTimerToRest()
                Updater.shared.showsWhatsNew = true
                while Updater.shared.showsWhatsNew { try? await Task.sleep(for: .seconds(1)) }
            }
            await offerWorkImport()
        }
        .sheet(isPresented: Binding(get: { !workSuggestions.isEmpty }, set: { if !$0 { workSuggestions = [] } })) {
            WorkImportSheet(suggestions: workSuggestions) { workSuggestions = [] }
                .environment(model)
        }
        // A window shows one sheet at a time, and one asked for while another is up is
        // dropped. The rating waits its turn instead: it appears once the other has closed.
        .sheet(isPresented: Binding(
            get: { model.reflectionSession != nil && !otherSheetShowing },
            set: { if !$0 { model.reflectionSession = nil } }
        )) {
            if let session = model.reflectionSession {
                ReflectionView(session: session)
                    .environment(model)
            }
        }
        .alert("Local storage", isPresented: Binding(
            get: { model.storageError != nil },
            set: { if !$0 { model.storageError = nil } }
        )) {
            Button("OK") { model.storageError = nil }
        } message: {
            Text(model.storageError ?? "Unknown error")
        }
    }
}

extension RootView {
    /// Holds off while a block runs, so nothing pops up over the timer, e.g. right after
    /// updating in the middle of a pomodoro.
    private func waitForTimerToRest() async {
        while model.status != .idle || model.isBreathing {
            try? await Task.sleep(for: .seconds(1))
        }
    }

    /// Once, after updating: offer to turn what's already been timed into tasks.
    private func offerWorkImport() async {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: WorkImport.offeredKey) else { return }
        let found = WorkImport.suggestions(sessions: model.sessions, lists: model.tasks, todos: model.todos)
        guard !found.isEmpty else {
            defaults.set(true, forKey: WorkImport.offeredKey)
            return
        }
        try? await Task.sleep(for: .seconds(1))
        await waitForTimerToRest()
        defaults.set(true, forKey: WorkImport.offeredKey)
        workSuggestions = found
    }
}

private struct Sidebar: View {
    @Binding var selection: AppSection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionMotion
    /// The user's order for the top icons, by raw value. Settings always sits at the bottom.
    @AppStorage("sidebarOrder") private var storedOrder = ""
    @State private var dragging: AppSection?

    /// Focus is the home tile at the top and Settings sits at the bottom; the rest can move.
    private static let defaultOrder = AppSection.allCases.filter { $0 != .settings && $0 != .focus }

    private var order: [AppSection] {
        let saved = storedOrder.split(separator: ",").compactMap { AppSection(rawValue: String($0)) }.filter { Self.defaultOrder.contains($0) }
        // Keep anything new or missing at the end, in its usual place.
        return saved + Self.defaultOrder.filter { !saved.contains($0) }
    }

    var body: some View {
        VStack(spacing: 10) {
            // The timer is home, so it sits where an app's logo would.
            Button {
                dragging = nil
                withAnimation(reduceMotion ? nil : NonnaMotion.selection) { selection = .focus }
            } label: {
                Image(systemName: AppSection.focus.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(selection == .focus ? NonnaTheme.onAccent : NonnaTheme.cream)
                    .frame(width: 40, height: 40)
                    .background(selection == .focus ? NonnaTheme.terracotta : NonnaTheme.ink,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(.white.opacity(0.22), lineWidth: 0.8)
                    }
                    .shadow(color: selection == .focus ? NonnaTheme.terracotta.opacity(0.35) : .clear, radius: 8)
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .help("Focus")
            .accessibilityLabel("Focus")
            .padding(.bottom, 21)

            ForEach(order) { item in
                button(for: item)
                    .opacity(dragging == item ? 0.4 : 1)
                    .onDrag {
                        dragging = item
                        return NSItemProvider(object: item.rawValue as NSString)
                    }
                    .onDrop(of: [.text], delegate: SidebarDropDelegate(item: item, dragging: $dragging, move: move))
                    .contextMenu {
                        Button("Move up") { shift(item, by: -1) }
                            .disabled(order.first == item)
                        Button("Move down") { shift(item, by: 1) }
                            .disabled(order.last == item)
                        Divider()
                        Button("Reset order") { storedOrder = "" }
                    }
            }

            Spacer()

            button(for: .settings)
                // A red dot when an update is waiting.
                .overlay(alignment: .topTrailing) {
                    if Updater.shared.available != nil {
                        Circle()
                            .fill(Color(red: 0.95, green: 0.26, blue: 0.24))
                            .frame(width: 9, height: 9)
                            .overlay { Circle().stroke(NonnaTheme.sunken, lineWidth: 2) }
                            .offset(x: 1, y: -1)
                            .transition(.scale.combined(with: .opacity))
                            .help("An update is ready")
                    }
                }
        }
        .padding(.top, 24)
        .padding(.horizontal, 15)
        .padding(.bottom, 18)
        // The column's surface (solid, or glass) is drawn by RootView behind the whole sidebar.
        // A drop anywhere else in the sidebar just ends the drag.
        .onDrop(of: [.text], isTargeted: nil) { _ in
            dragging = nil
            return true
        }
    }

    private func button(for item: AppSection) -> some View {
        Button {
            dragging = nil
            withAnimation(reduceMotion ? nil : NonnaMotion.selection) { selection = item }
        } label: {
            ZStack(alignment: .leading) {
                if selection == item {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(NonnaTheme.raisedPaper)
                        .frame(width: 40, height: 40)
                        .matchedGeometryEffect(id: "sidebar-surface", in: selectionMotion)
                    Capsule()
                        .fill(NonnaTheme.terracotta)
                        .frame(width: 2, height: 18)
                        .offset(x: -11)
                        .matchedGeometryEffect(id: "sidebar-indicator", in: selectionMotion)
                }
                Image(systemName: item.icon)
                    .font(.system(size: 15, weight: selection == item ? .semibold : .regular))
                    .frame(width: 40, height: 40)
            }
            .frame(width: 40, height: 40)
            .foregroundStyle(selection == item ? NonnaTheme.ink : NonnaTheme.secondaryInk)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(SidebarButtonStyle(isSelected: selection == item))
        .help(item == .settings ? "Settings" : "\(item.rawValue), drag to reorder")
        .accessibilityLabel(item.rawValue)
    }

    private func move(_ item: AppSection, to target: AppSection) {
        var items = order
        guard item != target, let from = items.firstIndex(of: item), let to = items.firstIndex(of: target) else { return }
        items.remove(at: from)
        items.insert(item, at: to)
        withAnimation(reduceMotion ? nil : NonnaMotion.selection) {
            storedOrder = items.map(\.rawValue).joined(separator: ",")
        }
    }

    private func shift(_ item: AppSection, by offset: Int) {
        let items = order
        guard let index = items.firstIndex(of: item), items.indices.contains(index + offset) else { return }
        move(item, to: items[index + offset])
    }
}

/// Reorders the sidebar live as an icon is dragged over another.
private struct SidebarDropDelegate: DropDelegate {
    let item: AppSection
    @Binding var dragging: AppSection?
    let move: (AppSection, AppSection) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != item else { return }
        move(dragging, item)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragging = nil
        return true
    }
}

private struct SidebarButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        SidebarButtonBody(configuration: configuration, isSelected: isSelected)
    }
}

private struct SidebarButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : (isHovering ? 1.06 : 1))
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovering && !isSelected ? NonnaTheme.raisedPaper.opacity(0.62) : .clear)
            }
            .animation(reduceMotion ? nil : NonnaMotion.quick, value: configuration.isPressed)
            .animation(reduceMotion ? nil : NonnaMotion.quick, value: isHovering)
            .onHover { isHovering = $0 }
    }
}
