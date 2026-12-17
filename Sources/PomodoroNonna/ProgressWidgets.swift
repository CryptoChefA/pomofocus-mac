import AppKit
import SwiftUI

// Progress as a board of widgets, like the ones on the Mac desktop: pick what to show, drag
// them into any order, make each small, medium, large or extra large, and keep several
// dashboards. Widgets pack together on a four-column grid, filling gaps the way macOS does.

// MARK: - Model

enum WidgetSize: String, Codable, CaseIterable, Identifiable {
    case small, medium, large, extraLarge

    var id: String { rawValue }
    var columns: Int { switch self { case .small: 1; case .medium, .large: 2; case .extraLarge: 4 } }
    var rows: Int { switch self { case .small, .medium: 1; case .large, .extraLarge: 2 } }

    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLarge: "Extra large"
        }
    }

    var short: String {
        switch self {
        case .small: "S"
        case .medium: "M"
        case .large: "L"
        case .extraLarge: "XL"
        }
    }
}

enum StatWidget: String, Codable, CaseIterable, Identifiable {
    case summary
    case today, thisWeek, plan, focusScore, mood, peakHours, streak
    case focusTotal, completed, daysUsed, breakTime, breakOvertime
    case dailyFocus, hoursByWeek, timeByList, consistency
    case weekRecap, yearRecap
    case trends, rhythm, quality, breaks
    case averages, records
    case countdowns, rank

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .thisWeek: "This week"
        case .plan: "Your plan"
        case .focusScore: "Focus score"
        case .mood: "Mood"
        case .summary: "Summary"
        case .peakHours: "Peak hours"
        case .streak: "Streak"
        case .focusTotal: "Focus time"
        case .completed: "Completed sessions"
        case .daysUsed: "Days used"
        case .breakTime: "Break time"
        case .breakOvertime: "Break overtime"
        case .dailyFocus: "Daily focus"
        case .hoursByWeek: "Hours by week"
        case .timeByList: "Time by list"
        case .consistency: "Consistency"
        case .weekRecap: "Your week"
        case .yearRecap: "Your year"
        case .trends: "Focus over time"
        case .rhythm: "Time of day"
        case .quality: "Ratings"
        case .breaks: "Breaks and overtime"
        case .averages: "Averages"
        case .records: "Records"
        case .countdowns: "Countdowns"
        case .rank: "Rank"
        }
    }

    var detail: String {
        switch self {
        case .today: "Focus today against your goal"
        case .thisWeek: "This week against last week"
        case .plan: "Your block length and level"
        case .focusScore: "Today's score out of 100"
        case .mood: "Today's check-in and recent days"
        case .summary: "Your focus in plain words"
        case .peakHours: "When you focus best"
        case .streak: "Days in a row"
        case .focusTotal: "All your focus time"
        case .completed: "Blocks run to the bell"
        case .daysUsed: "Days with any focus"
        case .breakTime: "Time on breaks"
        case .breakOvertime: "Breaks that ran long"
        case .dailyFocus: "The last 14 days"
        case .hoursByWeek: "The last 12 weeks"
        case .timeByList: "Focus by list"
        case .consistency: "A square for each day"
        case .weekRecap: "Last week's recap"
        case .yearRecap: "Your year so far"
        case .trends: "The last month, day by day"
        case .rhythm: "Your hours and weekdays"
        case .quality: "How your blocks felt"
        case .breaks: "Skipped and long breaks"
        case .averages: "Your typical day and block"
        case .records: "Your personal bests"
        case .countdowns: "Days left to your dates"
        case .rank: "Your rank this season"
        }
    }

    /// What the widget tells you and what to do with it, for the widget panel.
    var purpose: String {
        switch self {
        case .today: "Today's focus against your daily goal. Use it to decide whether one more block is worth it."
        case .thisWeek: "This week's focus against the same point last week. If you're behind, protect time in the days left."
        case .plan: "Your block length and level. It goes up as you finish blocks and steps back after rough ones."
        case .focusScore: "One number out of 100 for how today's blocks went. Green from 70, red under 50."
        case .mood: "Today's check-in and your last few days. Look for days when mood and focus drop together."
        case .summary: "Your last few weeks in a few sentences, with your best time to study and one thing to try."
        case .peakHours: "The hours you finish the most blocks and rate them highest. Put your hardest work there."
        case .streak: "Days in a row with some focus. Click it to see your rhythm over 7, 30 or 90 days."
        case .focusTotal: "All your focus time, including time past the bell. Click it for the last 7, 30 or 90 days."
        case .completed: "Blocks you ran to the bell. Lots ended early can mean your blocks are too long."
        case .daysUsed: "Days with any focus. Click it to see which days over the last 7, 30 or 90."
        case .breakTime: "Time spent on breaks. Compare it with your focus time to check you're resting."
        case .breakOvertime: "Time breaks ran past their bell. If it keeps growing, breaks are hard to come back from."
        case .dailyFocus: "Your focus for each of the last 14 days. Shows the days you skip and the days that work."
        case .hoursByWeek: "Focus hours for each of the last 12 weeks, with your average. Shows whether you're building up or slipping."
        case .timeByList: "Where your focus went, by list. Check it matches what matters this week."
        case .consistency: "A square for each day, shaded by how much you focused. Gaps show where the habit breaks."
        case .weekRecap: "Last week's focus, best day and time, top list and mood, with one suggestion for this week."
        case .yearRecap: "Your year so far as a few cards: hours, biggest month, rhythm and streaks."
        case .trends: "Your focus each day for the last month. Shows whether you're improving."
        case .rhythm: "The hours and weekdays you focus most. Plan blocks for those times."
        case .quality: "How many blocks you finished over the last month, how long you paused, and how you rated your focus if you do."
        case .breaks: "Breaks you skipped and breaks that ran long over the last month."
        case .averages: "Your typical focus day, block, rating and break. The large size puts the last 30 days next to all time, so you can see which way you're going."
        case .records: "Your best day, best week, longest block and most blocks in a day. Something to beat."
        case .countdowns: "Exams, deadlines and trips, soonest first, with when each is due. Click one to change or remove it."
        case .rank: "Your rank this season and the points to the next one. Click it for the full view."
        }
    }

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .thisWeek: "calendar"
        case .plan: "figure.stairs"
        case .focusScore: "gauge.with.dots.needle.67percent"
        case .mood: "heart.text.square"
        case .summary: "text.alignleft"
        case .peakHours: "clock"
        case .streak: "flame.fill"
        case .focusTotal: "hourglass"
        case .completed: "checkmark.seal.fill"
        case .daysUsed: "calendar.badge.checkmark"
        case .breakTime: "cup.and.saucer.fill"
        case .breakOvertime: "clock.badge.exclamationmark"
        case .dailyFocus: "chart.bar"
        case .hoursByWeek: "chart.bar.xaxis"
        case .timeByList: "list.bullet.rectangle"
        case .consistency: "square.grid.3x3.fill"
        case .weekRecap: "calendar.day.timeline.left"
        case .yearRecap: "rectangle.stack"
        case .trends: "chart.xyaxis.line"
        case .rhythm: "clock.arrow.2.circlepath"
        case .quality: "star.leadinghalf.filled"
        case .breaks: "cup.and.heat.waves"
        case .averages: "divide"
        case .records: "trophy.fill"
        case .countdowns: "calendar.badge.clock"
        case .rank: "shield.lefthalf.filled"
        }
    }

    var sizes: [WidgetSize] {
        switch self {
        case .today, .thisWeek, .plan, .streak, .focusTotal, .completed, .daysUsed, .breakTime, .breakOvertime:
            [.small, .medium]
        case .focusScore: [.small, .medium, .extraLarge]
        case .mood: [.small, .medium, .extraLarge]
        case .summary: [.large, .extraLarge]
        case .peakHours: [.medium, .extraLarge]
        case .dailyFocus, .hoursByWeek: [.medium, .large, .extraLarge]
        case .timeByList: [.medium, .large]
        case .consistency: [.large, .extraLarge]
        case .weekRecap, .yearRecap: [.small, .medium]
        case .trends, .rhythm: [.large, .extraLarge]
        case .quality, .breaks: [.large, .extraLarge]
        case .averages: [.medium, .large]
        case .records: [.medium]
        case .countdowns: [.small, .medium, .large]
        case .rank: [.small, .medium]
        }
    }

    /// Shown as the full card from elsewhere in the app, which can be taller than its size.
    func isFullCard(at size: WidgetSize) -> Bool {
        switch self {
        case .dailyFocus, .hoursByWeek, .timeByList: size != .medium
        case .summary, .consistency, .trends, .rhythm, .quality, .breaks: true
        case .focusScore, .mood, .peakHours: size == .extraLarge
        default: false
        }
    }

    var metric: DashboardMetric? {
        switch self {
        case .focusTotal: .focus
        case .completed: .completed
        case .daysUsed: .daysUsed
        case .breakTime: .breakTime
        case .breakOvertime: .breakOvertime
        case .streak: .rhythm
        default: nil
        }
    }
}

