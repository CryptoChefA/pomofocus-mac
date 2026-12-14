import AppKit
import SwiftUI

/// The "what are you working on?" line on the timer. The caret and border take the theme's
/// colour while typing stays calm; Return saves it with a soft glow and a check. Starting the
/// block is left to Begin focus.
struct IntentionField: View {
    enum Style { case pill, underline }

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var style: Style = .pill
    @FocusState private var focused: Bool
    @State private var commits = 0
    @State private var justCommitted = false
    /// The pill's AppKit field reports focus here; @FocusState only follows SwiftUI fields.
    @State private var editing = false
    @State private var focusRequests = 0

    private var isFocused: Bool { style == .pill ? editing : focused }

    private var accent: Color { NonnaTheme.terracotta }

    var body: some View {
        @Bindable var model = model
        let field = Group {
            if style == .pill {
                completingField
            } else {
                plainField
            }
        }
        .tint(accent)

        Group {
            switch style {
            case .pill: pill(field)
            case .underline: underline(field)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: isFocused)
        .animation(.easeOut(duration: 0.35), value: justCommitted)
    }

    /// Finishes what you type from your open tasks, then your lists, then what you've focused
    /// on before. Tab takes it: a task gets linked, a list or an earlier focus picks its list.
    private var completingField: some View {
        CompletingField(
            text: Binding(get: { model.intention }, set: { model.typeIntention($0) }),
            placeholder: "What are you working on?",
            font: .systemFont(ofSize: 15, weight: .medium),
            suggest: { typed in ListCompletion.firstSuggestion(for: typed, among: candidates.map(\.text)) },
            onSubmit: commit,
            onEscape: { model.cancelTyping() },
            onAccept: accept,
            onFocusChange: {
                editing = $0
                if !$0 { model.settleTyping() }
            },
            textColor: justCommitted ? accent : NonnaTheme.ink,
            isEnabled: model.phase == .focus,
            resignsOnSubmit: true,
            focusRequest: focusRequests
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Candidate {
        let text: String
        var todo: UUID?
        var list: UUID?
    }

    private var candidates: [Candidate] {
        let lists = model.tasks
        let tasks = model.todos.filter { !$0.isDone }.sorted(by: TodoItem.dueOrder)
            .map { Candidate(text: $0.title, todo: $0.id, list: $0.listID) }
        var seen = Set<String>()
        let earlier = model.sessions.sorted { $0.startedAt > $1.startedAt }.prefix(400).compactMap { session -> Candidate? in
            let text = session.intention.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, seen.insert(text.lowercased()).inserted else { return nil }
            let list = session.taskID.flatMap { id in lists.contains { $0.id == id } ? id : nil }
            return Candidate(text: text, list: list)
        }
        return tasks + lists.map { Candidate(text: $0.name, list: $0.id) } + earlier
    }

    private func accept(_ whole: String) {
        guard let pick = candidates.first(where: { $0.text == whole }) else { return }
        if let todo = pick.todo {
            model.linkTodo(todo)
        } else if let list = pick.list {
            model.selectList(list)
        }
    }

    private var plainField: some View {
        @Bindable var model = model
        return ZStack(alignment: .leading) {
            if model.intention.isEmpty {
                Text(style == .pill ? "What are you working on?" : "e.g. Draft the opening section")
                    .foregroundStyle(NonnaTheme.secondaryInk.opacity(focused ? 0.45 : 0.62))
                    .allowsHitTesting(false)
            }
            TextField("", text: $model.intention, axis: style == .underline ? .vertical : .horizontal)
                .textFieldStyle(.plain)
                .foregroundStyle(justCommitted ? accent : NonnaTheme.ink)
                .lineLimit(style == .underline ? 1...3 : 1...1)
                // The text box fills the pill and takes clicks itself; a tap handler around
                // it used to swallow them, which could leave the field unclickable.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .focused($focused)
                .disabled(model.phase != .focus)
                .onSubmit { commit() }
                .onExitCommand { focused = false }
        }
    }

    /// Return: saves the intention with a glow. It never starts the timer.
    private func commit() {
        focused = false
        let hasText = !model.intention.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasText {
            model.intention = model.intention.trimmingCharacters(in: .whitespacesAndNewlines)
            model.settleTyping()
            if !reduceMotion { commits += 1 }
            justCommitted = true
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            Task {
                try? await Task.sleep(for: .seconds(1.1))
                justCommitted = false
            }
        }
        model.persistDraft()
    }

    // MARK: Styles

    private func pill(_ field: some View) -> some View {
        HStack(spacing: 10) {
            Image(systemName: justCommitted ? "checkmark.circle.fill" : "pencil.line")
                .font(.system(size: justCommitted ? 14 : 12, weight: .medium))
                .foregroundStyle(isFocused || justCommitted ? accent : NonnaTheme.secondaryInk.opacity(0.7))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16)
            field
                .font(.system(size: 15, weight: .medium))
            hint
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: 460)
        .frame(height: 46)
        // The text box is one line tall; a click anywhere else in the pill puts the caret in it.
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { focusRequests += 1 }
        .background(isFocused ? NonnaTheme.pane(NonnaTheme.paper, 0.9) : NonnaTheme.pane(NonnaTheme.raisedPaper, 0.82),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .keyframeAnimator(initialValue: 0.0, trigger: commits) { content, glow in
            content
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isFocused ? accent.opacity(0.55) : NonnaTheme.line, lineWidth: isFocused ? 1.2 : 0.8)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(accent.opacity(glow), lineWidth: 1.5)
                }
                .shadow(color: accent.opacity((isFocused ? 0.16 : 0) + 0.45 * glow), radius: 10 + 12 * glow)
        } keyframes: { _ in
            LinearKeyframe(1.0, duration: 0.06)
            CubicKeyframe(0.0, duration: 0.7)
        }
    }

    private func underline(_ field: some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                field
                    .font(.system(size: 18, weight: .medium))
                hint
            }
            ZStack(alignment: .leading) {
                Rectangle().fill(NonnaTheme.line).frame(height: 1)
                Rectangle()
                    .fill(accent)
                    .frame(height: 1.5)
                    .scaleEffect(x: focused || justCommitted ? 1 : 0, anchor: .leading)
                    .scaleEffect(x: 1, y: justCommitted ? 2 : 1)
                    .keyframeAnimator(initialValue: 0.0, trigger: commits) { bar, glow in
                        bar.shadow(color: accent.opacity(0.25 + 0.5 * glow), radius: 2 + 5 * glow)
                    } keyframes: { _ in
                        LinearKeyframe(1.0, duration: 0.05)
                        CubicKeyframe(0.0, duration: 0.5)
                    }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.15), value: focused)
        }
    }

    @ViewBuilder
    private var hint: some View {
        if isFocused, !model.intention.isEmpty {
            Text(model.typingSwitches ? "↩ Switch" : "↩ Save")
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(accent)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(accent.opacity(0.12), in: Capsule())
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
                .help(model.typingSwitches ? "Press Return to switch to this. The time so far stays with the last task." : "Press Return to save")
        }
    }
}
