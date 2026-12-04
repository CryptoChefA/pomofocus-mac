import AppKit
import AVFoundation
import QuartzCore
import SwiftUI

// The year plays in a theatre: a borderless window over the whole screen, the desktop
// blurred and dimmed behind it, the show scaled up in the middle, and fireworks over the
// top. The soundtrack sets the tempo: episodes cut on the bar and text lands on the beat.
//
// Fireworks and the slow spin of the key art are Core Animation, composited by the
// window server, so the app does little work while they run.

// MARK: - Tempo

/// Measured from each track (spectral-flux onsets, autocorrelation, then a grid search
/// for the phase; the downbeat is the beat with the most kick).
struct YearTempo: Sendable {
    let bpm: Double
    /// Seconds into the track of the first downbeat.
    let downbeat: Double

    var beat: Double { 60 / bpm }
    var bar: Double { beat * 4 }
}

/// Timing for one episode: how long until its first beat, and the step its reveals use.
struct YearTiming: Sendable {
    var offset: Double = 0.4
    /// A beat for fast tracks, half a beat for slow ones, so reveals never drag.
    var step: Double = 0.48
    var bar: Double = 1.92
    /// When counters finish and big moments hit: a downbeat at least 1.6 s in.
    var land: Double = 2.2

    func at(_ steps: Double) -> Double { offset + steps * step }
}

// MARK: - Music and clock

/// The profile's track, plus the clock everything else follows. Without a track
/// (Quiet, or a build without the music) the clock runs at 100 BPM from the wall clock.
@MainActor
final class YearMusic {
    let tempo: YearTempo
    private var player: AVAudioPlayer?
    private var pending: Task<Void, Never>?
    private let started = Date()
    private var pausedAt: Double?

    init(file: String?, tempo: YearTempo) {
        self.tempo = tempo
        guard let file, let url = Bundle.main.url(forResource: file, withExtension: "m4a") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        player?.volume = 0
        player?.prepareToPlay()
    }

    var available: Bool { player != nil }

    /// Seconds into the track (or since opening, without one).
    var time: Double {
        if let pausedAt { return pausedAt }
        if let player { return player.currentTime }
        return Date().timeIntervalSince(started)
    }

    private var duration: Double { player?.duration ?? .infinity }

    func play() {
        guard let player else { return }
        pending?.cancel()
        if !player.isPlaying { player.play() }
        player.setVolume(0.5, fadeDuration: 1.2)
    }

    func stop(over seconds: Double = 0.7) {
        guard let player else { return }
        player.setVolume(0, fadeDuration: seconds)
        pending?.cancel()
        pending = Task { [weak player] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            player?.pause()
        }
    }

    /// Pausing the show pauses the song with it, so the cuts stay on the beat.
    func hold(_ held: Bool) {
        if held {
            pausedAt = time
            player?.pause()
        } else {
            pausedAt = nil
            if let player, player.volume > 0 { player.play() }
        }
    }

    func untilNextBeat() -> Double {
        let t = time
        let next = tempo.downbeat + ((t - tempo.downbeat) / tempo.beat).rounded(.up) * tempo.beat
        let wait = next - t
        return wait < 0.06 ? wait + tempo.beat : wait
    }

    /// How long to wait so a cut at least `minimum` seconds away lands on a downbeat.
    /// Handles the loop point, where the grid starts again.
    func cutDelay(minimum: Double) -> Double {
        let t = time
        func snap(_ x: Double) -> Double {
            x <= tempo.downbeat ? tempo.downbeat : tempo.downbeat + ((x - tempo.downbeat) / tempo.bar).rounded(.up) * tempo.bar
        }
        let target = snap(t + minimum)
        if target < duration - 0.05 { return target - t }
        return (duration - t) + snap(max(0, t + minimum - duration))
    }

    /// 1 on the beat, falling away before the next.
    func pulse() -> Double {
        let phase = ((time - tempo.downbeat) / tempo.beat).truncatingRemainder(dividingBy: 1)
        return exp(-(phase < 0 ? phase + 1 : phase) * 5)
    }

    func timing() -> YearTiming {
        YearTiming(offset: untilNextBeat(), step: tempo.beat < 0.6 ? tempo.beat : tempo.beat / 2, bar: tempo.bar,
                   land: cutDelay(minimum: 1.6))
    }
}

