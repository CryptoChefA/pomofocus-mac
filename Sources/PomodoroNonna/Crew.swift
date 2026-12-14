import Foundation

/// A crew: a few friends who keep one code, see who's focusing right now and everyone's
/// hours this week, cheer each other on and join each other's study sessions. Messages go through the same relay as
/// online study groups, sealed with a key made from the crew code. Nothing is stored on
/// the relay, so you see a friend while their Pomofocus is open, and their last week's
/// total after that.

/// What one Mac tells its crew about itself.
struct CrewStatus: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case focusing, paused, onBreak, idle
    }

    var kind: Kind
    /// When the focus block or break ends, if it's counting down.
    var endsAt: Date?
    /// Focus so far this week.
    var weekSeconds: Int
    /// The first moment of the week `weekSeconds` belongs to.
    var weekStart: Date
    /// The code of the online study session this friend is in, so the crew can join it.
    /// Older versions leave it out.
    var groupCode: String? = nil
    /// Their rank this season, as a step on the ladder. Left out before placement, with
    /// ranks turned off, and by older versions.
    var rank: Int? = nil
    /// The pack colours on their emblem, if they use any.
    var look: String? = nil
}

struct CrewMessage: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        /// Just arrived: everyone answers with their status.
        case hello
        case status
        case cheer
        /// "Come and study with me", with the session's code. Older versions ignore it.
        case invite
        /// Leaving for now (quitting or going to sleep).
        case bye
    }

    var kind: Kind
    var from: UUID
    var name: String
    var status: CrewStatus?
    /// Who a cheer is for.
    var to: UUID?
    /// With `invite`: the study session's code.
    var code: String? = nil
}

/// A friend asked you to join their study session.
struct CrewInvite: Equatable, Sendable {
    var from: UUID
    var name: String
    var code: String
    var at: Date
}

struct CrewMember: Codable, Identifiable, Equatable, Sendable {
    var id: UUID
    var name: String
    var status: CrewStatus
    var lastHeard: Date
    var online: Bool
}

enum CrewRoster {
    /// Friends who've gone quiet this long are shown as away.
    static let quietLimit: TimeInterval = 25 * 60
    /// The shortest wait between two cheers to the same friend.
    static let cheerGap: TimeInterval = 10 * 60
    static let maximumName = 30

    /// The roster after a message. Your own messages and ones without a status change
    /// nothing, except a bye, which marks that friend away.
    static func apply(_ message: CrewMessage, to members: [CrewMember], me: UUID, now: Date) -> [CrewMember] {
        guard message.from != me else { return members }
        var result = members
        let name = String(message.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumName))
        let index = result.firstIndex { $0.id == message.from }
        switch message.kind {
        case .bye:
            if let index {
                result[index].online = false
                result[index].lastHeard = now
                if let status = message.status { result[index].status = status }
            }
        case .hello, .status, .cheer, .invite:
            guard let status = message.status else {
                if let index { result[index].lastHeard = now; result[index].online = true }
                return result
            }
            let member = CrewMember(id: message.from, name: name.isEmpty ? "A friend" : name, status: status,
                                    lastHeard: now, online: true)
            if let index { result[index] = member } else { result.append(member) }
        }
        return result
    }

    /// Marks friends away when they haven't been heard from in a while.
    static func expire(_ members: [CrewMember], now: Date) -> [CrewMember] {
        members.map { member in
            var member = member
            if member.online, now.timeIntervalSince(member.lastHeard) > quietLimit { member.online = false }
            return member
        }
    }

    /// A member's focus for the week starting at `weekStart`: zero if what they last sent
    /// was for an earlier week.
    static func weekSeconds(_ status: CrewStatus, weekStart: Date) -> Int {
        status.weekStart == weekStart ? status.weekSeconds : 0
    }

    /// What a friend is doing as far as we can tell: someone away isn't focusing, and a
    /// block that should have ended by now has.
    static func current(_ member: CrewMember, now: Date) -> CrewStatus.Kind {
        guard member.online else { return .idle }
        if let ends = member.status.endsAt, ends < now.addingTimeInterval(-120), member.status.kind != .paused { return .idle }
        return member.status.kind
    }

    /// Everyone, most focus this week first; ties go by name.
    static func ranked(_ members: [CrewMember], weekStart: Date) -> [CrewMember] {
        members.sorted {
            let a = weekSeconds($0.status, weekStart: weekStart), b = weekSeconds($1.status, weekStart: weekStart)
            return a != b ? a > b : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// An invite stays up for an hour, until you're in that session, or until the friend
    /// who sent it is somewhere else.
    static let inviteLife: TimeInterval = 60 * 60

    static func inviteIsOpen(_ invite: CrewInvite, members: [CrewMember], mySession: String?, now: Date) -> Bool {
        guard now.timeIntervalSince(invite.at) < inviteLife, mySession != invite.code else { return false }
        guard let sender = members.first(where: { $0.id == invite.from }) else { return true }
        return sender.online && sender.status.groupCode == invite.code
    }

    /// The session you could join with this friend: they're here, in one, and it isn't yours.
    static func joinableSession(_ member: CrewMember, mySession: String?, now: Date) -> String? {
        guard member.online, let code = member.status.groupCode, code != mySession else { return nil }
        return code
    }

    static func canCheer(lastCheer: Date?, now: Date) -> Bool {
        guard let lastCheer else { return true }
        return now.timeIntervalSince(lastCheer) >= cheerGap
    }
}
