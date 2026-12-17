import SwiftUI

/// What the Rings theme's dial shows, each from 0 to 1.
struct RingValues: Equatable {
    /// Outer, pink: the block or break on the timer.
    var block: Double
    /// Middle, green: focus today against the daily goal.
    var goal: Double
    /// Inner, blue: focus blocks done toward the next long rest.
    var rounds: Double

    @MainActor static var isOn: Bool { ThemeManager.shared.themeID == ThemeChoice.rings.rawValue }

    static let outerColors = (Color(hex: "E3063C"), Color(hex: "FF4D94"))
    static let middleColors = (Color(hex: "58CC02"), Color(hex: "C6FF2E"))
    static let innerColors = (Color(hex: "00A6E8"), Color(hex: "2DF7DA"))
    static let hand = Color(hex: "FF9F1C")
}

extension AppModel {
    /// The three rings. `block` is how far the timer is, and `elapsed` the seconds in it,
    /// both read by the caller so this never makes a view redraw every second.
    func ringValues(block: Double, elapsed: Double) -> RingValues {
        let runsFocus = phase == .focus && status != .idle
        let goal = Double(max(1, settings.dailyGoalMinutes * 60))
        let today = Double(todayRecordedFocusSeconds) + (runsFocus ? elapsed : 0)
        let every = max(1, settings.longBreakEvery)
        let rounds = Double(ringBlocksDone) + (runsFocus ? min(1, block) : 0)
        return RingValues(block: min(1, max(0, block)), goal: min(1, today / goal), rounds: min(1, rounds / Double(every)))
    }
}

extension AppModel {
    /// Blocks done toward the next long rest. After the last one it stays full until the next
    /// block starts.
    var ringBlocksDone: Int {
        let every = max(1, settings.longBreakEvery)
        let done = completedFocusCycleCount % every
        let runsFocus = phase == .focus && status != .idle
        return !runsFocus && done == 0 && completedFocusCycleCount > 0 ? every : done
    }

    /// The three rings in words and numbers, outside in, for the readout on hover. A tab that's
    /// only being looked at passes its phase, with nothing on its timer yet.
    func ringFigures(elapsed: Int, preview: TimerPhase? = nil) -> [RingFigure] {
        let runsFocus = phase == .focus && status != .idle
        let today = todayRecordedFocusSeconds + (runsFocus ? elapsed : 0)
        let planned = preview.map { previewSeconds(for: $0) } ?? plannedSeconds
        let onTimer = preview != nil || status == .idle ? 0 : elapsed
        return [
            RingFigure(title: (preview ?? phase) == .focus ? "This block" : "This break",
                       value: "\(onTimer / 60)/\(Int((Double(planned) / 60).rounded(.up)))", unit: "min", color: RingValues.outerColors.1),
            RingFigure(title: "Today's goal", value: "\(today / 60)/\(settings.dailyGoalMinutes)", unit: "min", color: RingValues.middleColors.1),
            RingFigure(title: "Next long rest", value: "\(ringBlocksDone)/\(max(1, settings.longBreakEvery))", unit: "blocks", color: RingValues.innerColors.1),
        ]
    }
}

struct RingFigure: Equatable {
    let title: String
    let value: String
    let unit: String
    let color: Color
}

/// Where the pointer is on the rings. Its own object, so moving the pointer redraws the dial
/// and the readout and not the whole screen around them.
@MainActor
@Observable
final class RingHover {
    /// 0, 1 or 2 for a ring from the outside in, `all` for elsewhere on the dial, nil when off it.
    var spot: Int?
    nonisolated static let all = 3

    /// The ring under a point, by its distance from the middle. `outer` is the radius to the
    /// middle of the outer band and `step` the distance from one band to the next.
    nonisolated static func ring(at point: CGPoint, in size: CGFloat, outer: CGFloat, step: CGFloat) -> Int? {
        let distance = hypot(point.x - size / 2, point.y - size / 2)
        let index = Int(((outer + step / 2 - distance) / step).rounded(.down))
        return (0...2).contains(index) ? index : nil
    }
}

/// What the rings say, one above the other: a title, then the number in the ring's colour.
struct RingsReadout: View {
    let figures: [RingFigure]
    let spot: Int?
    var alignment: HorizontalAlignment = .leading
    var titleSize: CGFloat = 12
    var valueSize: CGFloat = 20
    var spacing: CGFloat = 9