struct PlacedWidget: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: StatWidget
    var size: WidgetSize
}

struct StatDashboard: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var widgets: [PlacedWidget]

    static var defaults: [StatDashboard] {
        [
            StatDashboard(name: "Overview", widgets: [
                .init(kind: .summary, size: .extraLarge),
                .init(kind: .rank, size: .medium), .init(kind: .countdowns, size: .medium),
                .init(kind: .thisWeek, size: .medium), .init(kind: .plan, size: .medium),
                .init(kind: .today, size: .small), .init(kind: .streak, size: .small),
                .init(kind: .mood, size: .medium),
                .init(kind: .peakHours, size: .extraLarge),
                .init(kind: .weekRecap, size: .medium), .init(kind: .yearRecap, size: .medium),
            ]),
            StatDashboard(name: "In depth", widgets: [
                .init(kind: .focusScore, size: .medium),
                .init(kind: .focusTotal, size: .small), .init(kind: .completed, size: .small),
                .init(kind: .daysUsed, size: .small), .init(kind: .streak, size: .small),
                .init(kind: .breakTime, size: .small), .init(kind: .breakOvertime, size: .small),
                .init(kind: .timeByList, size: .medium),
                .init(kind: .dailyFocus, size: .extraLarge),
                .init(kind: .hoursByWeek, size: .large), .init(kind: .consistency, size: .large),
                .init(kind: .trends, size: .extraLarge),
                .init(kind: .rhythm, size: .extraLarge),
                .init(kind: .quality, size: .large), .init(kind: .breaks, size: .large),
            ]),
            everything,
        ]
    }

    /// Every widget, laid out top to bottom: today, totals, averages and bests, then the
    /// charts from recent days out to the whole year.
    static var everything: StatDashboard {
        StatDashboard(name: "Everything", widgets: [
            .init(kind: .summary, size: .extraLarge),
            .init(kind: .rank, size: .medium), .init(kind: .countdowns, size: .medium),
            .init(kind: .today, size: .small), .init(kind: .thisWeek, size: .medium), .init(kind: .focusScore, size: .small),
            .init(kind: .focusTotal, size: .small), .init(kind: .completed, size: .small),
            .init(kind: .daysUsed, size: .small), .init(kind: .streak, size: .small),
            .init(kind: .averages, size: .large), .init(kind: .records, size: .medium),
            .init(kind: .breakTime, size: .small), .init(kind: .breakOvertime, size: .small),
            .init(kind: .plan, size: .medium), .init(kind: .mood, size: .medium),
            .init(kind: .timeByList, size: .large),
            .init(kind: .weekRecap, size: .medium), .init(kind: .yearRecap, size: .medium),
            .init(kind: .dailyFocus, size: .extraLarge),
            .init(kind: .hoursByWeek, size: .large), .init(kind: .consistency, size: .large),
            .init(kind: .trends, size: .extraLarge),
            .init(kind: .peakHours, size: .extraLarge),
            .init(kind: .rhythm, size: .extraLarge),
            .init(kind: .quality, size: .large), .init(kind: .breaks, size: .large),
        ])
    }
}

/// Dashboards are saved on this Mac as JSON in the app's preferences.
@MainActor
@Observable
final class DashboardStore {
    static let shared = DashboardStore()
    private static let key = "progressDashboards"
    private static let selectedKey = "progressDashboardSelected"
    private static let addedKey = "progressDashboardsAdded"

    var dashboards: [StatDashboard] { didSet { save() } }
    var selectedID: UUID { didSet { UserDefaults.standard.set(selectedID.uuidString, forKey: Self.selectedKey) } }

    private init() {
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([StatDashboard].self, from: $0) }
        var list = (saved?.isEmpty == false ? saved : nil) ?? StatDashboard.defaults
        // A size a widget no longer comes in moves to the closest one it does.
        for d in list.indices {
            for w in list[d].widgets.indices {
                let widget = list[d].widgets[w]
                guard !widget.kind.sizes.contains(widget.size) else { continue }
                list[d].widgets[w].size = widget.kind.sizes.min {
                    abs($0.columns - widget.size.columns) + abs($0.rows - widget.size.rows)
                        < abs($1.columns - widget.size.columns) + abs($1.rows - widget.size.rows)
                } ?? widget.kind.sizes[0]
            }
        }
        // Dashboards added in an update show up once for people who already have their own.
        var added = Set(UserDefaults.standard.stringArray(forKey: Self.addedKey) ?? [])
        if saved != nil, !added.contains("everything") {
            if !list.contains(where: { $0.name == StatDashboard.everything.name }) { list.append(StatDashboard.everything) }
        }
        // Countdowns arrived in 0.25: put the card at the top of the first dashboard, once.
        if saved != nil, !added.contains("countdowns"), !list.isEmpty,
           !list.contains(where: { $0.widgets.contains { $0.kind == .countdowns } }) {
            list[0].widgets.insert(PlacedWidget(kind: .countdowns, size: .medium), at: 0)
        }
        // Ranks arrived in 0.28, the same way.
        if saved != nil, !added.contains("rank"), !list.isEmpty,
           !list.contains(where: { $0.widgets.contains { $0.kind == .rank } }) {
            list[0].widgets.insert(PlacedWidget(kind: .rank, size: .medium), at: 0)
        }
        let stored = UserDefaults.standard.string(forKey: Self.selectedKey).flatMap(UUID.init)
        // The summary arrived in 0.29. It goes on top of the dashboard you were last on.
        if saved != nil, !added.contains("summary"), !list.isEmpty,
           !list.contains(where: { $0.widgets.contains { $0.kind == .summary } }) {
            list[list.firstIndex { $0.id == stored } ?? 0].widgets.insert(PlacedWidget(kind: .summary, size: .extraLarge), at: 0)
        }
        dashboards = list
        selectedID = list.contains { $0.id == stored } ? stored! : list[0].id
        // The defaults get new ids each time they're made, so keep the first set.
        if saved != list { save() }
        // Marked after the save, so a dashboard is never marked added without being kept.
        added.insert("everything")
        added.insert("countdowns")
        added.insert("rank")
        added.insert("summary")
        UserDefaults.standard.set(Array(added), forKey: Self.addedKey)
    }

    var selectedIndex: Int { dashboards.firstIndex { $0.id == selectedID } ?? 0 }

    private func save() {
        if let data = try? JSONEncoder().encode(dashboards) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    func add(named name: String) {
        let dashboard = StatDashboard(name: name, widgets: [])
        dashboards.append(dashboard)
        selectedID = dashboard.id
    }

    func addEverything() {
        var dashboard = StatDashboard.everything
        let names = Set(dashboards.map(\.name))
        var number = 2
        while names.contains(dashboard.name) { dashboard.name = "Everything \(number)"; number += 1 }
        dashboards.append(dashboard)
        selectedID = dashboard.id
    }

    func deleteSelected() {
        guard dashboards.count > 1 else { return }
        let index = selectedIndex
        dashboards.remove(at: index)
        selectedID = dashboards[max(0, index - 1)].id
    }

    func resetSelected() {
        let index = selectedIndex
        let name = dashboards[index].name
        if let match = StatDashboard.defaults.first(where: { $0.name == name }) {
            dashboards[index].widgets = match.widgets
        } else {
            dashboards[index].widgets = []
        }
    }
}

