import SwiftUI

/// Your dashboards of widgets, your mood, History and your plan in one place.
struct ProgressSectionView: View {
    @Environment(AppModel.self) private var model
    let onStartPlan: () -> Void

    /// Timelapses get a place here once they're on or there's one to watch.
    private var showsTimelapses: Bool { Timelapse.shared.enabled || !Timelapse.shared.movies.isEmpty }

    private var tabs: [(title: String, tag: Int)] {
        [("Dashboard", 0), ("Mood", 4), ("History", 1), ("Your plan", 2), ("Awards", 5)] + (showsTimelapses ? [("Timelapses", 6)] : [])
    }

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            CapsuleTabs(tabs: tabs, selection: $model.progressTab)
                .padding(.top, 16)
                .padding(.bottom, 4)

            ZStack {
                switch model.progressTab {
                case 1: HistoryView().transition(.opacity)
                case 2: FocusPlanView(onStartBlock: onStartPlan).transition(.opacity)
                case 4: MoodTab().transition(.opacity)
                case 5: AwardsTab().transition(.opacity)
                case 6: TimelapseGallery().transition(.opacity)
                default: DashboardBoard().transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Tabs in one capsule, with a tinted highlight that slides to the one you pick.
struct CapsuleTabs: View {
    let tabs: [(title: String, tag: Int)]
    @Binding var selection: Int
    var label = "Progress pages"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight
    @State private var hovered: Int?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(tabs, id: \.tag) { tab in
                let isOn = tab.tag == selection
                Button {
                    withAnimation(reduceMotion ? nil : NonnaMotion.selection) { selection = tab.tag }
                } label: {
                    Text(tab.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isOn ? NonnaTheme.terracotta : hovered == tab.tag ? NonnaTheme.ink : NonnaTheme.secondaryInk)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 15)
                        .frame(height: 32)
                        .background {
                            if isOn {
                                Capsule()
                                    .fill(NonnaTheme.terracotta.opacity(0.16))
                                    .matchedGeometryEffect(id: "highlight", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    withAnimation(NonnaMotion.quick) { hovered = inside ? tab.tag : hovered == tab.tag ? nil : hovered }
                }
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.75), in: Capsule())
        .overlay { Capsule().strokeBorder(NonnaTheme.line, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Mood tracking: today's check-in and how it's gone over the weeks.
private struct MoodTab: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SectionHeading(title: "Mood")
                MoodCard()
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 26)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }
}
