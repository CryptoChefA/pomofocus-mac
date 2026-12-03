import AppKit
import SwiftUI

enum YearPrompt {
    /// The last year whose wrap-up banner was opened or dismissed.
    static let seenKey = "year.seenYear"
}

extension AppModel {
    func yearReplay(_ year: Int) -> YearReplay {
        YearReplay.calculate(blocks: weekBlocks, checkIns: moodCheckIns, year: year)
    }

    /// The finished year in December and early January, otherwise this year so far.
    var replayYearNow: Int {
        YearReplay.wrapUpYear(for: Date()) ?? Calendar.current.component(.year, from: Date())
    }
}

extension Int {
    /// "212 hours" once the total is large, "3h 20m" below ten hours.
    var yearHoursString: String {
        let hours = self / 3600
        return hours >= 10 ? "\(hours) hours" : focusDurationString
    }
}

// MARK: - Ways in

/// In December and early January, once: the year is ready to look back on.
struct YearReadyBanner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(YearPrompt.seenKey) private var seenYear = 0

    var body: some View {
        if model.status == .idle, let year = YearReplay.wrapUpYear(for: Date()), seenYear != year,
           model.yearReplay(year).hasFocus {
            HStack(spacing: 12) {
                Image(systemName: "rectangle.stack")
                    .foregroundStyle(NonnaTheme.terracotta)
                Text("Your \(String(year)) in focus is ready")
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Button("Open") {
                    model.yearSheet = year
                    withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { seenYear = year }
                }
                .buttonStyle(NonnaButtonStyle(prominent: false))
                Button {
                    withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { seenYear = year }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(NonnaTheme.secondaryInk)
                .help("Hide. It stays in Progress.")
                .accessibilityLabel("Hide")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }
            .transition(.banner(reduceMotion: reduceMotion))
        }
    }
}

/// A line on the Dashboard under Your week.
struct YearDashboardRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let year = model.replayYearNow
        let replay = model.yearReplay(year)
        let finished = YearReplay.wrapUpYear(for: Date()) != nil
        NonnaCard(padding: 18) {
            HStack(spacing: 14) {
                Image(systemName: "rectangle.stack")
                    .font(.system(size: 16))
                    .foregroundStyle(NonnaTheme.terracotta)
                    .frame(width: 34, height: 34)
                    .background(NonnaTheme.terracotta.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(finished ? "Your \(String(year)) in focus" : "Your year so far")
                        .font(.system(size: 15, weight: .semibold))
                    Text(replay.hasFocus
                         ? "\(replay.totalSeconds.yearHoursString) of focus across \(replay.daysFocused == 1 ? "one day" : "\(replay.daysFocused) days") this year."
                         : "This fills in as you focus.")
                        .font(.system(size: 12))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
                Spacer()
                Button("Open") { model.yearSheet = year }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
            }
        }
    }
}

// The disc itself, the player and the cover live in YearDVD.swift.