// MARK: - Show state

/// What the whole theatre shares: the clock, the current colour, and the triggers for
/// fireworks and the flash on each cut.
@MainActor
@Observable
final class YearShow {
    var music: YearMusic?
    var timing = YearTiming()
    var accent: Color = YearLook.red
    var fireworks = 0
    var flash = 0
    /// The backdrop pulses with the music while it plays.
    var pulsing = false
    var fireworkColors: [NSColor] = [.systemRed, .white, .systemOrange]

    func burst() { fireworks += 1 }
}

// MARK: - Fireworks

/// Rockets that rise from the bottom of the screen and burst into sparks. Each change of
/// `trigger` launches one volley.
struct Fireworks: NSViewRepresentable {
    let trigger: Int
    let colors: [NSColor]

    func makeNSView(context: Context) -> FireworksView { FireworksView() }

    func updateNSView(_ view: FireworksView, context: Context) {
        if trigger != view.lastTrigger {
            if view.lastTrigger != nil { view.launch(colors: colors) }
            view.lastTrigger = trigger
        }
    }
}

final class FireworksView: NSView {
    var lastTrigger: Int?
    private let emitter = CAEmitterLayer()
    private var stop: DispatchWorkItem?

    override var isFlipped: Bool { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(emitter)
        emitter.renderMode = .additive
        emitter.emitterShape = .line
        emitter.birthRate = 0
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -10)
        emitter.emitterSize = CGSize(width: bounds.width * 0.7, height: 1)
        CATransaction.commit()
    }

    private static let dot: CGImage? = {
        let size = 24
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0)] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            context.drawRadialGradient(gradient, startCenter: CGPoint(x: 12, y: 12), startRadius: 0,
                                       endCenter: CGPoint(x: 12, y: 12), endRadius: 12, options: [])
        }
        return context.makeImage()
    }()

    func launch(colors: [NSColor]) {
        let height = max(bounds.height, 600)
        // Rockets climb to between half and most of the way up, then burst.
        let speed = sqrt(2 * 420 * height * 0.62)
        emitter.emitterCells = colors.map { color in
            let spark = CAEmitterCell()
            spark.contents = Self.dot
            spark.birthRate = 2600
            spark.lifetime = 1.6
            spark.lifetimeRange = 0.5
            spark.velocity = 210
            spark.velocityRange = 90
            spark.emissionRange = .pi * 2
            spark.yAcceleration = -160
            spark.scale = 0.22
            spark.scaleSpeed = -0.08
            spark.alphaSpeed = -0.6
            spark.color = color.cgColor
            spark.duration = 0.05

            let burst = CAEmitterCell()
            burst.birthRate = 1
            burst.lifetime = 0.06
            burst.velocity = 0
            burst.emitterCells = [spark]

            let rocket = CAEmitterCell()
            rocket.contents = Self.dot
            rocket.birthRate = 2.2
            rocket.lifetime = Float(speed / 420) * 0.98
            rocket.velocity = speed
            rocket.velocityRange = speed * 0.12
            rocket.yAcceleration = -420
            rocket.emissionLongitude = .pi / 2
            rocket.emissionRange = .pi / 9
            rocket.scale = 0.16
            rocket.color = color.cgColor
            // The burst starts as the rocket slows at the top of its climb.
            burst.beginTime = CFTimeInterval(rocket.lifetime) * 0.97
            burst.duration = 0.05
            rocket.emitterCells = [burst]
            return rocket
        }
        for (i, cell) in emitter.emitterCells!.enumerated() { cell.name = "rocket\(i)" }
        stop?.cancel()
        emitter.beginTime = CACurrentMediaTime()
        emitter.birthRate = 1
        let count = colors.count
        // Stop launching; rockets already in the air still burst (the layer's own rate scales theirs too).
        let work = DispatchWorkItem { [weak self] in
            for i in 0..<count { self?.emitter.setValue(0, forKeyPath: "emitterCells.rocket\(i).birthRate") }
        }
        stop = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }
}

// MARK: - Beat glow