// MARK: - Board

struct DashboardBoard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var store = DashboardStore.shared
    @State private var editing = false
    @State private var showsGallery = false
    @State private var width: CGFloat = 800
    @State private var dragging: UUID?
    @State private var dragOrigin: CGPoint = .zero
    @State private var dragOffset: CGSize = .zero
    @State private var lastSwap: UUID?
    /// Where the pointer was at the last swap. The next one waits until it has moved on.
    @State private var lastSwapPoint: CGPoint?
    /// The widget whose corner is being dragged, and the size under the pointer.
    @State private var resizing: UUID?
    @State private var resizeSize: CGSize = .zero
    @State private var resizeFromLeading = false
    /// The size the corner drag would snap to now, so a change can be felt on the trackpad.
    @State private var resizeSnap: WidgetSize?
    /// The widget under the pointer while editing; its size picker shows.
    @State private var hovered: UUID?
    /// A widget from the strip is being dragged over the board.
    @State private var dropTargeted = false
    @State private var selectedMetric: DashboardMetric?
    @State private var renaming = false
    @State private var newName = ""
    /// Height a full chart card needs at its width, in steps, measured so it grows instead of clipping.
    @State private var neededRows: [UUID: Int] = [:]

    static let gap: CGFloat = 14
    static let rowHeight: CGFloat = 168
    /// The board is laid out in twelfths of a row, so a tall card takes only the room it needs.
    static let steps = 12
    private static var stepHeight: CGFloat { (rowHeight + gap) / CGFloat(steps) }

    /// Four columns when there's room, two in a half-screen window, one when very narrow.
    /// The order of the widgets stays the same; they reflow to fit.
    static func columns(for width: CGFloat) -> Int {
        width >= 720 ? 4 : width >= 360 ? 2 : 1
    }

    private var columns: Int { Self.columns(for: width) }

    private var unitWidth: CGFloat { max(80, (width - Self.gap * CGFloat(columns - 1)) / CGFloat(columns)) }

    /// The space around the board. In a narrow window the widget panel sits over the board
    /// instead of taking room from it, and the margins get smaller.
    @State private var areaWidth: CGFloat = 1200
    private var isNarrow: Bool { areaWidth < 1000 }

    private var widgets: [PlacedWidget] { store.dashboards[store.selectedIndex].widgets }

    private func setWidgets(_ update: (inout [PlacedWidget]) -> Void) {
        update(&store.dashboards[store.selectedIndex].widgets)
    }

    private func frame(_ slot: GridSlot) -> CGRect {
        CGRect(x: CGFloat(slot.column) * (unitWidth + Self.gap),
               y: CGFloat(slot.row) * Self.stepHeight,
               width: CGFloat(slot.columns) * unitWidth + CGFloat(slot.columns - 1) * Self.gap,
               height: CGFloat(slot.rows) * Self.stepHeight - Self.gap)
    }

    private var motion: Animation? { reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.15) }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    board
                }
                .padding(.horizontal, areaWidth < 820 ? 22 : 44)
                .padding(.vertical, 26)
                .frame(maxWidth: 940)
                .frame(maxWidth: .infinity)
            }
            .overlay(alignment: .trailing) {
                if showsGallery, isNarrow { panel.shadow(color: .black.opacity(0.35), radius: 24, x: -6) }
            }
            if showsGallery, !isNarrow { panel }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { areaWidth = $0 }
        .sheet(item: $selectedMetric) { metric in
            MetricDeepDiveView(metric: metric, sessions: model.sessions, breaks: model.breakSessions,
                               tasks: model.data.tasks, dailyGoalMinutes: model.settings.dailyGoalMinutes)
                .closesOnClickOutside { selectedMetric = nil }
        }
    }

    private var panel: some View {
        WidgetPanel(onDashboard: Set(widgets.map(\.kind)), onAdd: add) {
            withAnimation(motion) { showsGallery = false }
        }
        .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(store.dashboards) { dashboard in
                    Button {
                        withAnimation(motion) { store.selectedID = dashboard.id }
                    } label: {
                        if dashboard.id == store.selectedID {
                            Label(dashboard.name, systemImage: "checkmark")
                        } else {
                            Text(dashboard.name)
                        }
                    }
                }
                Divider()
                Button("New dashboard") {
                    store.add(named: "Dashboard \(store.dashboards.count + 1)")
                    withAnimation(motion) { editing = true; showsGallery = true }
                }
                Button("New dashboard with every widget") {
                    withAnimation(motion) { store.addEverything() }
                }
                Button("Rename…") { newName = store.dashboards[store.selectedIndex].name; renaming = true }
                Button("Reset to default") { withAnimation(motion) { store.resetSelected() } }
                Button("Delete dashboard", role: .destructive) { withAnimation(motion) { store.deleteSelected() } }
                    .disabled(store.dashboards.count < 2)
            } label: {
                HStack(spacing: 6) {
                    Text(store.dashboards[store.selectedIndex].name)
                        .font(.system(size: 26, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .popover(isPresented: $renaming) {
                HStack {
                    TextField("Name", text: $newName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                        .onSubmit(rename)
                    Button("Rename", action: rename)
                        .keyboardShortcut(.defaultAction)
                }
                .padding(12)
            }

            Spacer()

            if !editing, Timelapse.shared.hasBeenUsed { TimelapseStatusLink() }
            if editing, !showsGallery {
                Button {
                    withAnimation(motion) { showsGallery = true }
                } label: {
                    Label("Add widgets", systemImage: "plus")
                }
                .buttonStyle(NonnaButtonStyle(prominent: false))
            }
            Button(editing ? "Done" : "Edit widgets") {
                withAnimation(motion) {
                    editing.toggle()
                    showsGallery = editing
                }
            }
            .buttonStyle(NonnaButtonStyle(prominent: editing))
        }
    }

    private func rename() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { store.dashboards[store.selectedIndex].name = name }
        renaming = false
    }

    // MARK: Grid

    private func pack(_ widgets: [PlacedWidget], measured: [UUID: Int]) -> [UUID: GridSlot] {
        WidgetPacking.pack(widgets.map {
            WidgetPacking.Item(id: $0.id, columns: $0.size.columns, rows: measured[$0.id] ?? $0.size.rows * Self.steps)
        }, columns: columns, steps: Self.steps)
    }

    private var board: some View {
        // A measured height only applies to the full chart sizes; at a smaller size the old
        // measurement would keep the box tall.
        let measured = neededRows.filter { id, _ in
            widgets.first { $0.id == id }.map { $0.kind.isFullCard(at: $0.size) } ?? false
        }
        let slots = pack(widgets, measured: measured)
        let rows = slots.values.map { $0.row + $0.rows }.max() ?? 0
        let height = rows == 0 ? 0 : CGFloat(rows) * Self.stepHeight - Self.gap
        // The board takes the width it's given and the widgets are drawn over it. Sized by
        // the widgets instead, it could never get narrower than they already were, so a
        // smaller window cut it off rather than reflowing it.
        return Color.clear
            .frame(height: max(height, widgets.isEmpty ? 180 : 0))
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .overlay(alignment: .topLeading) { tiles(slots: slots, measured: measured) }
            .overlay {
                if dropTargeted {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(NonnaTheme.terracotta.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
                        .padding(-6)
                        .allowsHitTesting(false)
                }
            }
            .dropDestination(for: String.self) { items, location in
                drop(items, at: location, slots: slots)
            } isTargeted: { dropTargeted = $0 }
            .coordinateSpace(.named("board"))
    }

    private func tiles(slots: [UUID: GridSlot], measured: [UUID: Int]) -> some View {
        ZStack(alignment: .topLeading) {
            if widgets.isEmpty {
                emptyBoard
            }
            ForEach(widgets) { widget in
                if let slot = slots[widget.id] {
                    let rect = frame(slot)
                    let isDragged = dragging == widget.id
                    tile(widget, rect: rect)
                        .frame(width: rect.width, height: rect.height)
                        .scaleEffect(isDragged ? 1.03 : 1)
                        .shadow(color: .black.opacity(isDragged ? 0.3 : 0), radius: 20, y: 8)
                        .offset(x: isDragged ? dragOrigin.x + dragOffset.width : rect.minX,
                                y: isDragged ? dragOrigin.y + dragOffset.height : rect.minY)
                        .zIndex(isDragged ? 1 : 0)
                        // Ahead of the buttons inside a widget, so moving the pointer picks the
                        // widget up straight away; a click without moving still reaches them.
                        // Only while editing: otherwise a click that slips moves your dashboard.
                        .highPriorityGesture(dragGesture(widget, rect: rect, slots: slots), including: editing ? .all : .subviews)
                    if resizing == widget.id {
                        resizePreview(widget, rect: rect, measured: measured)
                            .zIndex(2)
                    }
                    // Beside the tile rather than inside it, so the tile's move gesture
                    // doesn't take the drag.
                    if editing, widget.kind.sizes.count > 1, !isDragged {
                        ForEach([false, true], id: \.self) { leading in
                            resizeHandle(widget, rect: rect, leading: leading)
                                .onHover { if $0 { hovered = widget.id } }
                                .offset(x: leading ? rect.minX : rect.maxX - ResizeCorner.side,
                                        y: rect.maxY - ResizeCorner.side)
                                .zIndex(3)
                                .transition(.opacity)
                        }
                    }
                }
            }
        }
        .frame(width: width, alignment: .topLeading)
    }

    private var emptyBoard: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(NonnaTheme.secondaryInk)
            Text("No widgets yet")
                .font(.system(size: 15, weight: .semibold))
            Text("Drag a widget here from the panel, or click one to add it.")
                .font(.system(size: 12))
                .foregroundStyle(NonnaTheme.secondaryInk)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(NonnaTheme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
        }
    }

    @ViewBuilder
    private func content(_ widget: PlacedWidget, rect: CGRect) -> some View {
        let view = StatWidgetView(kind: widget.kind, size: widget.size, onMetric: { selectedMetric = $0 })
        if widget.kind.isFullCard(at: widget.size) {
            view
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: rect.width)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    // At least one widget row, so a short chart still lines up with its neighbours.
                    let rows = max(Self.steps, Int(((height + Self.gap) / Self.stepHeight).rounded(.up)))
                    if neededRows[widget.id] != rows { neededRows[widget.id] = rows }
                }
        } else {
            view
        }
    }

    private func tile(_ widget: PlacedWidget, rect: CGRect) -> some View {
        content(widget, rect: rect)
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background {
                NonnaSurface(shape: RoundedRectangle(cornerRadius: 16, style: .continuous), tint: NonnaTheme.paper,
                             opacity: 0.94, shadowRadius: 14)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(editing ? NonnaTheme.terracotta.opacity(0.45) : NonnaTheme.line.opacity(0.78), lineWidth: 0.8)
            }
            .overlay(alignment: .topLeading) {
                if editing {
                    Button { remove(widget) } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 20, height: 20)
                            .background(Color.black.opacity(0.65), in: Circle())
                            .overlay { Circle().stroke(.white.opacity(0.35), lineWidth: 0.8) }
                    }
                    .buttonStyle(.plain)
                    .offset(x: -7, y: -7)
                    .help("Remove widget")
                    .transition(.scale.combined(with: .opacity))
                }
            }
            // Only on the widget under the pointer, so it doesn't cover the titles of the rest.
            .overlay(alignment: .topTrailing) {
                if editing, widget.kind.sizes.count > 1, hovered == widget.id || resizing == widget.id {
                    sizePicker(widget)
                        .padding([.top, .trailing], 8)
                        .transition(.opacity)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onHover { inside in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                    if inside { hovered = widget.id } else if hovered == widget.id { hovered = nil }
                }
            }
            .accessibilityActions {
                if editing {
                    ForEach(widget.kind.sizes.filter { $0 != widget.size }) { size in
                        Button("Make \(size.title.lowercased())") { resize(widget, to: size) }
                    }
                    Button("Remove widget") { remove(widget) }
                }
            }
            .contextMenu {
                ForEach(widget.kind.sizes) { size in
                    Button {
                        resize(widget, to: size)
                    } label: {
                        if size == widget.size { Label(size.title, systemImage: "checkmark") } else { Text(size.title) }
                    }
                }
                Divider()
                Button("Remove widget", role: .destructive) { remove(widget) }
                Button(editing ? "Done editing" : "Edit widgets") {
                    withAnimation(motion) { editing.toggle(); showsGallery = false }
                }
            }
    }

    /// While editing: the sizes this widget comes in, on the widget itself.
    private func sizePicker(_ widget: PlacedWidget) -> some View {
        HStack(spacing: 2) {
            ForEach(widget.kind.sizes) { size in
                let current = size == widget.size
                Button { resize(widget, to: size) } label: {
                    Text(size.short)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(current ? NonnaTheme.onAccent : NonnaTheme.ink)
                        .frame(minWidth: 24)
                        .frame(height: 20)
                        .background(current ? NonnaTheme.terracotta : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(size.title)
                .accessibilityLabel(size.title)
                .accessibilityAddTraits(current ? .isSelected : [])
            }
        }
        .padding(3)
        .background(NonnaTheme.raisedPaper, in: Capsule())
        .overlay { Capsule().stroke(NonnaTheme.line, lineWidth: 0.7) }
        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
    }

    /// The grips on the bottom corners while editing. Dragging one shows the size the
    /// widget will snap to and where it will go, and letting go sets it.
    private func resizeHandle(_ widget: PlacedWidget, rect: CGRect, leading: Bool) -> some View {
        ResizeCorner(leading: leading, active: resizing == widget.id && resizeFromLeading == leading)
            .help("Drag to resize")
            .accessibilityHidden(true)
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named("board"))
                    .onChanged { value in
                        var still = Transaction()
                        still.disablesAnimations = true
                        withTransaction(still) {
                            resizing = widget.id
                            resizeFromLeading = leading
                            let grow = leading ? -value.translation.width : value.translation.width
                            resizeSize = CGSize(
                                width: min(max(rect.width + grow, unitWidth * 0.6), width),
                                height: max(rect.height + value.translation.height, Self.rowHeight * 0.6))
                        }
                        let snap = nearestSize(widget, to: resizeSize)
                        if snap != resizeSnap {
                            if resizeSnap != nil {
                                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                            }
                            resizeSnap = snap
                        }
                    }
                    .onEnded { _ in
                        let size = nearestSize(widget, to: resizeSize)
                        resizing = nil
                        resizeSnap = nil
                        if size != widget.size { resize(widget, to: size) }
                    }
            )
    }

    /// While a corner is dragged: a dashed outline at the pointer, and the size it snaps to.
    private func resizePreview(_ widget: PlacedWidget, rect: CGRect, measured: [UUID: Int]) -> some View {
        let size = nearestSize(widget, to: resizeSize)
        // Where the widget lands at that size: it moves down when it no longer fits in its row.
        var trial = widgets
        if let index = trial.firstIndex(where: { $0.id == widget.id }) { trial[index].size = size }
        var rows = measured
        rows[widget.id] = nil
        let snapped = pack(trial, measured: rows)[widget.id].map(frame) ?? rect
        let free = CGRect(x: resizeFromLeading ? rect.maxX - resizeSize.width : rect.minX, y: rect.minY,
                          width: resizeSize.width, height: resizeSize.height)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return ZStack(alignment: .topLeading) {
            shape
                .fill(NonnaTheme.terracotta.opacity(0.1))
                .overlay { shape.strokeBorder(NonnaTheme.terracotta, lineWidth: 1.6) }
                .overlay {
                    Text(size.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NonnaTheme.onAccent)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(NonnaTheme.terracotta, in: Capsule())
                }
                .frame(width: snapped.width, height: snapped.height)
                .offset(x: snapped.minX, y: snapped.minY)
                .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.1), value: snapped)
            shape
                .strokeBorder(NonnaTheme.secondaryInk.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .frame(width: free.width, height: free.height)
                .offset(x: free.minX, y: free.minY)
        }
        .allowsHitTesting(false)
    }

    /// The supported size closest to the dragged size, counted in grid cells.
    private func nearestSize(_ widget: PlacedWidget, to free: CGSize) -> WidgetSize {
        let across = Double((free.width + Self.gap) / (unitWidth + Self.gap))
        let rows = Double((free.height + Self.gap) / (Self.rowHeight + Self.gap))
        func distance(_ size: WidgetSize) -> Double {
            abs(Double(min(size.columns, self.columns)) - across) + abs(Double(size.rows) - rows)
        }
        return widget.kind.sizes.min { distance($0) < distance($1) } ?? widget.size
    }

    private func dragGesture(_ widget: PlacedWidget, rect: CGRect, slots: [UUID: GridSlot]) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("board"))
            .onChanged { value in
                if dragging != widget.id {
                    dragging = widget.id
                    dragOrigin = rect.origin
                    lastSwap = nil
                    lastSwapPoint = nil
                }
                // The held widget follows the pointer exactly, with no animation in the way.
                var still = Transaction()
                still.disablesAnimations = true
                withTransaction(still) { dragOffset = value.translation }
                // Over another widget: take its place. Wait until the pointer leaves the one
                // just swapped with, so two widgets of different sizes don't flicker back and forth.
                // It also has to be well inside the other widget, so brushing an edge on the way
                // past doesn't reshuffle the board.
                let target = widgets.first { other in
                    other.id != widget.id && slots[other.id].map { slot in
                        let area = frame(slot)
                        return area.insetBy(dx: min(40, area.width * 0.15), dy: min(40, area.height * 0.15)).contains(value.location)
                    } == true
                }
                guard let target else { lastSwap = nil; return }
                if let point = lastSwapPoint, hypot(value.location.x - point.x, value.location.y - point.y) < 36 { return }
                guard target.id != lastSwap,
                      let from = widgets.firstIndex(where: { $0.id == widget.id }),
                      let to = widgets.firstIndex(where: { $0.id == target.id }) else { return }
                lastSwap = target.id
                lastSwapPoint = value.location
                // The others slide out of the way.
                withAnimation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.12)) {
                    setWidgets { list in
                        let moving = list.remove(at: from)
                        list.insert(moving, at: to)
                    }
                }
            }
            .onEnded { _ in
                withAnimation(motion) {
                    dragging = nil
                    dragOffset = .zero
                }
                lastSwap = nil
            }
    }

    /// A widget dragged in from the strip: it goes where it was dropped, ahead of the widget
    /// under the pointer, or at the end below the others.
    private func drop(_ items: [String], at location: CGPoint, slots: [UUID: GridSlot]) -> Bool {
        guard let item = items.first, let (kind, size) = WidgetDrag.parse(item) else { return false }
        let index = widgets.firstIndex { widget in
            guard let slot = slots[widget.id] else { return false }
            let rect = frame(slot)
            return rect.contains(location) || rect.minY > location.y || (rect.maxY > location.y && rect.minX > location.x)
        } ?? widgets.count
        withAnimation(motion) {
            setWidgets { $0.insert(PlacedWidget(kind: kind, size: size), at: index) }
            editing = true
        }
        return true
    }

    private func add(_ kind: StatWidget, _ size: WidgetSize) {
        withAnimation(motion) {
            setWidgets { $0.append(PlacedWidget(kind: kind, size: size)) }
            editing = true
        }
    }

    private func remove(_ widget: PlacedWidget) {
        withAnimation(motion) { setWidgets { $0.removeAll { $0.id == widget.id } } }
    }

    private func resize(_ widget: PlacedWidget, to size: WidgetSize) {
        neededRows[widget.id] = nil
        withAnimation(motion) {
            setWidgets { list in
                if let index = list.firstIndex(where: { $0.id == widget.id }) { list[index].size = size }
            }
        }
    }
}

