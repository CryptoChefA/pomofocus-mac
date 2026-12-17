import SwiftUI

/// "You study best on Wednesdays from 10 AM for up to 4 hours", at the top of Progress.
/// Click it and it opens into the numbers behind each part.
struct BestStudyTimeChip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("bestStudyTime.open") private var open = false
    @State private var opening = false
    @State private var hovering = false
    @State private var width: CGFloat = 800

    var body: some View {
        if let best = BestStudyTime.calculate(sessions: model.sessions) {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            VStack(alignment: .leading, spacing: 0) {
                header(best)
                if open {
                    details(best)
                        .environment(\.foldOpening, opening)
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                        .transition(.fold(reduceMotion: reduceMotion))
                }
            }
            .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.75), in: shape)
            .overlay { shape.strokeBorder(NonnaTheme.line, lineWidth: 1) }
            .clipShape(shape)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }

    // MARK: The chip

    private func header(_ best: BestStudyTime) -> some View {
        Button {
            opening = !open
            withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { open.toggle() }
            if opening { Task { try? await Task.sleep(for: .seconds(1)); opening = false } }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: "clock")
                    .foregroundStyle(NonnaTheme.terracotta)
                Text(sentence(best))
                    .foregroundStyle(NonnaTheme.ink)
                    .multilineTextAlignment(.leading)
                if open { Spacer(minLength: 0) }
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .rotationEffect(.degrees(open ? 180 : 0))
            }
            .font(.system(size: 13))
            .padding(.horizontal, 15)
            .padding(.vertical, 9)
            .background(NonnaTheme.ink.opacity(hovering ? 0.05 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(NonnaMotion.quick) { hovering = inside } }
        .help(open ? "Hide the numbers" : "See the numbers behind this")
        .accessibilityValue(open ? "Expanded" : "Collapsed")
    }

    private func sentence(_ best: BestStudyTime) -> AttributedString {
        func strong(_ text: String) -> AttributedString {
            var piece = AttributedString(text)
            piece.font = .system(size: 13, weight: .semibold)
            return piece
        }
        return AttributedString("You study best on ") + strong(dayName(best.day.weekday) + "s")
            + AttributedString(" from ") + strong(best.time.window.start.clockHourLabel)
            + AttributedString(" for up to ") + strong(hours(best.length.hours))
    }

    // MARK: The numbers

    private func details(_ best: BestStudyTime) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            AdaptiveColumns(width < 660, spacing: 24) {
                part("Day", dayName(best.day.weekday), clear: best.day.isClear, bars: best.day.bars, text: dayText(best.day)) {
                    String(dayName($0).prefix(3))
                }
                .foldRow(0)
                part("Start", range(best.time.window), clear: best.time.isClear, bars: shownHours(best.time.bars), text: timeText(best.time),
                     labelled: { $0 % 6 == 0 }) { $0.clockHourLabel }
                .foldRow(1)
                part("Focus in a day", "Up to \(hours(best.length.hours))", clear: best.length.isClear, bars: best.length.bars,
                     text: lengthText(best.length)) { "\($0 + 1)h" }
                .foldRow(2)
            }
            Text(togetherText(best))
                .fixedSize(horizontal: false, vertical: true)
                .foldRow(3)
            if !best.factors.isEmpty {
                Divider().overlay(NonnaTheme.line)
                VStack(alignment: .leading, spacing: 9) {
                    Text("Also checked")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NonnaTheme.ink)
                    ForEach(best.factors) { factor in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(title(factor.kind))
                                .foregroundStyle(NonnaTheme.ink)
                                .frame(width: 130, alignment: .leading)
                            Text(factorText(factor))
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .foldRow(4)
            }
            Text("From \(best.blockCount) blocks in the last \(BestStudyTime.days) days. Taller bars went better: more blocks finished\(best.isRated ? ", and higher ratings" : ""). Faint bars have too few blocks to compare.")
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
                .foldRow(5)
        }
        .font(.system(size: 12))
        .foregroundStyle(NonnaTheme.secondaryInk)
    }

    private func part(_ title: String, _ value: String, clear: Bool, bars: [BestStudyTime.Bar], text: String,
                      labelled: @escaping (Int) -> Bool = { _ in true }, label: @escaping (Int) -> String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 6)
                Text(clear ? "Clear" : "Early sign")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(clear ? NonnaTheme.terracotta : NonnaTheme.secondaryInk)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background((clear ? NonnaTheme.terracotta : NonnaTheme.secondaryInk).opacity(0.13), in: Capsule())
                    .help(clear ? "The lead is bigger than luck would explain" : "Ahead so far, but the lead could still be luck")
            }
            Text(value)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(NonnaTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            chart(bars, labelled: labelled, label: label)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func chart(_ bars: [BestStudyTime.Bar], labelled: @escaping (Int) -> Bool, label: @escaping (Int) -> String) -> some View {
        // Scaled to your own range, so the difference between bars shows.
        let scores = bars.filter { $0.blocks > 0 }.map(\.score)
        let low = scores.min() ?? 0, high = scores.max() ?? 1
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(bars) { bar in
                let share = high - low > 0.001 ? (bar.score - low) / (high - low) : 0.5
                VStack(spacing: 4) {
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(NonnaTheme.terracotta.opacity(bar.isBest ? 1 : bar.counts ? 0.42 : 0.16))
                        .frame(height: bar.blocks == 0 ? 2 : 12 + 34 * share)
                    Text(labelled(bar.id) ? label(bar.id) : " ")
                        .font(.system(size: 9))
                        .fixedSize()
                        .frame(width: 1)
                }
                .frame(maxWidth: 30)
                .contentShape(Rectangle())
                .help(bar.blocks == 0 ? "\(label(bar.id)): no blocks" : "\(label(bar.id)): finished \(bar.finished) of \(bar.blocks)")
            }
        }
        .frame(height: 64)
        .accessibilityHidden(true)
    }

    // MARK: Words

    private func dayName(_ weekday: Int) -> String { Calendar.current.weekdaySymbols[(weekday - 1) % 7] }
    private func hours(_ count: Int) -> String { count == 1 ? "1 hour" : "\(count) hours" }
    private func range(_ window: PeakHours.Window) -> String { "\(window.start.clockHourLabel) to \(window.end.clockHourLabel)" }

    /// The hours you've used, with no empty night on either side.
    private func shownHours(_ bars: [BestStudyTime.Bar]) -> [BestStudyTime.Bar] {
        guard let first = bars.firstIndex(where: { $0.blocks > 0 }), let last = bars.lastIndex(where: { $0.blocks > 0 }) else { return bars }
        return Array(bars[first...last])
    }

    private func dayText(_ day: BestStudyTime.Day) -> String {
        var text = "You finished \(day.best.finished) of \(day.best.blocks) blocks."
        if !day.close.isEmpty {
            let names = day.close.map { dayName($0) + "s" }.formatted(.list(type: .and))
            text += " \(names) are about as good."
        }
        if let weakest = day.weakest { text += " \(dayName(weakest.id))s are weakest, with \(weakest.finished) of \(weakest.blocks)." }
        return text
    }

    private func timeText(_ time: BestStudyTime.Time) -> String {
        "You finished \(time.window.finished) of the \(time.window.blocks) blocks you started then. This is the same time as Peak hours."
    }

    private func lengthText(_ length: BestStudyTime.Length) -> String {
        length.drops
            ? "Blocks go worse after that much focus in one day, breaks not counted."
            : "Blocks still go well in hour \(length.hours) of a day's focus. You've rarely gone past that, so it may be more."
    }

    private func togetherText(_ best: BestStudyTime) -> String {
        let when = "\(dayName(best.day.weekday)) from \(range(best.time.window))"
        let count = best.together == 0 ? "You haven't started a block on a \(when) yet"
            : "You've started \(best.together) \(best.together == 1 ? "block" : "blocks") on a \(when)"
        return count + ". The day, time and amount are each worked out separately."
    }

    private func title(_ kind: BestStudyTime.Factor.Kind) -> String {
        switch kind {
        case .blockLength: "Block length"
        case .breakBefore: "Break before it"
        case .pauses: "Pausing"
        case .company: "Company"
        }
    }

    private func factorText(_ factor: BestStudyTime.Factor) -> String {
        let result = "\(factor.finished) of \(factor.blocks) finished"
        return factor.isClear ? "Best \(factor.best), with \(result)."
            : "No clear difference yet. Slightly ahead: \(factor.best), with \(result)."
    }
}
