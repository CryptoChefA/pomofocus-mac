import AppKit
import SwiftUI

/// Study together and your crew in one place. Start a session and your crew gets an invite;
/// friends join it online, or nearby without internet, and their timers follow yours.
struct StudyTogetherSheet: View {
    @Environment(AppModel.self) private var model
    @AppStorage("displayName") private var displayName = ""
    @State private var typedCode = ""
    @State private var copied: String?
    let onClose: () -> Void
    private var group: StudyGroup { StudyGroup.shared }
    private var crew: CrewLink { CrewLink.shared }
    private static let small = NonnaButtonStyle(prominent: false, compact: true)

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("Study together")
                        .font(.system(size: 18, weight: .semibold))
                    Spacer()
                    Text("Your name")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                    TextField("First name", text: $displayName)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 130)
                        .disabled(group.isInGroup)
                }

                if let invite = crew.invite {
                    joinRow(title: "\(invite.name) wants to study together",
                            icon: "person.2.fill",
                            notNow: { crew.dismissInvite() },
                            join: { group.stopLooking(); crew.acceptInvite() })
                        .help("Your timer follows theirs. Anything you're timing now is saved first.")
                }

                switch group.role {
                case .none:
                    notInGroup
                case .hosting:
                    hosting
                case let .joining(host):
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Joining \(host)'s session…")
                            .font(.system(size: 13, weight: .medium))
                    }
                case let .following(host):
                    following(host: host)
                }

                if let problem = group.lastProblem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().overlay(NonnaTheme.line)

                CrewSection()
            }
            .padding(22)

            Divider().overlay(NonnaTheme.line)
            HStack {
                Text("Friends see your first name, timer and focus hours.")
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                Spacer()
                Button("Done") { onClose() }
                    .buttonStyle(Self.small)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
        }
        .frame(width: 500)
        .background(NonnaTheme.cream)
        .onAppear { group.startLooking() }
        .onDisappear {
            // Looking costs battery; a join in progress still needs it.
            if case .joining = group.role { return }
            group.stopLooking()
        }
    }

    private func joinRow(title: String, icon: String,
                         notNow: @escaping () -> Void, join: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(NonnaTheme.terracotta)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
            Spacer(minLength: 8)
            Button("Not Now", action: notNow)
                .buttonStyle(Self.small)
            Button("Join", action: join)
                .buttonStyle(NonnaButtonStyle(compact: true))
        }
        .padding(10)
        .background(NonnaTheme.terracotta.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(NonnaTheme.terracotta.opacity(0.35), lineWidth: 0.8) }
    }

    @ViewBuilder
    private var notInGroup: some View {
        if let code = group.pendingCode {
            joinRow(title: "Join session \(code) from your link",
                    icon: "link",
                    notNow: { group.dismissPendingCode() },
                    join: { group.stopLooking(); group.joinOnline(code: code) })
        }
        HStack(spacing: 8) {
            Button("Start a Session") {
                group.stopLooking()
                group.startOnlineHosting()
                crew.inviteCrew()
            }
            .buttonStyle(NonnaButtonStyle(compact: true))
            .help(crew.isInCrew ? "Your crew gets an invite, and anyone with the code can join" : "Friends join with the code or a link")
            Spacer(minLength: 12)
            TextField("Session code", text: $typedCode)
                .textFieldStyle(.roundedBorder)
                .frame(width: 120)
                .onSubmit(joinTyped)
            Button("Join", action: joinTyped)
                .buttonStyle(Self.small)
                .disabled(GroupCode.normalize(typedCode) == nil)
        }
        nearbyRows
        Button {
            group.stopLooking()
            group.startHosting()
        } label: {
            Label("Start a nearby session without internet", systemImage: "antenna.radiowaves.left.and.right")
                .font(.system(size: 11))
                .foregroundStyle(NonnaTheme.secondaryInk)
        }
        .buttonStyle(.plain)
        .help("For Macs in the same room. They connect over Bluetooth and Wi-Fi.")
    }

    private func joinTyped() {
        guard GroupCode.normalize(typedCode) != nil else { return }
        group.stopLooking()
        group.joinOnline(code: typedCode)
    }

    /// The online session's code with copy buttons, and a re-invite for the host's crew.
    @ViewBuilder
    private var codeRow: some View {
        if let code = group.onlineCode {
            HStack(spacing: 8) {
                Text(code)
                    .font(.system(size: 17, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                Spacer(minLength: 8)
                copyButton("Copy Code", value: code)
                copyButton("Copy Link", value: StudyGroup.joinLink(for: code))
                    .help("A link that opens Pomofocus and joins this session")
                if group.role == .hosting, crew.isInCrew {
                    Button("Invite Crew") { crew.inviteCrew() }
                        .buttonStyle(Self.small)
                }
            }
        }
    }

    private func copyButton(_ title: String, value: String) -> some View {
        Button(copied == title ? "Copied" : title) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
            copied = title
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                if copied == title { copied = nil }
            }
        }
        .buttonStyle(Self.small)
    }

    private func sessionHeader(_ title: String, button: String, action: @escaping () -> Void) -> some View {
        HStack {
            Label(title, systemImage: "person.2.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(NonnaTheme.terracotta)
            Spacer()
            Button(button, action: action)
                .buttonStyle(Self.small)
        }
    }

    /// The host picks the shared goal.
    private var goalPicker: some View {
        HStack {
            Text("Group goal")
                .font(.system(size: 12, weight: .medium))
                .help("Everyone's focus in the session adds up")
            Spacer()
            Stepper {
                Text(group.goalMinutes == 0 ? "Off" : "\(GroupGoal.label(seconds: group.goalMinutes * 60)) together")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .frame(minWidth: 90, alignment: .trailing)
            } onIncrement: {
                group.setGoal(minutes: GroupGoal.step(group.goalMinutes, up: true))
            } onDecrement: {
                group.setGoal(minutes: GroupGoal.step(group.goalMinutes, up: false))
            }
            .fixedSize()
        }
    }

    private var hosting: some View {
        VStack(alignment: .leading, spacing: 10) {
            sessionHeader(group.isOnline ? "You're leading a session" : "You're leading a nearby session",
                          button: "End Session") { group.leave() }
            codeRow
            Text(group.members.count <= 1
                 ? (group.isOnline ? "Waiting for friends to join." : "Waiting for friends nearby to join.")
                 : "With \(group.members.dropFirst().joined(separator: ", ")).")
                .font(.system(size: 12))
                .foregroundStyle(NonnaTheme.secondaryInk)
            if !group.olderFriends.isEmpty {
                let names = group.olderFriends.sorted().formatted(.list(type: .and))
                Label("\(names) \(group.olderFriends.count == 1 ? "needs" : "need") to update Pomofocus to get group awards.",
                      systemImage: "arrow.down.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.terracotta)
                    .fixedSize(horizontal: false, vertical: true)
            }
            goalPicker
            if group.goalMinutes > 0 { GroupGoalProgress() }
            if group.members.count <= 1, !group.nearby.isEmpty {
                // Two of you started a group: only one can lead, so offer the other.
                Text("A friend nearby started a session too. Join theirs instead?")
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                nearbyRows
            }
        }
        .onAppear { group.startLooking() }
    }

    private var nearbyRows: some View {
        ForEach(group.nearby) { nearby in
            HStack {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(NonnaTheme.terracotta)
                Text("\(nearby.hostName)'s session nearby")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Button("Join") { group.join(nearby) }
                    .buttonStyle(NonnaButtonStyle(compact: true))
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(NonnaTheme.raisedPaper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func following(host: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sessionHeader("In \(host)'s session", button: "Leave Session") { group.leave() }
            codeRow
            // What this Mac last heard, so a stuck group is easy to spot.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(heardLine(host: host, now: context.date))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            if group.goalMinutes > 0 { GroupGoalProgress() }
        }
    }
}

extension StudyTogetherSheet {
    func heardLine(host: String, now: Date) -> String {
        guard let timer = group.hostTimer, let heard = group.lastHeard else { return "Waiting to hear from \(host)…" }
        let ago = max(0, Int(now.timeIntervalSince(heard)))
        let phase = switch timer.phase {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        }
        let what: String
        switch timer.state {
        case .idle: what = "\(phase), not started"
        case .paused: what = "\(phase), paused"
        case .running:
            let left = max(0, timer.planned - Int(timer.elapsed(at: now)))
            what = "\(phase), \(left / 60):\(String(format: "%02d", left % 60)) left"
        }
        return "\(host)'s timer: \(what). Heard \(ago < 2 ? "just now" : "\(ago)s ago")."
    }
}

/// On the Focus screen while in a group: who's studying with you, and a way out.
struct StudyGroupBar: View {
    let onOpen: () -> Void
    private var group: StudyGroup { StudyGroup.shared }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.2.fill")
                .foregroundStyle(NonnaTheme.terracotta)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            Spacer()
            if group.goalMinutes > 0 {
                GroupGoalBar(progress: GroupGoal.progress(focus: group.groupFocusSeconds, goalMinutes: group.goalMinutes))
                    .frame(width: 90)
            }
            Button("Session…", action: onOpen)
                .buttonStyle(NonnaButtonStyle(prominent: false))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(NonnaTheme.terracotta.opacity(0.08))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.terracotta.opacity(0.35), lineWidth: 0.8) }
        }
    }

    private var others: [String] {
        switch group.role {
        case .hosting: Array(group.members.dropFirst())
        default: group.members
        }
    }

    private var title: String {
        switch group.role {
        case .hosting: others.isEmpty ? "Your session is open" : "Studying with \(others.joined(separator: ", "))"
        case let .following(host): "In \(host)'s session"
        case let .joining(host): "Joining \(host)'s session…"
        case .none: ""
        }
    }

    private var detail: String {
        switch group.role {
        case _ where group.goalMinutes > 0 && group.role != .none:
            GroupGoalProgress.line(group)
        case .hosting:
            if others.isEmpty {
                group.onlineCode.map { "Friends join with the code \($0)" } ?? "Friends nearby can join from Study together"
            } else {
                "You lead the timer for everyone"
            }
        case let .following(host): "\(host) leads the timer; yours follows"
        default: ""
        }
    }
}