/// A grip that follows the widget's rounded bottom corner.
private struct ResizeCorner: View {
    static let side: CGFloat = 30
    let leading: Bool
    let active: Bool
    @State private var hovering = false

    var body: some View {
        CornerArc(radius: 16, length: 22)
            .stroke(NonnaTheme.terracotta.opacity(active || hovering ? 1 : 0.75),
                    style: StrokeStyle(lineWidth: active || hovering ? 4 : 3, lineCap: .round))
            .frame(width: Self.side, height: Self.side)
            .scaleEffect(x: leading ? -1 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .modifier(ResizePointer(leading: leading))
    }
}

private struct CornerArc: Shape {
    let radius: CGFloat
    let length: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX - 1, y: rect.maxY - length))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.maxY - radius))
        path.addArc(tangent1End: CGPoint(x: rect.maxX - 1, y: rect.maxY - 1),
                    tangent2End: CGPoint(x: rect.maxX - radius, y: rect.maxY - 1), radius: radius - 1)
        path.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY - 1))
        return path
    }
}

private struct ResizePointer: ViewModifier {
    let leading: Bool

    func body(content: Content) -> some View {
        if #available(macOS 15, *) {
            content.pointerStyle(.frameResize(position: leading ? .bottomLeading : .bottomTrailing))
        } else {
            content
        }
    }
}

