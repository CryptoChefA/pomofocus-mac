import AVFoundation

/// Keeps every timelapse short. The camera keeps a frame every few seconds, so a long
/// session would make a long video. Once the session ends, a video over 20 seconds is
/// written again with evenly spaced frames, so any length of session plays in 20 seconds,
/// plus the end card.
enum TimelapseShortener {
    static let framesPerSecond: Int32 = 30
    /// 20 seconds of focus, before the end card.
    static let longest = 20 * Int(framesPerSecond)

    private static let queue = DispatchQueue(label: "org.pomodorononna.timelapse.shorten", qos: .utility)

    /// Which of `kept` frames stay: evenly spaced, with the first and last always in.
    static func chosen(from kept: Int) -> [Int] {
        guard kept > longest else { return Array(0..<max(0, kept)) }
        return (0..<longest).map { Int((Double($0) * Double(kept - 1) / Double(longest - 1)).rounded()) }
    }

    /// Replaces the movie with a shorter one, off the main thread. `kept` is how many
    /// frames came from the camera; any after those are the end card. If anything goes
    /// wrong the movie is left as it was.
    static func shorten(_ url: URL, kept: Int, completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { completion(rewrite(url, kept: kept)) }
    }

    static func rewrite(_ url: URL, kept: Int) -> Bool {
        guard kept > longest else { return false }
        let fm = FileManager.default
        // The dot keeps it out of the gallery while it's being written.
        let temporary = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent)")
        try? fm.removeItem(at: temporary)
        guard write(from: url, kept: kept, to: temporary), fm.fileExists(atPath: url.path) else {
            try? fm.removeItem(at: temporary)
            return false
        }
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: temporary.path)
        do {
            _ = try fm.replaceItemAt(url, withItemAt: temporary)
            // Replacing keeps the old file's permissions, so only this user can open it either way.
            try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch {
            try? fm.removeItem(at: temporary)
            return false
        }
    }

    private static func write(from url: URL, kept: Int, to target: URL) -> Bool {
        let asset = AVURLAsset(url: url)
        guard let track = firstVideoTrack(of: asset),
              let reader = try? AVAssetReader(asset: asset),
              let writer = try? AVAssetWriter(outputURL: target, fileType: .mov) else { return false }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { return false }
        reader.add(output)
        guard reader.startReading() else { return false }

        let stay = chosen(from: kept)
        var next = 0
        var index = 0
        var written: Int64 = 0
        var end: Int64 = 0
        var input: AVAssetWriterInput?
        var adaptor: AVAssetWriterInputPixelBufferAdaptor?
        var failed = false

        while !failed, let sample = output.copyNextSampleBuffer() {
            autoreleasepool {
                guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
                defer { index += 1 }
                let at: Int64
                if index < kept {
                    guard next < stay.count, stay[next] == index else { return }
                    next += 1
                    at = written
                    written += 1
                } else {
                    // The end card keeps its place after the last camera frame.
                    let time = CMSampleBufferGetPresentationTimeStamp(sample)
                    at = written + Int64((time.seconds * Double(framesPerSecond)).rounded()) - Int64(kept)
                    guard at >= end else { return }
                }
                if input == nil {
                    let made = videoInput(for: writer, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
                    made.expectsMediaDataInRealTime = false
                    adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: made, sourcePixelBufferAttributes: nil)
                    guard writer.canAdd(made) else { failed = true; return }
                    writer.add(made)
                    guard writer.startWriting() else { failed = true; return }
                    writer.startSession(atSourceTime: .zero)
                    input = made
                }
                while input?.isReadyForMoreMediaData == false, writer.status == .writing { usleep(2_000) }
                guard writer.status == .writing,
                      adaptor?.append(buffer, withPresentationTime: CMTime(value: at, timescale: framesPerSecond)) == true else {
                    failed = true
                    return
                }
                end = at + 1
            }
        }
        guard !failed, reader.status == .completed, next == stay.count, let input else {
            reader.cancelReading()
            if writer.status == .writing { writer.cancelWriting() }
            return false
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: end, timescale: framesPerSecond))
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return writer.status == .completed
    }

    private static func firstVideoTrack(of asset: AVURLAsset) -> AVAssetTrack? {
        final class Box: @unchecked Sendable { var track: AVAssetTrack? }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        asset.loadTracks(withMediaType: .video) { tracks, _ in
            box.track = tracks?.first
            done.signal()
        }
        done.wait()
        return box.track
    }

    // MARK: Encoding

    /// HEVC at a fixed quality: full 1080p at about a sixth of the size of H.264 at a
    /// fixed rate, since a desk barely changes from frame to frame. Macs without an HEVC
    /// encoder that takes a quality setting get H.264 at a modest rate.
    static func videoInput(for writer: AVAssetWriter, width: Int, height: Int) -> AVAssetWriterInput {
        let hevc = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoQualityKey: 0.55,
                AVVideoExpectedSourceFrameRateKey: framesPerSecond,
                AVVideoMaxKeyFrameIntervalKey: 150,
            ],
        ])
        if hevcAvailable, writer.canAdd(hevc) { return hevc }
        return AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(1_000_000, 2_500_000 * width * height / (1920 * 1080)),
                AVVideoExpectedSourceFrameRateKey: framesPerSecond,
                AVVideoMaxKeyFrameIntervalKey: 150,
            ],
        ])
    }

    /// Apple silicon encodes HEVC at a set quality; older Intel Macs may not.
    private static let hevcAvailable: Bool = {
        #if arch(arm64)
        true
        #else
        false
        #endif
    }()
}
