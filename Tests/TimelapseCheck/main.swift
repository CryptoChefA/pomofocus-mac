import AVFoundation
import Foundation

// Long sessions are shortened to 20 seconds plus the end card; short ones are left alone.
func check(_ condition: Bool, _ message: String) {
    guard condition else { print("FAILED: \(message)"); exit(1) }
}

let longest = TimelapseShortener.longest
check(longest == 600, "20 seconds at 30 frames a second")
check(TimelapseShortener.chosen(from: 300) == Array(0..<300), "a short session keeps every frame")
check(TimelapseShortener.chosen(from: longest).count == longest, "exactly 20 seconds keeps every frame")
for kept in [601, 900, 1712, 2160, 5760] {
    let stay = TimelapseShortener.chosen(from: kept)
    check(stay.count == longest && stay.first == 0 && stay.last == kept - 1, "\(kept) frames: 600 stay, ends included")
    let gaps = zip(stay, stay.dropFirst()).map { $1 - $0 }
    check(gaps.min()! >= 1 && gaps.max()! - gaps.min()! <= 1, "\(kept) frames: evenly spaced")
}

let folder = FileManager.default.temporaryDirectory.appendingPathComponent("timelapse-check-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }

/// A movie whose picture brightens steadily from 40 to 200, then a 2-second card at 230.
func makeMovie(kept: Int, card: Bool, name: String) -> URL {
    let url = folder.appendingPathComponent(name)
    let writer = try! AVAssetWriter(outputURL: url, fileType: .mov)
    let input = TimelapseShortener.videoInput(for: writer, width: 640, height: 360)
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)
    func add(_ level: Int, at frame: Int) {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &made)
        let buffer = made!
        CVPixelBufferLockBaseAddress(buffer, [])
        memset(CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!, Int32(level), CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) * 360)
        memset(CVPixelBufferGetBaseAddressOfPlane(buffer, 1)!, 128, CVPixelBufferGetBytesPerRowOfPlane(buffer, 1) * 180)
        CVPixelBufferUnlockBaseAddress(buffer, [])
        while !input.isReadyForMoreMediaData { usleep(1_000) }
        check(adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)), "test movie frame \(frame)")
    }
    for i in 0..<kept { autoreleasepool { add(40 + 160 * i / max(1, kept - 1), at: i) } }
    if card { add(230, at: kept); add(230, at: kept + 59) }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTime(value: Int64(kept + (card ? 60 : 0)), timescale: 30))
    let done = DispatchSemaphore(value: 0)
    writer.finishWriting { done.signal() }
    done.wait()
    return url
}

/// Every frame's time and brightness, and the movie's length.
func read(_ url: URL) async throws -> (frames: [(Double, Int)], seconds: Double) {
    let asset = AVURLAsset(url: url)
    let track = try await asset.loadTracks(withMediaType: .video).first!
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
    ])
    reader.add(output)
    reader.startReading()
    var frames: [(Double, Int)] = []
    while let sample = output.copyNextSampleBuffer() {
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        let row = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let luma = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)!.load(fromByteOffset: 180 * row + 320, as: UInt8.self)
        CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
        frames.append((CMSampleBufferGetPresentationTimeStamp(sample).seconds, Int(luma)))
    }
    return (frames, try await asset.load(.duration).seconds)
}

let long = makeMovie(kept: 2880, card: true, name: "long.mov")
let before = try await read(long)
check(abs(before.seconds - 98) < 0.1, "4 hours starts as 98 seconds, was \(before.seconds)")
check(TimelapseShortener.rewrite(long, kept: 2880), "the long movie was shortened")
let after = try await read(long)
check(abs(after.seconds - 22) < 0.1, "4 hours plays in 22 seconds, was \(after.seconds)")
check(after.frames.count == 602, "600 frames and the card, was \(after.frames.count)")
check(abs(after.frames[0].1 - 40) < 6, "starts at the first frame, was \(after.frames[0].1)")
check(abs(after.frames[300].1 - 120) < 6, "halfway is halfway through, was \(after.frames[300].1)")
check(abs(after.frames[599].1 - 200) < 6, "ends at the last frame, was \(after.frames[599].1)")
check(abs(after.frames[600].0 - 20) < 0.02 && abs(after.frames[600].1 - 230) < 6, "the card comes up at 20 seconds")
let mode = try FileManager.default.attributesOfItem(atPath: long.path)[.posixPermissions] as? Int
check(mode == 0o600, "only this user can open it")
check(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["long.mov"], "nothing is left behind")