// MARK: - Gallery

/// What a widget dragged from the panel carries: its kind and the size it starts at.
enum WidgetDrag {
    static func payload(_ kind: StatWidget) -> String { "pomofocus-widget:\(kind.rawValue):\(startingSize(kind).rawValue)" }

    static func parse(_ text: String) -> (StatWidget, WidgetSize)? {
        let parts = text.split(separator: ":").map(String.init)
        guard parts.count == 3, parts[0] == "pomofocus-widget",
              let kind = StatWidget(rawValue: parts[1]), let size = WidgetSize(rawValue: parts[2]),
              kind.sizes.contains(size) else { return nil }
        return (kind, size)
    }

    /// Medium where it can be; otherwise the smallest size it comes in.
    static func startingSize(_ kind: StatWidget) -> WidgetSize {
        kind.sizes.contains(.medium) ? .medium : kind.sizes.first ?? .small
    }
}

/// Beside the board while editing: every widget not on this dashboard yet, with a preview and
/// what it tells you. Drag one onto the board, or click it to add it at the end.
private struct WidgetPanel: View {
    let onDashboard: Set<StatWidget>
    let onAdd: (StatWidget, WidgetSize) -> Void
    let onClose: () -> Void

    private var available: [StatWidget] { StatWidget.allCases.filter { !onDashboard.contains($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Widgets")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .frame(width: 22, height: 22)
                        .background(NonnaTheme.raisedPaper, in: Circle())
                }
                .buttonStyle(.plain)
                .help("Close")
                .accessibilityLabel("Close widgets")
            }
            Text("Drag one onto your dashboard, or click to add it. Change a widget's size on the widget.")
                .font(.system(size: 11))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .padding(.bottom, 14)

            if available.isEmpty {
                Text("Every widget is on this dashboard.")
                    .font(.system(size: 12))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(available) { kind in
                            WidgetPanelItem(kind: kind) { onAdd(kind, WidgetDrag.startingSize(kind)) }
                                .transition(.opacity.combined(with: .scale(scale: 0.95)))
                        }
                    }
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.never)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 26)
        .frame(width: 320)
        .frame(maxHeight: .infinity, alignment: .top)
        // Solid, since in a narrow window it sits over the board.
        .background { NonnaTheme.paper.overlay(NonnaTheme.sunken.opacity(0.55)).ignoresSafeArea() }
        .overlay(alignment: .leading) {
            Rectangle().fill(NonnaTheme.line).frame(width: 0.8)
        }
    }
}