/// A glow of the show's colour around the frame that swells on every beat. A repeating
/// Core Animation keyframe, phased to the song and re-synced on each cut.
struct BeatGlow: NSViewRepresentable {
    let color: NSColor
    /// Seconds per beat, or nil to hold still.
    let beat: Double?
    let untilBeat: Double
    let sync: Int

    func makeNSView(context: Context) -> BeatGlowView { BeatGlowView() }

    func updateNSView(_ view: BeatGlowView, context: Context) {
        view.configure(color: color, beat: beat, untilBeat: untilBeat, sync: sync)
    }
}

final class BeatGlowView: NSView {
    private let glow = CAGradientLayer()
    private var key: String?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        glow.opacity = 0.5
        layer?.addSublayer(glow)
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.frame = bounds
        CATransaction.commit()
    }

    func configure(color: NSColor, beat: Double?, untilBeat: Double, sync: Int) {
        let key = "\(color)|\(beat ?? 0)|\(sync)"
        guard key != self.key else { return }
        self.key = key
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.colors = [color.withAlphaComponent(0.42).cgColor, color.withAlphaComponent(0.12).cgColor, NSColor.clear.cgColor]
        glow.locations = [0, 0.45, 1]
        CATransaction.commit()
        glow.removeAnimation(forKey: "beat")
        guard let beat, beat > 0 else { return }
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [1, 0.55, 0.38]
        pulse.keyTimes = [0, 0.3, 1]
        pulse.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        pulse.duration = beat
        pulse.repeatCount = .infinity
        // Phase it so a peak falls on the next beat of the song.
        pulse.beginTime = glow.convertTime(CACurrentMediaTime(), from: nil) + untilBeat - beat
        pulse.fillMode = .backwards
        glow.add(pulse, forKey: "beat")
    }
}

// MARK: - Theatre

@MainActor
final class YearTheater {
    static let shared = YearTheater()

    private var window: YearTheaterWindow?
    private var previousPresentation: NSApplication.PresentationOptions = []
    private weak var model: AppModel?

    var isOpen: Bool { window != nil }

    func open(year: Int, model: AppModel) {
        guard window == nil else { return }
        self.model = model
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) })
            ?? NSScreen.main ?? NSScreen.screens.first else { return }
        YearLook.registerFonts()
        let window = YearTheaterWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
        window.setFrame(screen.frame, display: false)
        window.contentView = NSHostingView(rootView: YearTheaterView(year: year) { [weak self] in self?.close() }.environment(model))
        self.window = window
        previousPresentation = NSApp.presentationOptions
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        NSApp.presentationOptions = [.autoHideDock, .autoHideMenuBar]
    }

    func close() {
        guard let window else { return }
        self.window = nil
        NSApp.presentationOptions = previousPresentation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.45
            window.animator().alphaValue = 0
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            window.orderOut(nil)
            window.contentView = nil
            self.model?.yearSheet = nil
        }
    }
}

final class YearTheaterWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private struct BlurBehind: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .fullScreenUI
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// The dimmed screen, the show in the middle, the fireworks over everything.
struct YearTheaterView: View {
    let year: Int
    let onClose: () -> Void
    @State private var show = YearShow()
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width * 0.92 / 960, proxy.size.height * 0.9 / 600)
            ZStack {
                BlurBehind().opacity(appeared ? 1 : 0)
                Color.black.opacity(appeared ? 0.8 : 0)
                // The show's colour glows around the frame, swelling on the beat.
                BeatGlow(color: NSColor(show.accent),
                         beat: show.pulsing && !reduceMotion && show.music?.available == true ? show.music?.tempo.beat : nil,
                         untilBeat: show.music?.untilNextBeat() ?? 0, sync: show.flash)
                    .opacity(appeared ? 1 : 0)
                YearSheet(year: year, onClose: close)
                    .environment(show)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .shadow(color: .black.opacity(0.6), radius: 40, y: 20)
                    .scaleEffect(appeared ? scale : scale * 0.9)
                    .opacity(appeared ? 1 : 0)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                if !reduceMotion {
                    Fireworks(trigger: show.fireworks, colors: show.fireworkColors)
                        .allowsHitTesting(false)
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .onAppear {
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.8, bounce: 0.12)) { appeared = true }
        }
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.35)) { appeared = false }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            onClose()
        }
    }
}
