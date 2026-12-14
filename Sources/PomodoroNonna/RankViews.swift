import SwiftUI

extension Double {
    /// "12h 30m a week", for the comparison with other students.
    fileprivate var weeklyString: String { "\(Int((self * 3600).rounded()).focusDurationString) a week" }
}

/// What the points say, in words, wherever a rank is shown.
private struct RankWords {
    let standing: RankStanding

    var title: String { standing.rank?.title ?? "Placement" }

    var progress: String {
        if let left = standing.pointsToNext, let next = standing.rank?.next { return "\(left.formatted()) points to \(next.title)" }
        if let points = standing.points { return "\(points.formatted()) points" }
        let left = Ranks.placementBlocks - standing.placed
        return left == 1 ? "1 block to your rank" : "\(left) blocks to your rank"
    }

    /// "Top 23% of college students", or what it takes to reach the top half.
    static func comparison(_ hours: Double) -> (headline: String, detail: String) {
        if hours >= StudyComparison.median {
            return ("Top \(StudyComparison.topPercent(hours))% of college students", "You focus \(hours.weeklyString) on average")
        }
        let more = Int(((StudyComparison.median - hours) * 60).rounded(.up)) * 60
        return (hours.weeklyString, "\(max(60, more).focusDurationString) more puts you in the top half of college students")
    }
}

/// How far through the division, in the rank's colours. Placement is ten notches.
struct RankBar: View {
    let standing: RankStanding
    var progress: Double?
    var height: CGFloat = 6
    var track = NonnaTheme.line

    var body: some View {
        let colors = standing.rank.map { [$0.tier.color, $0.tier.light] } ?? [Color(hex: "7C828B"), Color(hex: "B4BAC3")]
        if standing.rank == nil {
            HStack(spacing: 3) {
                ForEach(0..<Ranks.placementBlocks, id: \.self) { i in
                    Capsule().fill(i < standing.placed ? colors[1] : track)
                }
            }
            .frame(height: height)
        } else {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(track)
                    Capsule()
                        .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, proxy.size.width * min(1, progress ?? standing.progress)))
                }
            }
            .frame(height: height)
        }
    }
}