/// Beside the mood flower at the top of the Focus screen: two people, in the accent colour
/// while you're in a group.
struct TogetherButton: View {
    let action: () -> Void
    @State private var hovering = false
    private var group: StudyGroup { StudyGroup.shared }

    var body: some View {
        let active = group.isInGroup
        let focusing = CrewStrip.focusing(CrewLink.shared.members, now: Date()).count
        let invited = CrewLink.shared.invite != nil
        Button(action: action) {
            Image(systemName: active ? "person.2.fill" : "person.2")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(active ? NonnaTheme.terracotta : NonnaTheme.secondaryInk.opacity(hovering ? 1 : 0.75))
                .frame(width: 40, height: 40)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper, hovering ? 1 : 0.7), in: Circle())
                .overlay { Circle().stroke(active ? NonnaTheme.terracotta.opacity(0.5) : NonnaTheme.line, lineWidth: 0.8) }
                .overlay(alignment: .topTrailing) {
                    // Terracotta for an invite waiting, green while a crew friend is focusing.
                    if invited || focusing > 0 {
                        Circle()
                            .fill(invited ? NonnaTheme.terracotta : NonnaTheme.sage)
                            .frame(width: 9, height: 9)
                            .overlay { Circle().stroke(NonnaTheme.cream, lineWidth: 1.5) }
                            .offset(x: -2, y: 2)
                    }
                }
                .scaleEffect(hovering ? 1.05 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(NonnaMotion.quick, value: hovering)
        .help(active ? "Your study session" : "Study together and your crew")
        .accessibilityLabel(invited ? "Study together, invite waiting" : focusing > 0 ? "Study together, \(focusing) focusing" : "Study together")
    }
}

/// How far the group is toward its shared goal.
struct GroupGoalProgress: View {
    private var group: StudyGroup { StudyGroup.shared }

    static func line(_ group: StudyGroup) -> String {
        let goal = GroupGoal.label(seconds: group.goalMinutes * 60)
        return group.goalReached
            ? "Goal reached: \(GroupGoal.label(seconds: group.groupFocusSeconds)) together"
            : "\(GroupGoal.label(seconds: group.groupFocusSeconds)) of \(goal) together"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if group.goalReached {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(NonnaTheme.terracotta)
                }
                Text(Self.line(group))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
            }
            GroupGoalBar(progress: GroupGoal.progress(focus: group.groupFocusSeconds, goalMinutes: group.goalMinutes))
        }
        .accessibilityElement(children: .combine)
    }
}

/// A thin bar in the accent colour.
struct GroupGoalBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(NonnaTheme.line)
                Capsule().fill(NonnaTheme.terracotta)
                    .frame(width: max(progress > 0 ? 4 : 0, geometry.size.width * progress))
            }
        }
        .frame(height: 5)
        .animation(.easeOut(duration: 0.4), value: progress)
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}
