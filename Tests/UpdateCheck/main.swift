import Foundation

// Checks the download wording, and that a small update is completed only with sounds that
// are identical to the ones the new version was signed with.

func check(_ ok: Bool, _ what: String) {
    print("\(ok ? "ok  " : "FAIL") \(what)")
    if !ok { exit(1) }
}

check(DownloadAmount(received: 8_200_000, total: 27_151_556).label == "8 of 27 MB", "a large download in whole megabytes")
check(DownloadAmount(received: 2_400_000, total: 6_100_000).label == "2.4 of 6.1 MB", "a small one with a decimal")
check(DownloadAmount(received: 2_400_000, total: 0).label == "2.4 MB", "an unknown size shows only what has arrived")
check(DownloadAmount(received: 5, total: 0).fraction == 0 && DownloadAmount(received: 9, total: 6).fraction == 1, "the bar stays between empty and full")

let files = FileManager.default
let root = files.temporaryDirectory.appendingPathComponent("UpdateCheck-\(UUID().uuidString)")
defer { try? files.removeItem(at: root) }

@discardableResult
func codesign(_ arguments: String...) -> Bool {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
    process.arguments = arguments
    process.standardError = FileHandle.nullDevice
    try! process.run()
    process.waitUntilExit()
    return process.terminationStatus == 0
}

func makeApp(_ name: String, sounds: [String: String]) -> URL {
    let app = root.appendingPathComponent(name).appendingPathComponent("Sample.app")
    let contents = app.appendingPathComponent("Contents")
    try! files.createDirectory(at: contents.appendingPathComponent("Resources"), withIntermediateDirectories: true)
    try! files.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
    try! files.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[0]), to: contents.appendingPathComponent("MacOS/Sample"))
    let info: [String: Any] = ["CFBundleIdentifier": "org.example.sample", "CFBundleExecutable": "Sample", "CFBundlePackageType": "APPL"]
    try! PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
    try! Data("picture".utf8).write(to: contents.appendingPathComponent("Resources/city.png"))
    for (sound, text) in sounds { try! Data(text.utf8).write(to: contents.appendingPathComponent("Resources/\(sound)")) }
    check(codesign("--force", "--sign", "-", app.path), "signed \(name)")
    return app
}

func without(_ sounds: [String], _ app: URL, as name: String) -> URL {
    let copy = root.appendingPathComponent(name).appendingPathComponent("Sample.app")
    try! files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
    try! files.copyItem(at: app, to: copy)
    for sound in sounds { try! files.removeItem(at: copy.appendingPathComponent("Contents/Resources/\(sound)")) }
    return copy
}

let installed = makeApp("installed", sounds: ["rain.m4a": "rain", "ocean.m4a": "ocean", "old.m4a": "old"])
let new = makeApp("new", sounds: ["rain.m4a": "rain", "ocean.m4a": "ocean", "bell.m4a": "bell"])

let small = without(["rain.m4a", "ocean.m4a"], new, as: "small")
check(!codesign("--verify", "--deep", "--strict", small.path), "a small update on its own fails the signature check")
check(SmallUpdate.restoreSounds(in: small, from: installed), "its sounds come from the installed app")
check(codesign("--verify", "--deep", "--strict", small.path), "the completed app passes the signature check")
check(files.contentsEqual(atPath: small.path, andPath: new.path), "and is the same as the full download")

let needsNew = without(["rain.m4a", "bell.m4a"], new, as: "needsNew")
check(!SmallUpdate.restoreSounds(in: needsNew, from: installed), "a sound this Mac doesn't have means the full download")

let changed = makeApp("changed", sounds: ["rain.m4a": "heavier rain"])
check(!SmallUpdate.restoreSounds(in: without(["rain.m4a"], changed, as: "needsChanged"), from: installed), "so does a sound that has changed")

check(!SmallUpdate.restoreSounds(in: root.appendingPathComponent("missing"), from: installed), "an unreadable app is refused")

let noon = Date(timeIntervalSince1970: 1_790_000_000)
let quiet = QuietUpdate(isOn: true, timing: false, inGroup: false, inUse: false, inFront: false, untouched: 300, lastFailure: nil)
func may(_ change: (inout QuietUpdate) -> Void) -> Bool { var state = quiet; change(&state); return state.mayInstall(now: noon) }
check(may { _ in }, "an update installs itself on a Mac nobody is using")
check(!may { $0.isOn = false }, "never with the switch off")
check(!may { $0.timing = true }, "never during a block, a pause or a break")
check(!may { $0.inGroup = true }, "never in a group session")
check(!may { $0.inUse = true }, "never while Pomofocus is in use")
check(!may { $0.untouched = 30 }, "never while someone is at the Mac")
check(!may { $0.inFront = true }, "a few minutes isn't enough with Pomofocus in front")
check(may { $0.inFront = true; $0.untouched = 900 }, "a quarter of an hour is")
check(!may { $0.lastFailure = noon.addingTimeInterval(-3600) }, "a version that failed waits a day")
check(may { $0.lastFailure = noon.addingTimeInterval(-90_000) }, "then tries again")
print("Update checks passed")
