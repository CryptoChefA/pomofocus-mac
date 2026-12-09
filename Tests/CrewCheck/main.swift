import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

let me = UUID(), hana = UUID(), theo = UUID()
let now = Date(timeIntervalSince1970: 1_800_000_000)
let week = Date(timeIntervalSince1970: 1_799_600_000)
let lastWeek = week.addingTimeInterval(-7 * 86400)
func status(_ kind: CrewStatus.Kind, ends: Date? = nil, seconds: Int = 3600, start: Date = week) -> CrewStatus {
    CrewStatus(kind: kind, endsAt: ends, weekSeconds: seconds, weekStart: start)
}
func message(_ kind: CrewMessage.Kind, _ from: UUID, _ name: String = "Hana", _ s: CrewStatus? = status(.focusing)) -> CrewMessage {
    CrewMessage(kind: kind, from: from, name: name, status: s, to: nil)
}

var roster = CrewRoster.apply(message(.hello, hana), to: [], me: me, now: now)
check(roster.count == 1 && roster[0].name == "Hana" && roster[0].online, "a hello adds a friend")
roster = CrewRoster.apply(message(.status, hana, "Hana", status(.onBreak)), to: roster, me: me, now: now)
check(roster.count == 1 && roster[0].status.kind == .onBreak, "a status updates them in place")
check(CrewRoster.apply(message(.hello, me), to: roster, me: me, now: now) == roster, "your own messages change nothing")
let named = CrewRoster.apply(message(.hello, theo, "  " + String(repeating: "x", count: 50)), to: [], me: me, now: now)
check(named[0].name.count == CrewRoster.maximumName, "long names are cut to 30")
check(CrewRoster.apply(message(.hello, theo, "   "), to: [], me: me, now: now)[0].name == "A friend", "a blank name shows as A friend")

let gone = CrewRoster.apply(message(.bye, hana, "Hana", nil), to: roster, me: me, now: now)
check(gone[0].online == false && gone[0].status.kind == .onBreak, "a bye marks them away and keeps their week")
check(CrewRoster.apply(message(.bye, theo, "Theo", nil), to: roster, me: me, now: now) == roster, "a bye from a stranger adds nobody")
let cheer = CrewMessage(kind: .cheer, from: hana, name: "Hana", status: nil, to: me)
check(CrewRoster.apply(cheer, to: gone, me: me, now: now)[0].online, "hearing a cheer means they're here")

check(CrewRoster.expire(roster, now: now.addingTimeInterval(24 * 60))[0].online, "24 quiet minutes is still here")
check(!CrewRoster.expire(roster, now: now.addingTimeInterval(26 * 60))[0].online, "26 is away")

check(CrewRoster.weekSeconds(status(.idle, seconds: 900), weekStart: week) == 900, "this week's focus counts")
check(CrewRoster.weekSeconds(status(.idle, seconds: 900, start: lastWeek), weekStart: week) == 0, "last week's doesn't")

var focusing = CrewRoster.apply(message(.status, hana, "Hana", status(.focusing, ends: now.addingTimeInterval(600))), to: [], me: me, now: now)
check(CrewRoster.current(focusing[0], now: now) == .focusing, "focusing with time left")
check(CrewRoster.current(focusing[0], now: now.addingTimeInterval(1000)) == .idle, "a block long past its end is over")
focusing[0].online = false
check(CrewRoster.current(focusing[0], now: now) == .idle, "someone away isn't focusing")
let paused = CrewRoster.apply(message(.status, hana, "Hana", status(.paused, ends: now)), to: [], me: me, now: now)
check(CrewRoster.current(paused[0], now: now.addingTimeInterval(3600)) == .paused, "a pause has no end to pass")

let ranked = CrewRoster.ranked([
    CrewMember(id: hana, name: "Hana", status: status(.idle, seconds: 3600), lastHeard: now, online: true),
    CrewMember(id: theo, name: "Theo", status: status(.idle, seconds: 7200), lastHeard: now, online: false),
    CrewMember(id: me, name: "Ada", status: status(.idle, seconds: 3600), lastHeard: now, online: true),
    CrewMember(id: UUID(), name: "Bo", status: status(.idle, seconds: 99999, start: lastWeek), lastHeard: now, online: true),
], weekStart: week)
check(ranked.map(\.name) == ["Theo", "Ada", "Hana", "Bo"], "most this week first, ties by name, old weeks last")

check(CrewRoster.canCheer(lastCheer: nil, now: now), "the first cheer goes")
check(!CrewRoster.canCheer(lastCheer: now.addingTimeInterval(-300), now: now), "not twice in five minutes")
check(CrewRoster.canCheer(lastCheer: now.addingTimeInterval(-601), now: now), "again after ten")

let encoded = try! JSONEncoder().encode(message(.status, hana))
check((try? JSONDecoder().decode(CrewMessage.self, from: encoded)) == message(.status, hana), "messages survive the trip")

// Inviting the crew to a study session.
var inSession = status(.focusing, ends: now.addingTimeInterval(600))
inSession.groupCode = "K7QM-4XRP"
var invite = message(.invite, hana, "Hana", inSession)
invite.code = "K7QM-4XRP"
let invited = CrewRoster.apply(invite, to: [], me: me, now: now)
check(invited.first?.status.groupCode == "K7QM-4XRP", "an invite carries the session with it")
let ask = CrewInvite(from: hana, name: "Hana", code: "K7QM-4XRP", at: now)
check(CrewRoster.inviteIsOpen(ask, members: invited, mySession: nil, now: now), "an invite is open while Hana is in that session")
check(!CrewRoster.inviteIsOpen(ask, members: invited, mySession: "K7QM-4XRP", now: now), "and closes once you're in it")
check(!CrewRoster.inviteIsOpen(ask, members: invited, mySession: nil, now: now.addingTimeInterval(3601)), "or after an hour")
let movedOn = CrewRoster.apply(message(.status, hana, "Hana", status(.idle)), to: invited, me: me, now: now)
check(!CrewRoster.inviteIsOpen(ask, members: movedOn, mySession: nil, now: now), "or when Hana's session is over")
check(CrewRoster.joinableSession(invited[0], mySession: nil, now: now) == "K7QM-4XRP", "a friend in a session can be joined")
check(CrewRoster.joinableSession(invited[0], mySession: "K7QM-4XRP", now: now) == nil, "but not the one you're in")
var awayInSession = invited[0]; awayInSession.online = false
check(CrewRoster.joinableSession(awayInSession, mySession: nil, now: now) == nil, "or a friend who's away")
let oldStatus = Data(#"{"kind":"focusing","weekSeconds":60,"weekStart":0}"#.utf8)
check((try? JSONDecoder().decode(CrewStatus.self, from: oldStatus))?.groupCode == nil, "an older Mac's status still reads")
let futureKind = Data(#"{"kind":"wave","from":"\#(hana.uuidString)","name":"Hana"}"#.utf8)
check((try? JSONDecoder().decode(CrewMessage.self, from: futureKind)) == nil, "a kind this version doesn't know is dropped")

// Crews and study groups with the same code never share a room or a key.
let group = GroupCode.keys(for: "K7QM-4XRP")
let crew = GroupCode.keys(for: "K7QM-4XRP", purpose: .crew)
check(group.room != crew.room, "a crew code and a group code make different rooms")
let sealed = try! GroupCode.seal(Data("hi".utf8), with: crew.key)
check((try? GroupCode.open(sealed, with: group.key)) == nil, "a group's key can't open a crew's message")
check((try? GroupCode.open(sealed, with: crew.key)) == Data("hi".utf8), "the crew's key can")

print("Crew checks passed")