    var body: some View {
        VStack(alignment: alignment, spacing: spacing) {
            ForEach(figures.indices, id: \.self) { index in
                let figure = figures[index]
                VStack(alignment: alignment, spacing: 0) {
                    Text(figure.title)
                        .font(.system(size: titleSize, weight: .medium))
                        .foregroundStyle(NonnaTheme.ink)
                    (Text(figure.value).font(.system(size: valueSize, weight: .semibold).monospacedDigit())
                     + Text(" \(figure.unit)").font(.system(size: valueSize * 0.66, weight: .semibold)))
                        .foregroundStyle(figure.color)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(spot == nil || spot == RingHover.all || spot == index ? 1 : 0.4)
            }
        }
    }
}

/// Follows the pointer over the main dial and shows the readout beside it, or over it when
/// the card is too narrow. It fills the card's width, with the dial in the middle.
struct RingsHoverLayer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.windowIsVisible) private var windowIsVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let hover: RingHover
    let dialSize: CGFloat
    let preview: TimerPhase?

    var body: some View {
        GeometryReader { card in
            let side = (card.size.width - dialSize) / 2
            ZStack {
                if hover.spot != nil {
                    let figures = model.ringFigures(elapsed: windowIsVisible ? model.elapsedSeconds : model.unobservedElapsedSeconds, preview: preview)
                    Group {
                        if side >= 118 {
                            RingsReadout(figures: figures, spot: hover.spot)
                                .frame(width: min(150, side - 14), alignment: .leading)
                                .offset(x: dialSize / 2 + min(18, side - 112) + min(150, side - 14) / 2)
                        } else {
                            let scale = min(1, dialSize / 210)
                            RingsReadout(figures: figures, spot: hover.spot, alignment: .center,
                                         titleSize: 12 * scale, valueSize: 20 * scale, spacing: 9 * scale)
                                .frame(width: dialSize * 0.7)
                                .frame(width: dialSize * 0.82, height: dialSize * 0.82)
                                .background(Circle().fill(.black.opacity(0.84)))
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
                }
                Color.clear
                    .frame(width: dialSize, height: dialSize)
                    .contentShape(Circle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let point):
                            move(to: RingHover.ring(at: point, in: dialSize, outer: 111 * dialSize / 300, step: 25 * dialSize / 300) ?? RingHover.all)
                        case .ended:
                            move(to: nil)
                        }
                    }
                    .accessibilityHidden(true)
            }
            .frame(width: card.size.width, height: card.size.height)
        }
        .onDisappear { hover.spot = nil }
    }

    private func move(to spot: Int?) {
        guard hover.spot != spot else { return }
        withAnimation(reduceMotion ? nil : NonnaMotion.quick) { hover.spot = spot }
    }
}

/// One thick ring: a dim track and a round-capped sweep that brightens toward its end.
private struct RingSweep: View, @preconcurrency Animatable {
    var progress: Double
    let radius: CGFloat
    let width: CGFloat
    let colors: (Color, Color)

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let turn = min(1, max(0, progress))
        ZStack {
            if turn > 0.0005 {
                // The rounded start, under the sweep so none of it shows through the end.
                if turn > 0.97 {
                    Circle().fill(colors.0).frame(width: width, height: width).offset(y: -radius)
                }
                Circle()
                    .trim(from: 0, to: turn)
                    .stroke(AngularGradient(colors: [colors.0, colors.1], center: .center,
                                            startAngle: .zero, endAngle: .degrees(360 * turn)),
                            style: StrokeStyle(lineWidth: width, lineCap: turn > 0.97 ? .butt : .round))
                    .rotationEffect(.degrees(-90))
                // Near a full turn the end lies over the start, with a little shade under it.
                if turn > 0.97 {
                    Circle().fill(colors.1)
                        .frame(width: width, height: width)
                        .shadow(color: .black.opacity(0.45), radius: width * 0.16, x: width * 0.14)
                        // Only the half ahead of the end, so no edge shows on the ring behind it.
                        .mask { Rectangle().frame(width: width * 2, height: width).offset(x: width - 1.5) }
                        .offset(y: -radius)
                        .rotationEffect(.degrees(360 * turn))
                }
            }
        }
        .frame(width: radius * 2, height: radius * 2)
    }
}

/// The three rings, nested. `outer` is the radius to the middle of the outer ring's band.
struct RingStack: View {
    let values: RingValues
    let outer: CGFloat
    let width: CGFloat
    let gap: CGFloat
    /// The ring under the pointer; the other two dim.
    var spot: Int?

