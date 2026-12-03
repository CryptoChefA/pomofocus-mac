import Foundation
import PomofocusShared
import SwiftUI
import WidgetKit

// The Countdowns widget: the dates set in the app's Countdowns card, in the app's theme.
// Days are redrawn by timeline entries at the moments they change; the final day is a
// system timer, so it ticks every second without the widget doing anything.

private struct CountdownEntry: TimelineEntry {
    let date: Date
    let countdowns: [PomofocusCountdown]
    let theme: PomofocusWidgetTheme?
}

private struct CountdownProvider: TimelineProvider {
    func placeholder(in context: Context) -> CountdownEntry {
        let now = Date()
        return CountdownEntry(date: now, countdowns: [
            PomofocusCountdown(title: "History final", target: now.addingTimeInterval(5 * 3600 + 12 * 60)),
            PomofocusCountdown(title: "Essay", target: now.addingTimeInterval(2 * 86400 + 3600)),
            PomofocusCountdown(title: "Trip", target: now.addingTimeInterval(19 * 86400)),
        ], theme: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (CountdownEntry) -> Void) {
        let snapshot = try? PomofocusWidgetSnapshotStore.load()
        let list = snapshot?.countdowns ?? []
        completion(list.isEmpty && context.isPreview
                   ? placeholder(in: context)
                   : CountdownEntry(date: Date(), countdowns: PomofocusCountdown.ordered(list), theme: snapshot?.theme))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CountdownEntry>) -> Void) {
        let snapshot = try? PomofocusWidgetSnapshotStore.load()
        let list = PomofocusCountdown.ordered(snapshot?.countdowns ?? [])
        let now = Date()
        let points = [now] + PomofocusCountdown.changePoints(list, after: now).prefix(50)
        completion(Timeline(entries: points.map { CountdownEntry(date: $0, countdowns: list, theme: snapshot?.theme) },
                            policy: .atEnd))
    }
}

private struct CountdownWidgetView: View {
    let entry: CountdownEntry
    @Environment(\.widgetFamily) private var family
    private var palette: WidgetPalette { WidgetPalette(entry.theme) }

    var body: some View {
        Group {
            if entry.countdowns.isEmpty {
                empty
            } else if family == .systemSmall {
                small(entry.countdowns[0])
            } else {
                list(rows: family == .systemLarge ? 5 : 2)
            }
        }
        .containerBackground(for: .widget) { palette.black }
        .widgetURL(URL(string: "pomofocus://progress"))
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            Spacer(minLength: 0)
            Text("Add dates from the Countdowns card in Pomofocus.")
                .font(.system(size: 12))
                .foregroundStyle(palette.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.gold)
            Text("Countdowns")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.secondary)
        }
    }

    private func small(_ item: PomofocusCountdown) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            header
            Spacer(minLength: 0)
            Text(item.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.white)
                .lineLimit(2)
            value(item, size: 34)
            due(item)
            bar(item).padding(.top, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.bottom, 4)
            ForEach(Array(entry.countdowns.prefix(rows).enumerated()), id: \.element.id) { index, item in
                if index > 0 { Rectangle().fill(palette.track).frame(height: 0.5) }
                VStack(alignment: .leading, spacing: family == .systemLarge ? 5 : 3) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.white)
                                .lineLimit(1)
                            due(item)
                        }
                        Spacer(minLength: 6)
                        value(item, size: 20, trailing: true)
                    }
                    bar(item)
                }
                .padding(.vertical, family == .systemLarge ? 7 : 4)
            }
            Spacer(minLength: 0)
            if entry.countdowns.count > rows {
                Text("\(entry.countdowns.count - rows) more")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func value(_ item: PomofocusCountdown, size: CGFloat, trailing: Bool = false) -> some View {
        let now = entry.date
        let pressing = item.urgency(at: now).isPressing
        // Same face as the timer widget's clock.
        let font = Font.system(size: size, weight: .medium, design: .rounded).monospacedDigit()
        let days = item.daysLeft(at: now)
        Group {
            if item.secondsLeft(at: now) <= 0 {
                Text("Now").font(font)
            } else if days >= 1 {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(days)").font(font)
                    Text(days == 1 ? "day" : "days")
                        .font(.system(size: max(10, size * 0.38), weight: .medium))
                        .foregroundStyle(palette.secondary)
                }
            } else {
                Text(timerInterval: now...item.target, countsDown: true)
                    .font(font)
                    .multilineTextAlignment(trailing ? .trailing : .leading)
            }
        }
        .foregroundStyle(pressing ? palette.gold : palette.white)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .fixedSize(horizontal: trailing, vertical: false)
    }

    /// Fills over the last 30 days, in the theme's accent.
    private func bar(_ item: PomofocusCountdown) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.track)
                Capsule()
                    .fill(palette.gold.opacity(item.urgency(at: entry.date).isPressing ? 1 : 0.55))
                    .frame(width: max(3, geo.size.width * item.approach(at: entry.date)))
            }
        }
        .frame(height: 3)
    }

    private func due(_ item: PomofocusCountdown) -> some View {
        Text(item.dueText(at: entry.date))
            .font(.system(size: 11))
            .foregroundStyle(item.urgency(at: entry.date).isPressing ? palette.gold : palette.secondary)
            .lineLimit(1)
    }
}

struct PomofocusCountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: PomofocusWidgetSnapshot.countdownKind, provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
        }
        .configurationDisplayName("Countdowns")
        .description("Days left to your exams, deadlines and trips.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
