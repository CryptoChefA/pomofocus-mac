import SwiftUI

/// Progress in plain words: the week's focus score, a few sentences, your best time to
/// study, and one thing to try. The charts below hold the detail.
struct FocusSummaryCard: View {
    @Environment(AppModel.self) private var model
    @State private var width: CGFloat = 800

    private var narrow: Bool { width < 560 }

    private func ring(_ score: Int) -> some View {
        FocusScoreRing(score: score, size: narrow ? 84 : 104, lineWidth: narrow ? 8 : 9)
            // The arc is drawn on its edge, so half its width falls outside.
            .padding(.horizontal, 5)
    }

    @ViewBuilder
    private func caption(_ score: Int) -> some View {
        Text(FocusScore.label(for: score))
            .font(.system(size: 13, weight: .semibold))
        Text("7-day focus score")
            .font(.system(size: 11))
            .foregroundStyle(NonnaTheme.secondaryInk)
    }

    private func icon(_ kind: FocusSummary.Line.Kind) -> String {
        switch kind {
        case .time: "hourglass"
        case .days: "calendar"
        case .finishing: "checkmark.circle"
        case .breaks: "cup.and.saucer"
        case .next: "arrow.right.circle"
        }
    }

    var body: some View {
        let summary = FocusSummary.calculate(sessions: model.sessions, breaks: model.breakSessions, goalMinutes: model.settings.dailyGoalMinutes)
        NonnaCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your focus in short")
                    .font(.system(size: 18, weight: .semibold))
                if summary.lines.isEmpty {
                    EmptyState(icon: "text.alignleft", title: "Nothing to sum up yet", message: "Finish a block and this fills in.")
                } else {
                    AdaptiveColumns(narrow, spacing: narrow ? 16 : 26) {
                        if let score = summary.score {
                            FocusScoreLink {
                                if narrow {
                                    HStack(spacing: 16) {
                                        ring(score)
                                        VStack(alignment: .leading, spacing: 3) { caption(score) }
                                    }
                                } else {
                                    VStack(spacing: 3) {
                                        ring(score)
                                        caption(score)
                                    }
                                }
                            }
                            .help("See what makes up your score")
                        }
                        VStack(alignment: .leading, spacing: 11) {
                            ForEach(summary.lines) { line in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Image(systemName: icon(line.kind))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(line.kind == .next ? NonnaTheme.terracotta : NonnaTheme.secondaryInk)
                                        .frame(width: 18)
                                    Text(line.text)
                                        .font(.system(size: 14, weight: line.kind == .next ? .semibold : .regular))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if let quality = summary.quality {
                        Divider().overlay(NonnaTheme.line)
                        FocusQualityScale(quality: quality)
                        Divider().overlay(NonnaTheme.line)
                    }
                    BestStudyTimeChip()
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}
