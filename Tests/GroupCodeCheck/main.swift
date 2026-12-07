import CryptoKit
import Foundation

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

let code = GroupCode.generate()
check(code.count == 9 && Array(code)[4] == "-", "a new code reads XXXX-XXXX")
check(GroupCode.normalize(code) == code, "a new code is already tidy")
check(Set((0..<50).map { _ in GroupCode.generate() }).count == 50, "new codes don't repeat")

check(GroupCode.normalize("k7qm4xrp") == "K7QM-4XRP", "case and the dash don't matter")
check(GroupCode.normalize(" K7QM - 4XRP ") == "K7QM-4XRP", "spaces don't matter")
check(GroupCode.normalize("K7QM-4XRO") == "K7QM-4XR0", "O reads as zero")
check(GroupCode.normalize("I7QM-4XRL") == "17QM-4XR1", "I and L read as one")
check(GroupCode.normalize("K7QM-4XR") == nil, "seven characters isn't a code")
check(GroupCode.normalize("K7QM-4XRPP") == nil, "nine characters isn't a code")
check(GroupCode.normalize("K7QM-4XR!") == nil, "symbols aren't codes")
check(GroupCode.normalize("K7QM-4XRU") == nil, "U is left out of codes")

let first = GroupCode.keys(for: "K7QM-4XRP")
let again = GroupCode.keys(for: "K7QM-4XRP")
let other = GroupCode.keys(for: "K7QM-4XRQ")
check(first.room == again.room, "the same code finds the same room")
check(first.room != other.room, "one character off is another room")
check(first.room.count == 64 && first.room.allSatisfy { "0123456789abcdef".contains($0) }, "the room is 64 hex characters, as the relay expects")
check(!first.room.uppercased().contains("K7QM"), "the room doesn't contain the code")

let plain = Data("{\"kind\":\"timer\"}".utf8)
let sealed = try GroupCode.seal(plain, with: first.key)
check(sealed != plain && !String(decoding: sealed, as: UTF8.self).contains("timer"), "sealed messages can't be read")
check((try? GroupCode.open(sealed, with: again.key)) == plain, "the same code opens it")
check((try? GroupCode.open(sealed, with: other.key)) == nil, "another code can't open it")
var tampered = sealed
tampered[tampered.count / 2] ^= 1
check((try? GroupCode.open(tampered, with: first.key)) == nil, "a changed message is refused")
check((try? GroupCode.seal(plain, with: first.key)) != sealed, "sealing twice looks different each time")

let start = Date()
_ = GroupCode.keys(for: "AAAA-AAAA")
let took = Date().timeIntervalSince(start)
check(took < 1, "making the keys takes under a second (took \(took))")

print("Group code checks passed (keys in \(Int(took * 1000)) ms)")
