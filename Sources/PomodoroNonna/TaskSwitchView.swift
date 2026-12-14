import SwiftUI

/// Something to switch to: an open task, something you focused on before, or a list.
struct WorkChoice: Identifiable, Equatable {
    let text: String
    var todoID: UUID?
    var listID: UUID?
    var id: String { "\(todoID?.uuidString ?? "")|\(text.lowercased())" }
}

extension AppModel {
    /// What the running block could move on to: open tasks (soonest first), then what you've
    /// focused on lately, then lists. What it's on now is left out.
    func workChoices(excluding current: String? = nil) -> [WorkChoice] {
        let lists = tasks
        let open = todos.filter { !$0.isDone && $0.id != selectedTodoID }.sorted(by: TodoItem.dueOrder)
            .map { WorkChoice(text: $0.title, todoID: $0.id, listID: $0.listID) }
        let earlier = sessions.sorted { $0.startedAt > $1.startedAt }.prefix(200).map { session in
            WorkChoice(text: session.intention.trimmingCharacters(in: .whitespacesAndNewlines),
                       listID: session.taskID.flatMap { id in lists.contains { $0.id == id } ? id : nil })
        }
        let now = (current ?? intention).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var seen: Set<String> = ["", now]
        return (open + earlier + lists.map { WorkChoice(text: $0.name, listID: $0.id) })
            .filter { seen.insert($0.text.lowercased()).inserted }
    }

    /// A short list for when nothing is typed: a few tasks, then recent work and lists.
    static func shortlist(_ choices: [WorkChoice], limit: Int = 6) -> [WorkChoice] {
        let open = choices.filter { $0.todoID != nil }.prefix(3)
        return Array((open + choices.filter { $0.todoID == nil }).prefix(limit))
    }

    func switchTask(to choice: WorkChoice) {
        switchTask(to: choice.text, listID: choice.listID ?? selectedTaskID, todoID: choice.todoID)
    }
}

/// On the Focus screen during a block: moves the rest of it to something else.
struct TaskSwitchButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { model.showsTaskSwitch = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.swap").font(.system(size: 10, weight: .semibold))
                Text("Switch task")
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(NonnaTheme.pane(NonnaTheme.paper), in: Capsule())
            .overlay { Capsule().stroke(NonnaTheme.line, lineWidth: 0.8) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Work on something else for the rest of this block (⇧⌘S)")
        .popover(isPresented: Bindable(model).showsTaskSwitch, arrowEdge: .bottom) {
            TaskSwitchPanel { model.showsTaskSwitch = false }
                .environment(model)
        }
    }
}

/// What the block was spent on before the current task, with the time on each.
struct EarlierWorkLine: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let earlier = model.earlierWork
        if model.canSwitchTask, !earlier.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Earlier in this block: \(earlier.map { "\($0.work.title) \($0.seconds.focusDurationString)" }.joined(separator: ", "))")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                if model.typedSwitch {
                    Button("Rename instead") { model.renameInstead() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NonnaTheme.terracotta)
                        .help("Same task, new name: put the earlier time under it too")
                }
            }
            .frame(maxWidth: 460)
            .transition(.opacity)
        }
    }
}

/// Type or pick what's next. The timer keeps going.
struct TaskSwitchPanel: View {
    @Environment(AppModel.self) private var model
    let close: () -> Void
    @State private var text = ""
    @State private var listID: UUID?
    /// A list picked here by hand wins over the one a suggestion came with.
    @State private var pickedList = false
    @State private var choices: [WorkChoice] = []

    private var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shown: [WorkChoice] {
        guard !typed.isEmpty else { return AppModel.shortlist(choices) }
        return Array(choices.filter { $0.text.localizedCaseInsensitiveContains(typed) }.prefix(6))
    }

    /// The choice spelled the way it's typed, so typing a task's name picks the task.
    private var match: WorkChoice? {
        ListCompletion.existing(typed, among: choices.map(\.text)).map { choices[$0] }
    }