/// The emblem at the top of the Focus screen, ringed by your progress. Opens the full view.
struct RankButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let standing = model.rankStanding
        let words = RankWords(standing: standing)
        Button {
            withAnimation(reduceMotion ? nil : NonnaMotion.page) { model.openRank() }
        } label: {
            RankEmblem(rank: standing.rank, look: model.emblemLook)
                .equatable()
                .frame(width: 29, height: 29)
                .frame(width: 40, height: 40)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper, hovering ? 1 : 0.7), in: Circle())
                .overlay { Circle().stroke(NonnaTheme.line, lineWidth: 1.5) }
                .overlay {
                    Circle()
                        .trim(from: 0, to: standing.progress)
                        .stroke(standing.rank?.tier.color ?? NonnaTheme.secondaryInk, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .scaleEffect(hovering ? 1.05 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(NonnaMotion.quick, value: hovering)
        .help("\(words.title). \(words.progress).")
        .accessibilityLabel("Rank: \(words.title). \(words.progress).")
    }
}

/// The dashboard card. Click it for the full view.
struct RankCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isWide: Bool

    var body: some View {
        if model.settings.showsRanks { card } else {
            VStack(spacing: 6) {
                Text("Ranks are off")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                Button("Turn on") { model.updateSettings { $0.showsRanks = true } }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NonnaTheme.terracotta)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var card: some View {
        let standing = model.rankStanding
        let words = RankWords(standing: standing)
        return Button {
            withAnimation(reduceMotion ? nil : NonnaMotion.page) { model.openRank() }
        } label: {
            Group {
                if isWide { wide(standing, words) } else { small(standing, words) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Rank: \(words.title). \(words.progress).")
    }

    private func small(_ standing: RankStanding, _ words: RankWords) -> some View {
        VStack(spacing: 5) {
            RankEmblem(rank: standing.rank, look: model.emblemLook).equatable().frame(width: 78, height: 78)
            Text(words.title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NonnaTheme.ink)
            RankBar(standing: standing, height: 5)
            Text(words.progress)
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(NonnaTheme.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(12)
    }

    private func wide(_ standing: RankStanding, _ words: RankWords) -> some View {
        HStack(spacing: 16) {
            RankEmblem(rank: standing.rank, look: model.emblemLook).equatable().frame(width: 112, height: 112)
            VStack(alignment: .leading, spacing: 6) {
                Text(words.title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(NonnaTheme.ink)
                HStack(spacing: 8) {
                    RankBar(standing: standing)
                    if let next = standing.rank?.next {
                        RankEmblem(rank: next).equatable().frame(width: 30, height: 30).opacity(0.75)
                    }
                }
                Text(words.progress)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
                if let hours = model.weeklyFocusHours, hours >= StudyComparison.median {
                    Text(RankWords.comparison(hours).headline)
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(NonnaTheme.terracotta)
                        .padding(.top, 2)
                }
            }
        }
        .padding(.horizontal, 16)
    }
}

/// The rank at the top of the Awards tab.
struct RankRow: View {
    var body: some View {
        RankCard(isWide: true)
            .frame(maxWidth: 480)
            .frame(height: 144)
            .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }
    }
}

// MARK: - Full view

/// The full view: the rank before, yours and the next, with the bar between them. A new
/// rank arrives with fireworks. The clock stops once it has settled.
struct RankStage: View {
    let shown: ShownRank
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var settled = false

    var body: some View {
        TimelineView(.animation(paused: settled)) { timeline in
            RankStageFrame(shown: shown, t: reduceMotion ? RankStageFrame.length : timeline.date.timeIntervalSince(start),
                           fireworks: shown.celebrate && !reduceMotion, onDone: onDone)
        }
        .environment(\.colorScheme, .dark)
        .background {
            Button("Close", action: onDone)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .task {
            try? await Task.sleep(for: .seconds(shown.celebrate ? RankStageFrame.length : 1.6))
            settled = true
        }
    }
}

/// One frame of the full view at `t` seconds in.
struct RankStageFrame: View {
    static let length: Double = 3.7

    let shown: ShownRank
    let t: Double
    var fireworks = false
    var onDone: () -> Void = {}
    @State var showsHow = false
    @State var howPage = 0

    private var standing: RankStanding { shown.standing }
    private var tint: Color { standing.rank?.tier.color ?? Color(hex: "7C828B") }

    private func step(_ from: Double, _ length: Double) -> Double {
        guard shown.celebrate else { return min(max(t / 0.35, 0), 1) }
        return min(max((t - from) / length, 0), 1)
    }

    var body: some View {
        GeometryReader { proxy in
            // Smaller in a short window, so the bar and the buttons stay in view.
            content(emblem: min(224, max(120, proxy.size.height - 470)))
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private func content(emblem: CGFloat) -> some View {
        let words = RankWords(standing: standing)
        return ZStack {
            Color.black.opacity(0.92)
            streaks
            if fireworks, t < Self.length {
                AwardFireworks(t: t, colors: [tint, standing.rank?.tier.light ?? .white])
            }
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                if showsHow {
                    CapsuleTabs(tabs: [("Ranks", 0), ("Points", 1)], selection: $howPage, label: "How ranks work")
                        .padding(.bottom, 18)
                    if howPage == 0 { RankGuide(standing: standing, look: shown.look).padding(.horizontal, -24) } else { how.frame(height: 346) }
                } else {
                    heading
                    emblems(emblem)
                    Text(words.title)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                        .opacity(step(0.9, 0.4))
                    bar(words)
                        .padding(.top, 16)
                        .opacity(step(1.2, 0.4))
                    if let hours = shown.hours, hours >= 0.5 {
                        comparison(hours)
                            .padding(.top, 26)
                            .opacity(step(1.6, 0.4))
                    }
                    Text(season)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.55))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 460)
                        .padding(.top, 20)
                        .opacity(step(1.6, 0.4))
                }
                Spacer(minLength: 12)
                HStack(spacing: 12) {
                    Button(showsHow ? "Back" : "How it works") { withAnimation(NonnaMotion.quick) { showsHow.toggle() } }
                        .controlSize(.large)
                    Button("Done", action: onDone)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                }
                .opacity(step(1.6, 0.4))
                .padding(.bottom, 26)
            }
            .padding(.horizontal, 24)
        }
    }

    /// Slanted light in the rank's colour, behind everything.
    private var streaks: some View {
        Canvas { ctx, size in
            let appear = step(0.3, 0.8)
            for (x, width, strength) in [(0.16, 0.05, 0.16), (0.24, 0.012, 0.4), (0.72, 0.012, 0.35), (0.78, 0.07, 0.13)] {
                let lean = size.height * 0.36
                let left = size.width * x
                var band = Path()
                band.move(to: CGPoint(x: left + lean, y: 0))
                band.addLine(to: CGPoint(x: left + lean + size.width * width, y: 0))
                band.addLine(to: CGPoint(x: left - lean + size.width * width, y: size.height))
                band.addLine(to: CGPoint(x: left - lean, y: size.height))
                band.closeSubpath()
                ctx.fill(band, with: .linearGradient(Gradient(colors: [.clear, tint.opacity(strength * appear), .clear]),
                                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            }
        }
        .allowsHitTesting(false)
    }

    private var heading: some View {
        Text(shown.celebrate ? (shown.before == nil ? "You're placed" : "Rank up") : standing.season.title())
            .font(.system(size: shown.celebrate ? 22 : 14, weight: .semibold))
            .foregroundStyle(shown.celebrate ? .white : .white.opacity(0.6))
            .opacity(step(0.2, 0.3))
    }

    private func emblems(_ emblem: CGFloat) -> some View {
        let arrive = step(0.35, 0.75)
        let sides = step(1.2, 0.5)
        return HStack(spacing: 18) {
            if let before = shown.before, shown.celebrate {
                side(before, "Before", sides)
            } else {
                side(standing.rank?.previous, "Below", sides)
            }
            ZStack {
                RadialGradient(colors: [tint.opacity(0.42 * arrive), .clear], center: .center, startRadius: 0, endRadius: emblem * 0.71)
                    .frame(width: emblem * 1.43, height: emblem * 1.43)
                RankEmblem(rank: standing.rank, look: shown.look, glint: (t - (shown.celebrate ? 1.5 : 0.5)) / 0.9)
                    .frame(width: emblem, height: emblem)
                    .scaleEffect(shown.celebrate ? 0.3 + 0.7 * AwardRevealFrame.backOut(arrive) : 1)
                    .opacity(min(1, arrive * 4))
            }
            .frame(width: emblem + 12, height: emblem + 32)
            side(standing.rank?.next, "Next", sides)
        }
    }

    private func side(_ rank: Rank?, _ label: String, _ shown: Double) -> some View {
        VStack(spacing: 4) {
            if let rank {
                RankEmblem(rank: rank).equatable().frame(width: 92, height: 92).opacity(0.8)
                Text(label)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Text(rank.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
        .frame(width: 112)
        .opacity(shown)
    }

    private func bar(_ words: RankWords) -> some View {
        VStack(spacing: 8) {
            RankBar(standing: standing, progress: standing.progress * step(1.3, 0.9), height: 10, track: .white.opacity(0.14))
                .frame(width: 400)
            HStack {
                if let points = standing.points, let next = standing.rank?.next {
                    let from = standing.rank?.start ?? 0
                    Text("\((points - from).formatted()) of \((next.start - from).formatted()) points")
                } else if standing.points == nil {
                    Text("\(standing.placed) of \(Ranks.placementBlocks) blocks")
                }
                Spacer()
                Text(words.progress)
            }
            .font(.system(size: 12).monospacedDigit())
            .foregroundStyle(.white.opacity(0.7))
            .frame(width: 400)
        }
    }

    private func comparison(_ hours: Double) -> some View {
        let text = RankWords.comparison(hours)
        return VStack(spacing: 3) {
            Text(text.headline)
                .font(.system(size: 17, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
            Text(text.detail)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private var season: String {
        let last = standing.season.end.addingTimeInterval(-1).formatted(.dateTime.month(.wide).day())
        let ends = "\(standing.season.title()) ends \(last)."
        if let before = standing.lastSeason { return "\(ends) You finished last season at \(before.title)." }
        return ends
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How ranks work")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
            Text("A minute of focus is 1 point, and finishing the block adds 20%. The first 25 minutes of a day add \(Ranks.dayBonus).")
            Text("Giving up before halfway costs \(Ranks.quitCost). Days off cost nothing, and you never drop out of a tier.")
            Text("After 6 hours in a day, minutes count for half. After 8, they stop counting.")
            Text("Seasons last four months. Each starts with \(Ranks.placementBlocks) placement blocks of 15 minutes or more, which can take you up to Gold V. A quarter of last season's points carry over.")
            Text("Top percent compares your last four weeks with the hours \(StudyComparison.students.formatted()) first-year and senior students said they study, in the National Survey of Student Engagement, 2024 and 2025. Its highest group is over 30 hours, so it stops at \(StudyComparison.topPercent(31))%.")
        }
        .font(.system(size: 13))
        .foregroundStyle(.white.opacity(0.75))
        .frame(maxWidth: 520, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