let noCard = makeMovie(kept: 900, card: false, name: "long.mov.2.mov")
check(TimelapseShortener.rewrite(noCard, kept: 900), "shortened without a card")
let plain = try await read(noCard)
check(abs(plain.seconds - 20) < 0.1 && plain.frames.count == 600, "20 seconds without a card, was \(plain.seconds)")

let short = makeMovie(kept: 300, card: true, name: "short.mov")
let bytes = try Data(contentsOf: short)
check(!TimelapseShortener.rewrite(short, kept: 300), "a short movie isn't rewritten")
check(try Data(contentsOf: short) == bytes, "a short movie is left as it was")

let broken = folder.appendingPathComponent("broken.mov")
try Data("not a movie".utf8).write(to: broken)
check(!TimelapseShortener.rewrite(broken, kept: 900), "a broken file isn't replaced")
check(try Data(contentsOf: broken) == Data("not a movie".utf8), "a broken file is left as it was")

// The line marks where each block ended, and the marks sit on it.
var trace = FocusTrace()
trace.add(wall: 0, focus: 0, afterGap: false, block: 2)
trace.add(wall: 1500, focus: 1500, afterGap: false, block: 2)
check(trace.shape.ends.isEmpty, "no mark while the first filmed block runs")
trace.add(wall: 1800, focus: 1505, afterGap: true, block: 3)
trace.add(wall: 3300, focus: 3005, afterGap: false, block: 3)
trace.add(wall: 3305, focus: 3010, afterGap: false, block: 4)
trace.add(wall: 4805, focus: 4510, afterGap: false, block: 4)
let shape = trace.shape
check(shape.ends.count == 2, "two blocks ended, was \(shape.ends.count)")
check(shape.ends[0] == CGPoint(x: 1500, y: 1500) && shape.points.contains(shape.ends[0]), "the first mark is where the break starts")
// The 295 s break is widened to a tenth of the session, which moves the second mark along.
check(abs(shape.ends[1].x - (3300 + 480.5 - 295)) < 0.01 && shape.ends[1].y == 3005, "a skipped break's mark sits on the climb, was \(shape.ends[1])")
check(shape.points.map(\.x) == shape.points.map(\.x).sorted(), "the line never runs backwards")

// The clock moves in five-minute steps; the card's hours are exact.
var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "en_US"))
style.timeZone = TimeZone(identifier: "America/Edmonton")!
func plain(_ s: String) -> String { String(s.map { $0.isWhitespace ? " " : $0 }) }
func at(_ hour: Int, _ minute: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = style.timeZone
    return calendar.date(from: DateComponents(year: 2026, month: 3, day: 4, hour: hour, minute: minute, second: 59))!
}
check(plain(TimelapseClock.text(at(14, 44), style: style)) == "2:40 PM", "2:44 shows as 2:40")
check(plain(TimelapseClock.text(at(14, 45), style: style)) == "2:45 PM", "2:45 shows as 2:45")
check(plain(TimelapseClock.range(at(14, 11), at(18, 47), style: style)) == "2:11 to 6:47 PM", "PM is said once")
check(plain(TimelapseClock.range(at(10, 5), at(13, 0), style: style)) == "10:05 AM to 1:00 PM", "AM and PM are both said")
style.locale = Locale(identifier: "en_GB")
let british = plain(TimelapseClock.range(at(9, 5), at(13, 0), style: style))
check(british == "09:05 to 13:00" || british == "9:05 to 13:00", "24-hour clocks have no AM or PM, was \(british)")

print("Timelapse checks passed")