private struct WidgetPanelItem: View {
    let kind: StatWidget
    let onAdd: () -> Void
    @State private var hovering = false

    /// The preview is the real widget at its starting size, scaled to the panel.
    /// The panel's 320, less its margins and this card's padding.
    private static let previewWidth: CGFloat = 264
    private static let unit: CGFloat = 200

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            preview
            HStack(spacing: 6) {
                Image(systemName: kind.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NonnaTheme.terracotta)
                Text(kind.title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 6)
                Text(kind.sizes.map(\.short).joined(separator: " "))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .help("Sizes it comes in")
            }
            Text(kind.purpose)
                .font(.system(size: 11))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(NonnaTheme.raisedPaper.opacity(hovering ? 0.9 : 0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(hovering ? NonnaTheme.terracotta.opacity(0.5) : NonnaTheme.line.opacity(0.6), lineWidth: 0.7)
        }
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onHover { hovering = $0 }
        .onTapGesture(perform: onAdd)
        .draggable(WidgetDrag.payload(kind)) { preview.frame(width: Self.previewWidth) }
        .help("Drag onto your dashboard, or click to add")
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Adds this widget to the dashboard")
    }

    private var preview: some View {
        let size = WidgetDrag.startingSize(kind)
        let gap = DashboardBoard.gap
        let full = CGSize(width: CGFloat(size.columns) * Self.unit + CGFloat(size.columns - 1) * gap,
                          height: CGFloat(size.rows) * DashboardBoard.rowHeight + CGFloat(size.rows - 1) * gap)
        let scale = min(1, Self.previewWidth / full.width)
        return StatWidgetView(kind: kind, size: size, onMetric: { _ in })
            .frame(width: full.width, height: full.height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background(NonnaTheme.paper.opacity(0.94), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(NonnaTheme.line.opacity(0.78), lineWidth: 0.8) }
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: full.width * scale, height: full.height * scale, alignment: .topLeading)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Widgets

/// The arrow in a tile's corner that says there's more behind it.
private struct CornerArrow: View {
    let hovering: Bool

    var body: some View {
        Image(systemName: "arrow.up.right")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(NonnaTheme.ink.opacity(hovering ? 1 : 0.75))
            .frame(width: 21, height: 21)
            .background(Circle().fill(NonnaTheme.ink.opacity(hovering ? 0.18 : 0.09)))
            .offset(x: hovering ? 1 : 0, y: hovering ? -1 : 0)
            .accessibilityHidden(true)
    }
}

/// The same arrow as a button, for cards whose charts take clicks themselves.
private struct CornerArrowButton: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            CornerArrow(hovering: hovering)
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(NonnaMotion.quick) { hovering = inside } }
        .help("See more")
        .accessibilityLabel("See more about \(title)")
    }
}

struct StatWidgetView: View {
    @Environment(AppModel.self) private var model
    let kind: StatWidget
    let size: WidgetSize
    let onMetric: (DashboardMetric) -> Void

    private var analytics: AnalyticsSnapshot { model.analytics }
    @State private var hovering = false

    /// Tiles that aren't buttons themselves but open a detail view when clicked.
    private var link: DashboardMetric? {
        guard !kind.isFullCard(at: size) else { return nil }
        switch kind {
        case .today, .thisWeek, .dailyFocus, .hoursByWeek, .timeByList, .peakHours, .averages, .records: return .focus
        default: return nil
        }
    }

    /// What a full card's corner arrow opens. Its chart is hovered and clicked, so only the
    /// arrow is the button. The focus score card is a button of its own.
    private var cardLink: DashboardMetric? {
        guard kind.isFullCard(at: size) else { return nil }
        switch kind {
        case .dailyFocus, .hoursByWeek, .timeByList, .peakHours, .trends: return .focus
        case .consistency: return .daysUsed
        case .rhythm: return .rhythm
        case .quality: return .completed
        case .breaks: return .breakTime
        default: return nil
        }
    }

    /// Whether clicking the tile opens something, so its corner shows an arrow.
    private var opensDetail: Bool {
        if link != nil { return true }
        switch kind {
        case .streak, .focusTotal, .completed, .daysUsed, .breakTime, .breakOvertime: return true
        case .focusScore: return size != .extraLarge
        case .rank: return model.settings.showsRanks
        default: return false
        }
    }

    var body: some View {
        Group {
            if let link {
                Button { onMetric(link) } label: { tile.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .help("Click for details")
            } else if let cardLink {
                tile.overlay(alignment: .topTrailing) {
                    CornerArrowButton(title: kind.title) { onMetric(cardLink) }
                        .padding(.top, 14)
                        .padding(.trailing, 13)
                }
            } else {
                tile
            }
        }
        .onHover { inside in
            guard opensDetail, hovering != inside else { return }
            withAnimation(NonnaMotion.quick) { hovering = inside }
        }
    }

    private var tile: some View {
        Group {
            switch kind {
            case .today: today
            case .thisWeek: thisWeek
            case .plan: plan
            case .focusScore: focusScore
            case .mood: mood
            case .summary: full(FocusSummaryCard())
            case .peakHours: peakHours
            case .streak: streak
            case .focusTotal, .completed, .daysUsed, .breakTime, .breakOvertime: metric
            case .dailyFocus: size == .medium ? AnyView(miniDays) : AnyView(full(DashboardView(part: .dailyFocus)))
            case .hoursByWeek: size == .medium ? AnyView(miniWeeks) : AnyView(full(DashboardView(part: .hoursByWeek)))
            case .timeByList: size == .medium ? AnyView(miniLists) : AnyView(full(DashboardView(part: .timeByList)))
            case .consistency: full(DashboardView(part: .consistency))
            case .weekRecap: size == .small ? AnyView(recapSmall(week: true)) : AnyView(full(WeekDashboardRow(), center: true))
            case .yearRecap: size == .small ? AnyView(recapSmall(week: false)) : AnyView(full(YearDashboardRow(), center: true))
            case .trends: full(InsightsSection(only: .trends))
            case .rhythm: full(InsightsSection(only: .rhythm))
            case .quality: full(InsightsSection(only: .quality))
            case .breaks: full(InsightsSection(only: .breaks))
            case .averages: averages
            case .records: records
            case .countdowns: CountdownCard(size: size)
            case .rank:
                RankCard(isWide: size != .small)
                    .overlay(alignment: .topTrailing) {
                        if opensDetail { CornerArrow(hovering: hovering).padding(14).allowsHitTesting(false) }
                    }
            }
        }
    }

    /// A full card from elsewhere in the app, without its own card behind it.
    private func full<Content: View>(_ content: Content, center: Bool = false) -> some View {
        content
            .environment(\.cardChrome, false)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: center ? .leading : .topLeading)
            .frame(maxHeight: center ? .infinity : nil)
    }

    // MARK: Pieces

