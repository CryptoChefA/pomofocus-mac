import SwiftUI

/// Every award, earned ones in colour and the rest in grey, grouped by series. Click one to
/// spin it.
struct AwardsTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let earned = model.awards
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                SectionHeading(title: "Awards", subtitle: "\(earned.count) of \(AwardID.allCases.count) earned")
                if model.settings.showsRanks, model.settings.showsPacks {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) {
                            RankRow().frame(minWidth: 370, idealWidth: 400)
                            PackRow().frame(minWidth: 330, idealWidth: 398)
                        }
                        VStack(alignment: .leading, spacing: 14) { RankRow(); PackRow() }
                    }
                } else if model.settings.showsRanks {
                    RankRow()
                } else if model.settings.showsPacks {
                    PackRow()
                }
                ChallengeCard(challenge: model.monthlyChallenge, earned: earned[.challenge]) { model.openAward(.challenge) }
                ForEach(AwardSeries.allCases, id: \.self) { series in
                    VStack(alignment: .leading, spacing: 14) {
                        Text(series.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(NonnaTheme.ink)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 128, maximum: 150), spacing: 16)],
                                  alignment: .leading, spacing: 24) {
                            ForEach(AwardID.allCases.filter { $0.series == series }, id: \.self) { id in
                                AwardTile(id: id, earned: earned[id]) { model.openAward(id) }
                            }
                        }
                    }
                }
                if model.settings.showsPacks { PackSection() }
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 26)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct AwardTile: View {
    let id: AwardID
    let earned: EarnedAward?
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            VStack(spacing: 7) {
                MedalArt(design: id.design, muted: earned == nil)
                    .equatable()
                    .frame(width: 100, height: 100)
                    .opacity(earned == nil ? 0.4 : 1)
                    .scaleEffect(hovering ? 1.06 : 1)
                    .padding(.bottom, 2)
                Text(id.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(earned == nil ? NonnaTheme.secondaryInk : NonnaTheme.ink)
                Text(caption)
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(NonnaMotion.quick) { hovering = inside } }
        .help(id.detail)
        .accessibilityLabel("\(id.title), \(earned == nil ? "not earned" : caption)")
    }

    private var caption: String {
        guard let earned else { return id.rarity.title }
        if id.repeats, earned.count > 1 { return "\(earned.count) times" }
        return earned.first.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

/// This month's challenge and how far along it is.
private struct ChallengeCard: View {
    let challenge: (goal: Int, done: Int)?
    let earned: EarnedAward?
    let open: () -> Void

    var body: some View {
        let month = Date().formatted(.dateTime.month(.wide))
        HStack(spacing: 18) {
            Button(action: open) {
                MedalArt(design: AwardID.challenge.design, muted: !metThisMonth)
                    .equatable()
                    .frame(width: 68, height: 68)
                    .opacity(metThisMonth ? 1 : 0.55)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 6) {
                Text("\(month) challenge")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(NonnaTheme.ink)
                if let challenge {
                    Text("\(challenge.done.focusDurationString) of \(challenge.goal / 3600) hours")
                        .font(.system(size: 13))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .monospacedDigit()
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(NonnaTheme.line)
                            Capsule()
                                .fill(LinearGradient(colors: [Color(hex: "FF7A9A"), Color(hex: "FFB347")],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: proxy.size.width * min(1, Double(challenge.done) / Double(max(1, challenge.goal))))
                        }
                    }
                    .frame(height: 6)
                    Text("Set from your last three months.")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                } else {
                    Text("Your first challenge starts next month, set from this month's focus.")
                        .font(.system(size: 13))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
            }
            .frame(maxWidth: 360, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }
    }

    private var metThisMonth: Bool {
        guard let challenge else { return false }
        return challenge.done >= challenge.goal
    }
}