    private var targetList: UUID? { pickedList ? listID : match?.listID ?? model.selectedTaskID }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Switch task")
                    .font(.system(size: 15, weight: .semibold))
                Text(soFar)
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            CompletingField(
                text: $text,
                placeholder: "What are you working on now?",
                font: .systemFont(ofSize: 13, weight: .medium),
                suggest: { ListCompletion.firstSuggestion(for: $0, among: choices.map(\.text)) },
                focusOnAppear: true,
                onSubmit: submit,
                onEscape: close
            )
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(NonnaTheme.sunken, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }

            if !shown.isEmpty {
                VStack(spacing: 0) {
                    ForEach(shown) { choice in
                        row(choice)
                    }
                }
            }

            HStack(spacing: 10) {
                listMenu
                Spacer(minLength: 8)
                Button("Switch", action: submit)
                    .buttonStyle(NonnaButtonStyle(prominent: true, compact: true))
                    .disabled(typed.isEmpty)
            }
        }
        .padding(16)
        .frame(width: 330)
        .foregroundStyle(NonnaTheme.ink)
        .background(NonnaTheme.paper)
        .onAppear { choices = model.workChoices() }
    }

    private var soFar: String {
        let seconds = model.currentWorkSeconds()
        let title = model.intention.isEmpty ? model.selectedTask?.name ?? "this block" : model.intention
        guard Double(seconds) >= TaskSwitch.minimumSeconds else {
            return "Less than a minute on \(title), so that time moves to the new task."
        }
        return "\(seconds.focusDurationString) stays with \(title). The timer keeps going."
    }

    private func color(_ id: UUID?) -> Color {
        model.data.tasks.first { $0.id == id }.map { NonnaTheme.taskColor(for: $0.colorHex) } ?? NonnaTheme.secondaryInk
    }

    private func row(_ choice: WorkChoice) -> some View {
        Button {
            model.switchTask(to: choice.text, listID: pickedList ? listID : choice.listID ?? model.selectedTaskID, todoID: choice.todoID)
            close()
        } label: {
            HStack(spacing: 10) {
                Circle().fill(color(choice.listID)).frame(width: 7, height: 7)
                Text(choice.text)
                    .font(.system(size: 13))
                    .lineLimit(1)
                Spacer(minLength: 8)
                if choice.todoID != nil {
                    Text("Task")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
            }
            .padding(.horizontal, 4)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var listMenu: some View {
        Menu {
            ForEach(model.tasks) { list in
                Button(list.name) {
                    listID = list.id
                    pickedList = true
                }
            }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(color(targetList)).frame(width: 7, height: 7)
                Text(model.data.tasks.first { $0.id == targetList }?.name ?? "Choose a list").lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            .font(.system(size: 12, weight: .medium))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("The list the rest of this block counts toward")
    }

    private func submit() {
        guard !typed.isEmpty else { return }
        model.switchTask(to: match?.text ?? typed, listID: targetList, todoID: match?.todoID)
        close()
    }
}

/// In the menu bar panel during a block: the same choices as a menu.
struct TaskSwitchMenu: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            ForEach(AppModel.shortlist(model.workChoices(), limit: 8)) { choice in
                Button(choice.text) { model.switchTask(to: choice) }
            }
            Divider()
            Button("Something Else…") { model.openTaskSwitch() }
        } label: {
            HStack(spacing: 5) {
                Text("Switch task")
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(NonnaTheme.secondaryInk)
            .frame(height: 20)
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Work on something else for the rest of this block")
    }
}

extension AppModel {
    /// Brings up the Focus screen with Switch task open.
    func openTaskSwitch() {
        guard canSwitchTask else { return }
        NSApp.activate()
        NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        focusScreenRequest += 1
        // The Focus screen has to be up before its popover can open.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            showsTaskSwitch = canSwitchTask
        }
    }
}
