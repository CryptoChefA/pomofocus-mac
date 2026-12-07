import AppKit
import SwiftUI

/// The crew's round button beside Study together. A dot shows when a friend is focusing.
struct CrewButton: View {
    let action: () -> Void
    @State private var hovering = false
    private var crew: CrewLink { CrewLink.shared }

    var body: some View {
        let inCrew = crew.isInCrew
        let focusing = CrewStrip.focusing(crew.members, now: Date()).count
        Button(action: action) {
            Image(systemName: inCrew ? "person.3.fill" : "person.3")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(inCrew ? NonnaTheme.terracotta : NonnaTheme.secondaryInk.opacity(hovering ? 1 : 0.75))
                .frame(width: 40, height: 40)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper, hovering ? 1 : 0.7), in: Circle())
                .overlay { Circle().stroke(inCrew ? NonnaTheme.terracotta.opacity(0.5) : NonnaTheme.line, lineWidth: 0.8) }
                .overlay(alignment: .topTrailing) {
                    if focusing > 0 {
                        Circle()
                            .fill(NonnaTheme.sage)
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
        .help(inCrew ? "Your crew" : "Keep a crew of friends")
        .accessibilityLabel(focusing > 0 ? "Crew, \(focusing) focusing" : "Crew")
    }
}

/// "Hana and Theo are focusing", under the timer while friends are at it.
struct CrewStrip: View {
    let action: () -> Void
    private var crew: CrewLink { CrewLink.shared }

    static func focusing(_ members: [CrewMember], now: Date) -> [CrewMember] {
        members.filter { CrewRoster.current($0, now: now) == .focusing }
    }

    static func line(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: "\(names[0]) is focusing"
        case 2: "\(names[0]) and \(names[1]) are focusing"
        default: "\(names[0]) and \(names.count - 1) others are focusing"
        }
    }

    var body: some View {
        let friends = Self.focusing(crew.members, now: Date())
        if !friends.isEmpty {
            Button(action: action) {
                HStack(spacing: 10) {
                    HStack(spacing: -6) {
                        ForEach(friends.prefix(4)) { CrewAvatar(member: $0, size: 22) }
                    }
                    Text(Self.line(friends.map(\.name)))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(NonnaTheme.ink)
                    Spacer(minLength: 0)
                    Text("Your crew")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.secondaryInk)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.8), in: Capsule())
                .overlay { Capsule().stroke(NonnaTheme.line, lineWidth: 0.8) }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A friend's initial on a colour of their own.
struct CrewAvatar: View {
    let member: CrewMember
    var size: CGFloat = 30

    private static let colors = ["E0675A", "E8A33D", "5DAA68", "3E9BC9", "7C6BE0", "D45C9E", "4FB3A9", "B07A4F"]

    var body: some View {
        // The same colour on every Mac and every launch.
        let index = member.id.uuidString.utf8.reduce(0) { $0 + Int($1) } % Self.colors.count
        let initial = member.name.first.map { String($0).uppercased() } ?? "?"
        Text(initial)
            .font(.system(size: size * 0.45, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: Self.colors[index]), in: Circle())
            .overlay { Circle().stroke(NonnaTheme.cream, lineWidth: 1.5) }
            .opacity(member.online ? 1 : 0.55)
    }
}

/// "Hana cheered you on", for a few seconds at the top of the window.
struct CheerToast: View {
    let cheer: CrewCheer
    let onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            HStack(spacing: 9) {
                Image(systemName: "hands.clap.fill")
                    .foregroundStyle(NonnaTheme.terracotta)
                Text("\(cheer.name) cheered you on")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NonnaTheme.ink)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.97), in: Capsule())
            .overlay { Capsule().stroke(NonnaTheme.line, lineWidth: 0.8) }
            .shadow(color: NonnaTheme.shadow, radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(cheer.name) cheered you on")
    }
}

/// Start or join a crew, and see everyone in it.
struct CrewSheet: View {
    let onClose: () -> Void
    @AppStorage("displayName") private var displayName = ""
    @State private var typedCode = ""
    @State private var badCode = false
    @State private var confirmsLeave = false
    @State private var copied: String?
    private var crew: CrewLink { CrewLink.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                Text(crew.isInCrew ? "Your crew" : "Crew")
                    .font(.system(size: 22, weight: .semibold))
                Text("A few friends keep one code. You see who's focusing and everyone's hours this week, and you can cheer each other on. Your crew sees your first name, your timer and your focus hours, never your tasks or notes.")
                    .font(.system(size: 12))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Text("Your name")
                    .font(.system(size: 12, weight: .medium))
                TextField("First name", text: $displayName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)
                Text("What your crew sees")
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }

            Divider().overlay(NonnaTheme.line)

            if let pending = crew.pendingCode {
                pendingRow(pending)
            }

            if let code = crew.code {
                inCrew(code)
            } else {
                notInCrew
            }