    private func heading(_ trailing: String? = nil) -> some View {
        HStack(spacing: 5) {
            Image(systemName: kind.icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(NonnaTheme.terracotta)
            Text(kind.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .lineLimit(1)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            if opensDetail {
                CornerArrow(hovering: hovering)
                    .padding(.vertical, -4)
            }
        }
    }

    private func value(_ text: String, size points: CGFloat = 30) -> some View {
        Text(text)
            .font(.system(size: points, weight: .semibold).monospacedDigit())
            .foregroundStyle(NonnaTheme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .contentTransition(.numericText())
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(NonnaTheme.secondaryInk)
            .lineLimit(2)
    }

    private func padded<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Today

    private var todaySeconds: Int {
        let today = Calendar.current.startOfDay(for: Date())
        return analytics.recentDays.first { $0.day == today }?.seconds ?? 0
    }

    private var today: some View {
        let goal = max(1, model.settings.dailyGoalMinutes * 60)
        let progress = min(1, Double(todaySeconds) / Double(goal))
        let ring = ZStack {
            Circle().stroke(NonnaTheme.line, lineWidth: 6)
            Circle().trim(from: 0, to: progress)
                .stroke(NonnaTheme.terracotta, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        return padded {
            heading()
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 14) {
                if size == .medium {
                    ring.frame(width: 74, height: 74)
                }
                VStack(alignment: .leading, spacing: 3) {
                    value(todaySeconds.focusDurationString)
                    caption("of \(model.settings.dailyGoalMinutes.minutesString) goal")
                }
                if size == .small {
                    Spacer(minLength: 0)
                }
            }
            if size == .small {
                ProgressView(value: progress)
                    .tint(NonnaTheme.terracotta)
            }
        }
    }

    // MARK: This week

    private var thisWeek: some View {
        let totals = WeeklyTotals.calculate(sessions: model.sessions, weeks: 8)
        let now = totals.thisWeek?.seconds ?? 0
        let before = totals.lastWeekToDateSeconds
        let change = before > 0 ? Int((Double(now - before) / Double(before) * 100).rounded()) : nil
        let peak = max(1, totals.weeks.map(\.seconds).max() ?? 1)
        return padded {
            heading()
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    value(now.focusDurationString)
                    caption(change.map { $0 >= 0 ? "\($0)% more than last week" : "\(-$0)% less than last week" } ?? "Since Monday")
                }
                if size == .medium {
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(totals.weeks) { week in
                            Capsule()
                                .fill(week.id == totals.thisWeek?.id ? NonnaTheme.terracotta : NonnaTheme.terracotta.opacity(0.3))
                                .frame(width: 9, height: max(4, 70 * CGFloat(week.seconds) / CGFloat(peak)))
                        }
                    }
                    .frame(height: 70, alignment: .bottom)
                    .help("The last 8 weeks")
                }
            }
        }
    }

    // MARK: Plan

    private var plan: some View {
        padded {
            heading()
            Spacer(minLength: 0)
            if let plan = model.focusPlan {
                value("\(plan.level.focusMinutes)m", size: size == .small ? 30 : 34)
                caption("Level \(plan.levelIndex + 1) of \(plan.levels.count)\(size == .medium ? ", aiming for \(plan.levels.last?.focusMinutes ?? plan.level.focusMinutes) minutes" : "")")
                if size == .medium {
                    HStack(spacing: 3) {
                        ForEach(plan.levels.indices, id: \.self) { index in
                            Capsule()
                                .fill(index <= plan.levelIndex ? NonnaTheme.terracotta : NonnaTheme.line)
                                .frame(height: 5)
                        }
                    }
                }
            } else {
                value("\(model.settings.focusMinutes)m")
                Button("Build a focus plan") { model.progressTab = 2 }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NonnaTheme.terracotta)
            }
        }
    }

    // MARK: Focus score

