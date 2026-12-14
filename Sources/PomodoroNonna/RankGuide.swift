import SwiftUI

/// Every rank, a page each: what it takes and where its divisions start. Swipe, drag, press
/// the arrow keys or click an emblem along the bottom. Opens on your own.
struct RankGuide: View {
    let standing: RankStanding
    var look: PackItem?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tier: RankTier?
    @State private var pulled: CGFloat = 0

    private static let page: CGFloat = 400

    private var home: RankTier { standing.rank?.tier ?? .copper }
    private var current: RankTier { tier ?? home }

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(RankTier.allCases, id: \.self) { tier in
                            page(tier)
                                .frame(width: Self.page)
                                .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                    view.scaleEffect(1 - 0.22 * abs(phase.value)).opacity(1 - 0.75 * abs(phase.value))
                                }
                        }
                    }
                    .scrollTargetLayout()
                    .offset(x: pulled)
                }
                .contentMargins(.horizontal, max(0, (proxy.size.width - Self.page) / 2), for: .scrollContent)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $tier, anchor: .center)
                .scrollIndicators(.never)
                // After the first layout. Set any sooner, the scroll view stays on Copper.
                .task { tier = home }
                .contentShape(Rectangle())
                // Trackpads swipe by themselves. This is for dragging with a mouse.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { pulled = $0.translation.width }
                        .onEnded { drag in
                            let pages = (-drag.predictedEndTranslation.width / Self.page).rounded()
                            let far = abs(drag.translation.width) > 60 ? (drag.translation.width < 0 ? 1 : -1) : 0
                            go(by: pages == 0 ? far : Int(min(2, max(-2, pages))))
                        }
                )
            }
            .frame(height: 290)
            strip
        }
        .background {
            Group {
                Button("Previous rank") { go(by: -1) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("Next rank") { go(by: 1) }.keyboardShortcut(.rightArrow, modifiers: [])
            }
            .opacity(0)
            .accessibilityHidden(true)
        }
    }

    private func go(by pages: Int) { go(to: RankTier(rawValue: min(RankTier.champion.rawValue, max(0, current.rawValue + pages))) ?? .copper) }

    private func go(to next: RankTier) {
        withAnimation(reduceMotion ? nil : NonnaMotion.selection) {
            tier = next
            pulled = 0
        }
    }

    private func page(_ tier: RankTier) -> some View {
        let mine = standing.rank?.tier == tier
        let first = tier.rawValue * Rank.divisions
        return VStack(spacing: 0) {
            RankEmblem(rank: mine ? standing.rank : Rank(index: first + Rank.divisions - 1), look: mine ? look : nil)
                .equatable()
                .frame(width: 124, height: 124)
            HStack(spacing: 8) {
                Text(tier.title)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                if mine {
                    Text("You're here")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.16), in: Capsule())
                }
            }
            .padding(.top, 6)
            Text(tier.meaning)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: 350)
                .padding(.top, 5)
            divisions(tier, first)
                .frame(height: 62)
                .padding(.top, 12)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func divisions(_ tier: RankTier, _ first: Int) -> some View {
        if tier == .champion {
            Text("One rank, with no divisions. It starts at \(tier.start.formatted()) points.")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
        } else {
            HStack(spacing: 6) {
                ForEach(first..<first + Rank.divisions, id: \.self) { index in
                    let rank = Rank(index: index)
                    let mine = standing.rank == rank
                    VStack(spacing: 3) {
                        Text(rank.numeral ?? "").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                        Text(rank.start.formatted()).font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.6))
                    }
                    .frame(width: 64, height: 46)
                    .background(tier.color.opacity(mine ? 0.5 : 0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(mine ? .white.opacity(0.8) : .clear, lineWidth: 1) }
                }
            }
            .help("The points where each division starts")
        }
    }

    private var strip: some View {
        HStack(spacing: 4) {
            ForEach(RankTier.allCases, id: \.self) { other in
                let isOn = other == current
                Button { go(to: other) } label: {
                    RankEmblem(rank: Rank(index: other.rawValue * Rank.divisions + Rank.divisions - 1))
                        .equatable()
                        .frame(width: 34, height: 34)
                        .opacity(isOn ? 1 : 0.45)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(isOn ? 0.14 : 0), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(other.title)
                .accessibilityLabel(other.title)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .animation(NonnaMotion.quick, value: tier)
    }
}

extension RankTier {
    /// What it takes, in a sentence or two.
    fileprivate var meaning: String {
        let takes = "About \(weeklyHours) hours of focus a week, all season."
        switch self {
        case .copper: return "Where everyone starts. Every minute of focus moves you up."
        case .bronze: return "An hour of focus a week, all season, gets you out of Copper."
        case .gold: return "\(takes) Gold V is the highest that placement can put you."
        case .silver, .platinum: return takes
        case .emerald, .diamond, .champion:
            return "\(takes) That's the top \(StudyComparison.topPercent(Double(weeklyHours)))% of college students."
        }
    }
}