            HStack {
                if crew.isInCrew {
                    Button("Leave Crew") { confirmsLeave = true }
                        .buttonStyle(NonnaButtonStyle(prominent: false))
                }
                Spacer()
                Button("Done", action: onClose)
                    .buttonStyle(NonnaButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 480)
        .confirmationDialog("Leave your crew?", isPresented: $confirmsLeave) {
            Button("Leave Crew", role: .destructive) { crew.leave() }
        } message: {
            Text("You can join again with the code.")
        }
    }

    private func pendingRow(_ code: String) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Join the crew from your link")
                    .font(.system(size: 13, weight: .semibold))
                Text(crew.isInCrew ? "Code \(code). You'll leave your current crew." : "Code \(code).")
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Not Now") { crew.dismissPendingCode() }
                .buttonStyle(NonnaButtonStyle(prominent: false))
            Button("Join") { crew.join(code) }
                .buttonStyle(NonnaButtonStyle())
        }
        .padding(12)
        .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var notInCrew: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button("Start a Crew") { crew.create() }
                .buttonStyle(NonnaButtonStyle())
            VStack(alignment: .leading, spacing: 6) {
                Text("Have a code?")
                    .font(.system(size: 12, weight: .medium))
                HStack(spacing: 8) {
                    TextField("XXXX-XXXX", text: $typedCode)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, design: .monospaced))
                        .frame(width: 140)
                        .onSubmit(join)
                    Button("Join", action: join)
                        .buttonStyle(NonnaButtonStyle(prominent: false))
                        .disabled(typedCode.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if badCode {
                    Text("A crew code is 8 letters and numbers, like K7QM-4XRP.")
                        .font(.system(size: 11))
                        .foregroundStyle(NonnaTheme.alert)
                }
            }
        }
    }

    private func join() {
        badCode = !crew.join(typedCode)
        if !badCode { typedCode = "" }
    }

    private func inCrew(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(code)
                    .font(.system(size: 18, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                Spacer()
                copyButton("Copy Code", value: code)
                copyButton("Copy Link", value: CrewLink.joinLink(for: code))
            }
            if let problem = crew.problem {
                Text(problem)
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.alert)
            } else if !crew.connected {
                Text("Connecting to your crew")
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                roster(now: timeline.date)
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
        .buttonStyle(NonnaButtonStyle(prominent: false))
    }

    private func roster(now: Date) -> some View {
        let week = crew.weekStart
        let everyone = CrewRoster.ranked(crew.members + [crew.meAsMember].compactMap { $0 }, weekStart: week)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("This week")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
            }
            .padding(.bottom, 8)
            if everyone.count < 2 {
                Text("Nobody else yet. Send your friends the link or the code.")
                    .font(.system(size: 12))
                    .foregroundStyle(NonnaTheme.secondaryInk)
                    .padding(.bottom, 8)
            }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(everyone) { member in
                        row(member, isMe: member.id == crew.me, now: now, week: week)
                    }
                }
            }
            .frame(maxHeight: 300)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ member: CrewMember, isMe: Bool, now: Date, week: Date) -> some View {
        HStack(spacing: 12) {
            CrewAvatar(member: member)
            VStack(alignment: .leading, spacing: 1) {
                Text(isMe ? "\(member.name) (you)" : member.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NonnaTheme.ink)
                Text(Self.status(member, isMe: isMe, now: now))
                    .font(.system(size: 11))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            Spacer(minLength: 8)
            Text(CrewRoster.weekSeconds(member.status, weekStart: week).focusDurationString)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(NonnaTheme.ink)
            if !isMe {
                let cheered = crew.lastCheered[member.id].map { now.timeIntervalSince($0) < CrewRoster.cheerGap } ?? false
                Button {
                    crew.cheer(member)
                } label: {
                    Label(cheered ? "Cheered" : "Cheer", systemImage: cheered ? "hands.clap.fill" : "hands.clap")
                        .labelStyle(.iconOnly)
                        .frame(width: 18)
                }
                .buttonStyle(NonnaButtonStyle(prominent: false))
                .disabled(!crew.canCheer(member))
                .help(cheered ? "Cheered" : "Cheer \(member.name) on")
                // Away friends can't be cheered; the space stays so the hours line up.
                .opacity(member.online ? 1 : 0)
                .accessibilityHidden(!member.online)
            }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 10)
        .background(isMe ? NonnaTheme.pane(NonnaTheme.raisedPaper, 0.6) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    static func status(_ member: CrewMember, isMe: Bool, now: Date) -> String {
        switch CrewRoster.current(member, now: now) {
        case .focusing:
            if let ends = member.status.endsAt, ends > now {
                let minutes = max(1, Int((ends.timeIntervalSince(now) / 60).rounded(.up)))
                return "Focusing, \(minutes) min left"
            }
            return "Focusing"
        case .paused: return "Paused"
        case .onBreak: return "On a break"
        case .idle: return member.online || isMe ? "Here" : "Away"
        }
    }
}
