import SwiftUI

/// Under the clock on a break: why it's this long, with buttons to change it.
struct BreakLengthRow: View {
    @Environment(AppModel.self) private var model
    let phase: TimerPhase
    let isPreview: Bool

    var body: some View {
        let advice = model.breakAdvice(for: phase)
        let planned = (isPreview ? model.previewSeconds(for: phase) : model.plannedSeconds) / 60
        if isPreview || model.canAdjustBreak {
            VStack(spacing: 5) {
                HStack(spacing: 10) {
                    if !isPreview { step("minus", "A minute shorter", -1) }
                    Text(advice.reason(planned: planned))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    if !isPreview { step("plus", "A minute longer", 1) }
                }
                if !isPreview, let late = model.usualMinutesLate, late >= 4 {
                    Text("You usually start again \(late) min after a break ends.")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(NonnaTheme.secondaryInk.opacity(0.85))
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 16)
        }
    }

    private func step(_ icon: String, _ label: String, _ minutes: Int) -> some View {
        Button { model.adjustBreak(by: minutes) } label: {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 24, height: 24)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper), in: Circle())
                .overlay { Circle().stroke(NonnaTheme.line, lineWidth: 0.8) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// One suggestion on the break after a rough block, matched to what got in the way.
struct BreakNudge: View {
    @Environment(AppModel.self) private var model
    let kind: AppModel.CoachSuggestion
    let onDismiss: () -> Void
    @State private var step = ""

    var body: some View {
        switch kind {
        case .smallStep: smallStep
        case .blockSites:
            ResetNudge(text: "Distracted? You can block sites during focus.", icon: "hand.raised", action: "Set up…",
                       onOpen: { model.settingsScreenRequest += 1; onDismiss() }, onDismiss: onDismiss)
        default:
            ResetNudge(text: text, onOpen: { model.showsResetSheet = true }, onDismiss: onDismiss)
        }
    }

    private var text: String {
        switch kind {
        case .move: "That block felt restless. A short walk might help."
        case .unload: "That block felt scattered. Want to empty your head?"
        case .rest: "You were tired. Rest away from the screen."
        default: "Two tough blocks in a row. Maybe take a rest."
        }
    }

    private var smallStep: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.turn.down.right").foregroundStyle(NonnaTheme.sage)
            TextField("What's the smallest first step?", text: $step)
                .textFieldStyle(.plain)
                .font(.system(size: 13, weight: .medium))
                .onSubmit(save)
            Button("Use it", action: save)
                .buttonStyle(NonnaButtonStyle(color: NonnaTheme.sage))
                .disabled(step.trimmingCharacters(in: .whitespaces).isEmpty)
                .help("Your next block starts with this")
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(NonnaTheme.secondaryInk)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(NonnaTheme.sage.opacity(0.1))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.sage.opacity(0.45), lineWidth: 0.8) }
        }
    }

    private func save() {
        guard !step.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        model.setNextStep(step)
        onDismiss()
    }
}

/// Around your best hours, before a block: the hardest open task, one click from being next.
struct HardTaskBanner: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The day it was last answered, so it's offered once a day.
    @AppStorage("hardTask.answered") private var answered = ""

    private var today: String { Date().formatted(.iso8601.year().month().day()) }

    var body: some View {
        if model.status == .idle, model.phase == .focus, !model.isBreathing, answered != today,
           let hard = HardTask.suggestion(todos: model.todos, sessions: model.sessions), hard.todoID != model.selectedTodoID {
            HStack(spacing: 12) {
                Image(systemName: "clock").foregroundStyle(NonnaTheme.terracotta)
                Text("Your blocks go best from \(hard.start.clockHourLabel) to \(hard.end.clockHourLabel). Start with \(Text(hard.title).bold())?")
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(2)
                Spacer()
                Button("Use it") { model.linkTodo(hard.todoID); answer() }
                    .buttonStyle(NonnaButtonStyle(prominent: false))
                    .help("Make it your next block")
                Button(action: answer) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(NonnaTheme.secondaryInk)
                .accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(NonnaTheme.terracotta.opacity(0.08))
                    .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.terracotta.opacity(0.4), lineWidth: 0.8) }
            }
            .transition(.banner(reduceMotion: reduceMotion))
        }
    }

    private func answer() { withAnimation(reduceMotion ? nil : NonnaMotion.dismiss) { answered = today } }
}
