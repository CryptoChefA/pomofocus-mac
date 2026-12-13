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

print("Timelapse checks passed")