    @ViewBuilder
    private var focusScore: some View {
        if size == .extraLarge {
            full(FocusScoreCard())
        } else {
            let week = model.focusScoreHistory(days: 7)
            let score = week.last?.score
            FocusScoreLink {
                padded {
                    heading()
                    HStack(spacing: 14) {
                        FocusScoreRing(score: score?.total, size: size == .small ? 84 : 104, lineWidth: 8)
                        if size == .medium {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(score.map { FocusScore.label(for: $0.total) } ?? "No score yet")
                                    .font(.system(size: 16, weight: .semibold))
                                if let score, score.total < 100 {
                                    HStack(spacing: 4) {
                                        Text("See why it's not 100")
                                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
                                    }
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(NonnaTheme.terracotta)
                                } else {
                                    caption(score == nil ? "Finish a block today to get one." : "Today, out of 100")
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: size == .small ? .center : .leading)
                }
            }
        }
    }

    // MARK: Mood

    @ViewBuilder
    private var mood: some View {
        if size == .extraLarge {
            full(MoodCard())
        } else {
            let todayCheckIn = model.todaysCheckIn
            let calendar = Calendar.current
            let recent: [(Date, MoodCheckIn?)] = (0..<7).reversed().compactMap { offset in
                guard let day = calendar.date(byAdding: .day, value: -offset, to: calendar.startOfDay(for: Date())) else { return nil }
                return (day, model.moodCheckIns.last { calendar.isDate($0.date, inSameDayAs: day) })
            }
            padded {
                heading()
                HStack(spacing: 14) {
                    MoodBloom(valence: todayCheckIn.map { $0.valence ?? MoodScale.valence(forLevel: $0.level) } ?? 0.62, turning: false)
                        .frame(width: size == .small ? 46 : 58, height: size == .small ? 46 : 58)
                        .saturation(todayCheckIn == nil ? 0.2 : 1)
                        .opacity(todayCheckIn == nil ? 0.6 : 1)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(todayCheckIn.map { MoodScale.title($0.level) } ?? "Not checked in")
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(2)
                        if size == .medium {
                            HStack(spacing: 6) {
                                ForEach(recent, id: \.0) { day, checkIn in
                                    Circle()
                                        .fill(checkIn.map { MoodColor.color(valence: $0.valence ?? MoodScale.valence(forLevel: $0.level)) } ?? NonnaTheme.line)
                                        .frame(width: 12, height: 12)
                                        .help(day.formatted(.dateTime.weekday(.wide)) + (checkIn.map { ": " + MoodScale.title($0.level) } ?? ""))
                                }
                            }
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                Button(todayCheckIn == nil ? "Check in" : "Update") { model.showsMoodCheckIn = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NonnaTheme.terracotta)
            }
        }
    }

    // MARK: Peak hours

    @ViewBuilder
    private var peakHours: some View {
        if size == .extraLarge {
            full(PeakHoursCard())
        } else {
            let peak = PeakHours.calculate(sessions: model.sessions)
            padded {
                heading()
                Spacer(minLength: 0)
                if peak.hasEnoughData, let best = peak.best {
                    value("\(best.start.clockHourLabel) to \(best.end.clockHourLabel)", size: 24)
                    caption(peak.hardest.map { "Toughest: \($0.start.clockHourLabel) to \($0.end.clockHourLabel)" } ?? "Your best two hours")
                } else if peak.hasEnoughData, let top = peak.top {
                    value("\(top.start.clockHourLabel) to \(top.end.clockHourLabel)", size: 24)
                    caption("Slightly ahead, not a clear lead yet")
                } else if peak.hasEnoughData {
                    caption("No two hours stand out yet. \(peak.blockCount) blocks so far.")
                } else {
                    caption("Shows after \(PeakHours.minimumBlocks) blocks. You've finished \(peak.blockCount).")
                }
            }
        }
    }

    // MARK: Streak

    private var streak: some View {
        let days = analytics.recentDays.suffix(14)
        return Button { onMetric(.rhythm) } label: {
            padded {
                heading()
                Spacer(minLength: 0)
                value("\(analytics.currentStreak) \(analytics.currentStreak == 1 ? "day" : "days")")
                caption("Best: \(analytics.longestStreak) \(analytics.longestStreak == 1 ? "day" : "days")")
                if size == .medium {
                    HStack(spacing: 4) {
                        ForEach(Array(days)) { day in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(day.seconds > 0 ? NonnaTheme.sage : NonnaTheme.line)
                                .frame(height: 12)
                                .help(day.day.formatted(.dateTime.month(.abbreviated).day()))
                        }
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Metrics

    private var metric: some View {
        let breaks = model.breakSessions
        let (text, note): (String, String) = switch kind {
        case .focusTotal:
            (analytics.totalFocusSeconds.focusDurationString,
             analytics.overtimeSeconds >= 60 ? "Includes \(analytics.overtimeSeconds.focusDurationString) past the bell" : "Across every list")
        case .completed:
            ("\(analytics.completedSessions)", analytics.endedEarlySessions > 0 ? "Plus \(analytics.endedEarlySessions) ended early" : "Full planned blocks")
        case .daysUsed:
            ("\(analytics.usedDays)", "Days with any focus")
        case .breakTime:
            (breaks.reduce(0) { $0 + $1.restedSeconds }.focusDurationString, "All recorded breaks")
        default:
            (breaks.reduce(0) { $0 + $1.overtimeSeconds }.focusDurationString, "Past planned length")
        }
        return Button { if let metric = kind.metric { onMetric(metric) } } label: {
            padded {
                heading()
                Spacer(minLength: 0)
                value(text)
                caption(note)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Click for details")
    }

    // MARK: Averages and records

    private func stat(_ text: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(text)
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .foregroundStyle(NonnaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct AverageRow: Identifiable {
        let label: String
        let value: (FocusAverages) -> String
        var id: String { label }
    }

    private static let averageRows: [AverageRow] = [
        AverageRow(label: "Focus per day") { $0.perFocusDay?.focusDurationString ?? "–" },
        AverageRow(label: "Block length") { $0.blockLength?.focusDurationString ?? "–" },
        AverageRow(label: "Blocks per day") { $0.blocksPerDay.map { String(format: "%.1f", $0) } ?? "–" },
        AverageRow(label: "Run to the bell") { $0.finishRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–" },
        AverageRow(label: "Rating") { $0.rating.map { String(format: "%.1f of 5", $0) } ?? "–" },
        AverageRow(label: "Break length") { $0.breakLength?.focusDurationString ?? "–" },
    ]

    private var averages: some View {
        let all = FocusAverages.calculate(sessions: model.sessions, breaks: model.breakSessions)
        return padded {
            if size == .large {
                let since = Calendar.current.date(byAdding: .day, value: -30, to: Calendar.current.startOfDay(for: Date()))
                let recent = FocusAverages.calculate(sessions: model.sessions, breaks: model.breakSessions, since: since)
                heading()
                Spacer(minLength: 4)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                    GridRow {
                        Text("").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Last 30 days").gridColumnAlignment(.trailing)
                        Text("All time").gridColumnAlignment(.trailing)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    ForEach(Self.averageRows) { row in
                        Divider().gridCellUnsizedAxes(.horizontal)
                        GridRow {
                            Text(row.label)
                                .font(.system(size: 12))
                                .foregroundStyle(NonnaTheme.secondaryInk)
                            Text(row.value(recent))
                                .font(.system(size: 15, weight: .semibold).monospacedDigit())
                                .foregroundStyle(NonnaTheme.ink)
                            Text(row.value(all))
                                .font(.system(size: 13).monospacedDigit())
                                .foregroundStyle(NonnaTheme.secondaryInk)
                        }
                    }
                }
                Spacer(minLength: 0)
            } else {
                heading("All time")
                Spacer(minLength: 4)
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                    ForEach(0..<2) { line in
                        GridRow {
                            ForEach(Self.averageRows[(line * 3)..<(line * 3 + 3)]) { row in
                                stat(row.value(all), row.label)
                            }
                        }
                    }
                }
            }
        }
    }

    private var records: some View {
        let best = FocusRecords.calculate(sessions: model.sessions)
        let day = Date.FormatStyle().month(.abbreviated).day()
        return padded {
            heading()
            Spacer(minLength: 4)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    stat(best.bestDay?.seconds.focusDurationString ?? "–",
                         best.bestDay.map { "Best day, \($0.date.formatted(day))" } ?? "Best day")
                    stat(best.bestWeek?.seconds.focusDurationString ?? "–",
                         best.bestWeek.map { "Best week, from \($0.date.formatted(day))" } ?? "Best week")
                }
                GridRow {
                    stat(best.longestBlock?.seconds.focusDurationString ?? "–",
                         best.longestBlock.map { "Longest block, \($0.date.formatted(day))" } ?? "Longest block")
                    stat(best.blocksInADay > 0 ? "\(best.blocksInADay)" : "–", "Most blocks in a day")
                }
            }
        }
    }

    // MARK: Mini charts

    private var miniDays: some View {
        let days = analytics.recentDays
        let peak = max(1, days.map(\.seconds).max() ?? 1)
        let total = days.reduce(0) { $0 + $1.seconds }
        return padded {
            heading("14 days")
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    value(total.focusDurationString, size: 24)
                    caption("Last 14 days")
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(days) { day in
                        Capsule()
                            .fill(NonnaTheme.terracotta.opacity(day.seconds > 0 ? 1 : 0.25))
                            .frame(width: 7, height: max(3, 70 * CGFloat(day.seconds) / CGFloat(peak)))
                            .help("\(day.day.formatted(.dateTime.weekday(.abbreviated).day())): \(day.seconds.focusDurationString)")
                    }
                }
                .frame(height: 70, alignment: .bottom)
            }
        }
    }

    private var miniWeeks: some View {
        let totals = WeeklyTotals.calculate(sessions: model.sessions)
        let peak = max(1, totals.weeks.map(\.seconds).max() ?? 1)
        return padded {
            heading("12 weeks")
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    value((totals.averageSeconds ?? 0).focusDurationString, size: 24)
                    caption("Weekly average")
                }
                Spacer(minLength: 0)
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(totals.weeks) { week in
                        Capsule()
                            .fill(NonnaTheme.terracotta.opacity(week.id == totals.thisWeek?.id ? 1 : 0.55))
                            .frame(width: 8, height: max(3, 70 * CGFloat(week.seconds) / CGFloat(peak)))
                            .help("Week of \(week.start.formatted(.dateTime.month(.abbreviated).day())): \(week.seconds.focusDurationString)")
                    }
                }
                .frame(height: 70, alignment: .bottom)
            }
        }
    }

    private var miniLists: some View {
        let lists = Array(analytics.taskTotals.prefix(3))
        let peak = max(1, lists.first?.seconds ?? 1)
        return padded {
            heading()
            if lists.isEmpty {
                Spacer(minLength: 0)
                caption("Finish a session to see time by list.")
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(lists) { list in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(list.name)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                Spacer()
                                Text(list.seconds.focusDurationString)
                                    .font(.system(size: 10).monospacedDigit())
                                    .foregroundStyle(NonnaTheme.secondaryInk)
                            }
                            GeometryReader { proxy in
                                Capsule()
                                    .fill(NonnaTheme.taskColor(for: list.colorHex))
                                    .frame(width: proxy.size.width * CGFloat(list.seconds) / CGFloat(peak))
                            }
                            .frame(height: 5)
                        }
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    // MARK: Recaps

    private func recapSmall(week: Bool) -> some View {
        padded {
            heading()
            Spacer(minLength: 0)
            caption(week ? "Last week's totals and one suggestion" : "Your year in a few cards")
            Button("Open") {
                if week {
                    model.weekSheetStart = model.lastWeekStart
                } else {
                    model.yearSheet = Calendar.current.component(.year, from: Date())
                }
            }
            .buttonStyle(NonnaButtonStyle(prominent: false))
        }
    }
}
