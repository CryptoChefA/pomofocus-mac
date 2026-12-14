import SwiftUI

/// What the session did for your rank, under the summary: the bar fills in blue from where
/// you were to where you are, and then the marker lands on the pack roll.
struct SessionGainView: View {
    let gain: SessionGain
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var settled = false

    var body: some View {
        TimelineView(.animation(paused: settled || reduceMotion)) { timeline in
            SessionGainFrame(gain: gain, t: reduceMotion ? SessionGainFrame.length : timeline.date.timeIntervalSince(start))
        }
        .task {
            start = Date()
            try? await Task.sleep(for: .seconds(SessionGainFrame.length))
            settled = true
        }
    }
}

/// One frame, `t` seconds in.
struct SessionGainFrame: View {
    static let length = 4.6
    static let blue = Color(hex: "3BA3FF")

    let gain: SessionGain
    let t: Double

    private func step(_ from: Double, _ length: Double) -> Double { min(max((t - from) / length, 0), 1) }
    private func ease(_ p: Double) -> Double { p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2 }

    var body: some View {
        HStack(spacing: 34) {
            if gain.showsRank {
                if gain.after.points == nil { placing } else { climb }
            }
            if let packs = gain.packs, !packs.isDone || packs.won > 0 {
                if gain.showsRank { Rectangle().fill(NonnaTheme.line).frame(width: 1, height: 58) }
                pack(packs)
            }
        }
        .frame(height: 74)
    }

    // MARK: Rank

    private var climb: some View {
        let wasPlaced = gain.before.points != nil
        let from = wasPlaced ? gain.before.ladder : Double(gain.after.rank?.index ?? 0)
        let to = max(from, gain.after.ladder)
        let now = from + (to - from) * ease(step(1, 1.7))
        let index = min(Int(now), gain.after.rank?.index ?? 0)
        let rank = Rank(index: index)
        let fill = rank == .champion ? 1 : min(1, now - Double(index))
        // Blue starts where this session did, or at the left once a new division begins.
        let base = wasPlaced && Int(from) == index ? min(fill, from - Double(index)) : 0
        let points = (gain.after.points ?? 0) - (gain.before.points ?? gain.after.points ?? 0)
        return HStack(spacing: 14) {
            RankEmblem(rank: rank, look: gain.look).equatable().frame(width: 70, height: 70)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(rank.title)
                        .font(.system(size: 16, weight: .semibold))
                    Spacer()
                    if wasPlaced, points != 0 {
                        Text(points > 0 ? "+\(points.formatted())" : "−\((-points).formatted())")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(points > 0 ? Self.blue : NonnaTheme.secondaryInk)
                            .opacity(step(1, 0.3))
                    }
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(NonnaTheme.line)
                        Rectangle().fill(Self.blue).frame(width: proxy.size.width * fill)
                        Rectangle().fill(rank.tier.color).frame(width: proxy.size.width * base)
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 8)
                Text(left)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .opacity(step(2.5, 0.4))
            }
            .frame(width: 270)
            if let next = rank.next {
                RankEmblem(rank: next).equatable().frame(width: 38, height: 38).opacity(0.6)
            }
        }
    }

    private var left: String {
        guard let seconds = gain.after.focusToNext, let next = gain.after.rank?.next else {
            return "\((gain.after.points ?? 0).formatted()) points"
        }
        return "About \(seconds.focusDurationString) of focus to \(next.title)"
    }

    private var placing: some View {
        let left = Ranks.placementBlocks - gain.after.placed
        return HStack(spacing: 14) {
            RankEmblem(rank: nil).equatable().frame(width: 70, height: 70)
            VStack(alignment: .leading, spacing: 7) {
                Text("Placement")
                    .font(.system(size: 16, weight: .semibold))
                HStack(spacing: 4) {
                    ForEach(0..<Ranks.placementBlocks, id: \.self) { i in
                        let isNew = i >= gain.before.placed && i < gain.after.placed
                        Capsule()
                            .fill(NonnaTheme.line)
                            .overlay {
                                Capsule()
                                    .fill(isNew ? Self.blue : Color(hex: "B4BAC3"))
                                    .opacity(i < gain.before.placed ? 1 : isNew ? step(1 + Double(i - gain.before.placed) * 0.18, 0.3) : 0)
                            }
                    }
                }
                .frame(height: 8)
                Text(left == 1 ? "1 block to your rank" : "\(left) blocks to your rank")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            .frame(width: 270)
        }
    }

    // MARK: Pack

    /// The bar is every place the roll could land, and blue is the winning part. The marker
    /// sweeps and stops where this roll really landed.
    private func pack(_ packs: SessionGain.Packs) -> some View {
        let land = step(2.2, 1.7)
        let done = land >= 1
        let won = packs.won > 0
        return HStack(spacing: 14) {
            PackArt(glow: Self.blue).equatable()
                .frame(height: 66)
                .opacity(won && done ? 1 : 0.5)
                .scaleEffect(won ? 1 + 0.12 * sin(.pi * step(3.9, 0.4)) : 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(won && done ? (packs.won == 1 ? "You got a pack" : "You got \(packs.won) packs") : "Pack chance")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(won && done ? Self.blue : NonnaTheme.ink)
                if let roll = packs.roll {
                    GeometryReader { proxy in
                        // Two passes, slowing into the spot.
                        let travel = (4 + roll.landed) * (1 - pow(1 - land, 2.6))
                        let place = travel.truncatingRemainder(dividingBy: 2)
                        let spot = done ? roll.landed : place > 1 ? 2 - place : place
                        ZStack(alignment: .leading) {
                            Capsule().fill(NonnaTheme.line)
                            Rectangle().fill(Self.blue).frame(width: proxy.size.width * roll.chance)
                        }
                        .clipShape(Capsule())
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(NonnaTheme.ink)
                                .frame(width: 3, height: 16)
                                .offset(x: proxy.size.width * spot - 1.5)
                        }
                    }
                    .frame(height: 8)
                }
                Text(note(packs, done: done))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .lineLimit(1)
            }
            .frame(width: 220, alignment: .leading)
        }
    }

    private func note(_ packs: SessionGain.Packs, done: Bool) -> String {
        if packs.won > 0, done { return "Open \(packs.won == 1 ? "it" : "them") at the top of Focus" }
        if let roll = packs.roll, !done { return "\(Int((roll.chance * 100).rounded()))% this time" }
        return "\(Int((packs.chance * 100).rounded()))% after \(packs.secondsToRoll.focusDurationString) more focus"
    }
}
