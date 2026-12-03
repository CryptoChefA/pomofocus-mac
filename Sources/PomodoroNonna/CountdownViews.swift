import PomofocusShared
import SwiftUI

// Countdowns: dates you're working towards, as a dashboard card. Drawn the way the other
// Progress cards are: the theme's ink for numbers, its accent for the ring, bars and pills.
// The final day ticks down live through a system timer, so nothing here runs every second.

/// "12 days", or the last day's hours, minutes and seconds ticking down.
struct CountdownValue: View {
    let countdown: PomofocusCountdown
    let now: Date
    let size: CGFloat
    var trailing = false

    var body: some View {
        let days = countdown.daysLeft(at: now)
        let pressing = countdown.urgency(at: now).isPressing
        let font = Font.system(size: size, weight: .semibold).monospacedDigit()
        Group {
            if countdown.secondsLeft(at: now) <= 0 {
                Text("Now").font(font)
            } else if days >= 1 {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(days)").font(font)
                    Text(days == 1 ? "day" : "days")
                        .font(.system(size: max(11, size * 0.42), weight: .medium))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
            } else {
                Text(timerInterval: now...countdown.target, countsDown: true)
                    .font(font)
                    .multilineTextAlignment(trailing ? .trailing : .leading)
            }
        }
        .foregroundStyle(pressing ? NonnaTheme.terracotta : NonnaTheme.ink)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

/// "Today" or "Tomorrow" in the theme's accent, the way the dashboard marks a change.
private struct CountdownPill: View {
    let countdown: PomofocusCountdown
    let now: Date

    var body: some View {
        let label: String? = switch countdown.urgency(at: now) {
        case .overdue: "Overdue"
        case .lastHour, .today: "Today"
        case .tomorrow: "Tomorrow"
        default: nil
        }
        if let label {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(NonnaTheme.terracotta)
                .padding(.horizontal, 7)
                .frame(height: 18)
                .background(NonnaTheme.terracotta.opacity(0.18), in: Capsule())
        }
    }
}

/// A thin accent bar that fills over a countdown's last 30 days.
private struct CountdownBar: View {
    let countdown: PomofocusCountdown
    let now: Date

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(NonnaTheme.line)
                Capsule()
                    .fill(NonnaTheme.terracotta.opacity(countdown.urgency(at: now).isPressing ? 1 : 0.55))
                    .frame(width: max(4, geo.size.width * countdown.approach(at: now)))
            }
        }
        .frame(height: 4)
        .help("Fills over the last 30 days")
    }
}

struct CountdownCard: View {
    @Environment(AppModel.self) private var model
    let size: WidgetSize
    @State private var editing: PomofocusCountdown?

    private var rows: Int {
        switch size {
        case .small: 1
        case .medium: 2
        case .large: 5
        case .extraLarge: 5
        }
    }

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let list = model.countdowns
            VStack(alignment: .leading, spacing: 6) {
                header
                if list.isEmpty {
                    Spacer(minLength: 0)
                    Text("Add an exam, a deadline or a trip.")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .lineLimit(2)
                    Button("Add a date") { editing = newCountdown() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NonnaTheme.terracotta)
                } else if size == .small {
                    Spacer(minLength: 0)
                    single(list[0], now: now)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(list.prefix(rows).enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().overlay(NonnaTheme.line) }
                            row(item, now: now)
                        }
                    }
                    Spacer(minLength: 0)
                    if list.count > rows {
                        Text("\(list.count - rows) more")
                            .font(.system(size: 11))
                            .foregroundStyle(NonnaTheme.secondaryInk)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .sheet(item: $editing) { item in
            CountdownEditor(countdown: item, isNew: !model.countdowns.contains { $0.id == item.id })
        }
    }

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: StatWidget.countdowns.icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(NonnaTheme.terracotta)
            Text(StatWidget.countdowns.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button { editing = newCountdown() } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Add a date")
        }
    }

    /// Small size: the nearest date with a ring that fills as it gets close, like the Today card.
    private func single(_ item: PomofocusCountdown, now: Date) -> some View {
        Button { editing = item } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NonnaTheme.ink)
                        .lineLimit(1)
                    CountdownValue(countdown: item, now: now, size: 28)
                    due(item, now: now)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle().stroke(NonnaTheme.line, lineWidth: 5)
                    Circle().trim(from: 0, to: max(0.02, item.approach(at: now)))
                        .stroke(NonnaTheme.terracotta, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 40, height: 40)
                .help("Fills over the last 30 days")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Change or remove")
    }

    private func row(_ item: PomofocusCountdown, now: Date) -> some View {
        Button { editing = item } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(NonnaTheme.ink)
                                .lineLimit(1)
                            CountdownPill(countdown: item, now: now)
                        }
                        due(item, now: now)
                    }
                    Spacer(minLength: 8)
                    CountdownValue(countdown: item, now: now, size: 20, trailing: true)
                        .fixedSize()
                }
                CountdownBar(countdown: item, now: now)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Change or remove")
    }

    private func due(_ item: PomofocusCountdown, now: Date) -> some View {
        Text(item.dueText(at: now))
            .font(.system(size: 11))
            .foregroundStyle(NonnaTheme.secondaryInk)
            .lineLimit(1)
    }

    private func newCountdown() -> PomofocusCountdown {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date()))!
        return PomofocusCountdown(title: "", target: calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day)
    }
}

/// Name and date for a countdown, with Remove for an existing one.
struct CountdownEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var countdown: PomofocusCountdown
    let isNew: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(isNew ? "Add a date" : "Change date")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(NonnaTheme.ink)
            VStack(alignment: .leading, spacing: 6) {
                Text("Name").font(.system(size: 12, weight: .semibold)).foregroundStyle(NonnaTheme.secondaryInk)
                TextField("History final", text: $countdown.title)
                    .textFieldStyle(.roundedBorder)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Due").font(.system(size: 12, weight: .semibold)).foregroundStyle(NonnaTheme.secondaryInk)
                DatePicker("Due", selection: $countdown.target, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                    .datePickerStyle(.field)
            }
            HStack {
                if !isNew {
                    Button("Remove", role: .destructive) {
                        model.deleteCountdown(countdown.id)
                        dismiss()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(NonnaTheme.alert)
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                    .keyboardShortcut(.cancelAction)
                Button(isNew ? "Add" : "Save") {
                    var saved = countdown
                    saved.title = saved.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    if saved.title.isEmpty { saved.title = "Countdown" }
                    model.saveCountdown(saved)
                    dismiss()
                }
                .buttonStyle(NonnaButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 340)
        .background(NonnaTheme.paper)
    }
}
