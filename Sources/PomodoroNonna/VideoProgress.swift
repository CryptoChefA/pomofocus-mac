import AVFoundation
import SwiftUI

/// Where a playing movie is. The small views below read it, so nothing around them redraws.
@MainActor @Observable
final class VideoClock {
    var time = 0.0
    var duration = 0.0
    private(set) var isScrubbing = false
    @ObservationIgnored weak var player: AVPlayer?

    var fraction: Double { duration > 0 ? min(1, max(0, time / duration)) : 0 }

    /// Moves to a point in the movie, 0...1, and holds there until `endScrub`.
    func scrub(to fraction: Double) {
        guard duration > 0, let player else { return }
        if !isScrubbing {
            isScrubbing = true
            player.pause()
        }
        // Just short of the end, so the loop doesn't start over under the pointer.
        time = min(duration - 0.05, max(0, fraction * duration))
        let near = CMTime(value: 1, timescale: 30)
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: near, toleranceAfter: near)
    }

    func endScrub() {
        guard isScrubbing else { return }
        isScrubbing = false
        player?.play()
    }

    static func text(_ seconds: Double) -> String {
        let whole = max(0, Int(seconds))
        return "\(whole / 60):" + String(format: "%02d", whole % 60)
    }
}

/// "0:07 / 0:20".
struct VideoTimeText: View {
    let clock: VideoClock
    /// Used until the movie has loaded.
    var duration = 0.0

    var body: some View {
        let length = (clock.duration > 0 ? clock.duration : duration).rounded()
        Text("\(VideoClock.text(min(clock.time, length))) / \(VideoClock.text(length))").monospacedDigit()
    }
}

/// A thin line along the bottom of a playing tile.
struct VideoProgressLine: View {
    let clock: VideoClock

    var body: some View {
        Rectangle()
            .fill(.black.opacity(0.4))
            .overlay {
                Rectangle().fill(NonnaTheme.terracotta).scaleEffect(x: clock.fraction, anchor: .leading)
            }
            .frame(height: 4)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// A bar to see and drag a movie's position, with the time beside it.
struct VideoScrubber: View {
    let clock: VideoClock
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 12) {
            GeometryReader { proxy in
                let width = proxy.size.width, active = hovering || clock.isScrubbing
                ZStack(alignment: .leading) {
                    Capsule().fill(NonnaTheme.ink.opacity(0.16)).frame(height: 5)
                    Capsule().fill(NonnaTheme.terracotta).frame(width: max(5, width * clock.fraction), height: 5)
                    Circle()
                        .fill(NonnaTheme.ink)
                        .frame(width: 13, height: 13)
                        .scaleEffect(active ? 1.15 : 1)
                        .offset(x: (width - 13) * clock.fraction)
                        .animation(NonnaMotion.quick, value: active)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { clock.scrub(to: $0.location.x / max(1, width)) }
                        .onEnded { _ in clock.endScrub() }
                )
            }
            .frame(height: 20)
            .onHover { hovering = $0 }
            VideoTimeText(clock: clock)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize()
        }
        // Holds its place while the movie is still being saved.
        .opacity(clock.duration > 0 ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position in the video")
        .accessibilityValue("\(VideoClock.text(clock.time)) of \(VideoClock.text(clock.duration.rounded()))")
        .accessibilityAdjustableAction { direction in
            guard clock.duration > 0 else { return }
            clock.scrub(to: (clock.time + (direction == .increment ? 1 : -1)) / clock.duration)
            clock.endScrub()
        }
    }
}