    /// Dims by darkening each colour, not by fading it: a faded ring past 97% shows its start
    /// through its end.
    private func strength(_ ring: Int) -> Color { Color(white: (spot == nil || spot == RingHover.all || spot == ring ? 1 : 0.35) * brightness) }
    var brightness = 1.0

    var body: some View {
        let step = width + gap
        ZStack {
            RingTracks(outer: outer, width: width, gap: gap).equatable()
            RingSweep(progress: values.block, radius: outer, width: width, colors: RingValues.outerColors).colorMultiply(strength(0))
            RingSweep(progress: values.goal, radius: outer - step, width: width, colors: RingValues.middleColors).colorMultiply(strength(1))
            RingSweep(progress: values.rounds, radius: outer - 2 * step, width: width, colors: RingValues.innerColors).colorMultiply(strength(2))
        }
    }
}

private struct RingTracks: View, Equatable {
    let outer: CGFloat
    let width: CGFloat
    let gap: CGFloat

    var body: some View {
        ZStack {
            track(outer, RingValues.outerColors.0)
            track(outer - width - gap, RingValues.middleColors.0)
            track(outer - 2 * (width + gap), RingValues.innerColors.0)
        }
    }

    private func track(_ radius: CGFloat, _ color: Color) -> some View {
        Circle().stroke(color.opacity(0.2), lineWidth: width).frame(width: radius * 2, height: radius * 2)
    }
}

/// The timer's dial in the Rings theme, drawn in the same 300 pt square as the usual one.
struct RingsDial: View {
    let values: RingValues
    let isActive: Bool
    var hover: RingHover?

    var body: some View {
        ZStack {
            // Never changes, so SwiftUI keeps it as it is between frames.
            RingsDialFace()
            RingStack(values: values, outer: 111, width: 22, gap: 3, spot: hover?.spot, brightness: isActive ? 1 : 0.85)
            // The hand follows the outer ring.
            ZStack {
                Capsule().fill(RingValues.hand).frame(width: 2, height: 142).offset(y: -71)
                Capsule().fill(RingValues.hand).frame(width: 3.5, height: 24).offset(y: 12)
            }
            .shadow(color: .black.opacity(0.55), radius: 2)
            .rotationEffect(.degrees(360 * values.block))
            Circle().fill(.black).frame(width: 13, height: 13)
                .overlay { Circle().stroke(RingValues.hand, lineWidth: 3) }
        }
        .frame(width: 300, height: 300)
        .drawingGroup()
        .accessibilityElement()
        .accessibilityLabel("Rings")
        .accessibilityValue("This block \(percent(values.block)), today's goal \(percent(values.goal)), blocks to a long rest \(percent(values.rounds))")
    }

    private func percent(_ value: Double) -> String { "\(Int((value * 100).rounded())) percent" }
}

/// The grey band around the rings with its white marks.
private struct RingsDialFace: View {
    var body: some View {
        ZStack {
            Circle().fill(.black).padding(2)
            Circle().stroke(Color(hex: "2A2A2D"), lineWidth: 21).frame(width: 273, height: 273)
            DialTicks(radius: 136.5, major: false, majorSize: CGSize(width: 2, height: 15), minorSize: CGSize(width: 0.8, height: 5))
                .fill(.white.opacity(0.3))
            DialTicks(radius: 136.5, major: true, majorSize: CGSize(width: 2, height: 15), minorSize: CGSize(width: 0.8, height: 5))
                .fill(.white.opacity(0.95))
        }
    }
}

/// What each ring means, shown in Settings while the theme is on.
struct RingsLegend: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("What the rings show")
                .font(.system(size: 13, weight: .semibold))
            row(RingValues.outerColors.1, "Outside", "The block or break on the timer")
            row(RingValues.middleColors.1, "Middle", "Focus today against your daily goal")
            row(RingValues.innerColors.1, "Inside", "Blocks done toward a long rest")
            Text("Point at the rings to see the numbers.")
                .font(.system(size: 11)).foregroundStyle(NonnaTheme.secondaryInk)
        }
        .padding(16)
        .frame(maxWidth: 520, alignment: .leading)
        .background(NonnaTheme.sunken.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }
    }

    private func row(_ color: Color, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 8) {
            Circle().stroke(color, lineWidth: 3).frame(width: 10, height: 10)
            Text(title).font(.system(size: 12, weight: .medium)).frame(width: 54, alignment: .leading)
            Text(detail).font(.system(size: 12)).foregroundStyle(NonnaTheme.secondaryInk)
        }
        .accessibilityElement(children: .combine)
    }
}
