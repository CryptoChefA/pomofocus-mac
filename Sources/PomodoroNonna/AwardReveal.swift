import SwiftUI

/// The moment an award is earned: the medal spins in on a dark stage while fireworks go off
/// behind it. Drag the medal to spin it. Everything is worked out from the time since it
/// opened, and the clock stops once the show is over, so it costs nothing while it waits.
struct AwardReveal: View {
    let design: MedalDesign
    let title: String
    let detail: String
    let colors: [Color]
    /// Fireworks for a new award; a quieter spin for one opened to look at.
    var celebrate = true
    /// Not earned yet: shown in grey.
    var locked = false
    var onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var settled = false
    @State private var drag: Double = 0

    var body: some View {
        TimelineView(.animation(paused: settled)) { timeline in
            AwardRevealFrame(design: design, title: title, detail: detail, colors: colors,
                             t: reduceMotion ? AwardRevealFrame.length : timeline.date.timeIntervalSince(start),
                             drag: drag, fireworks: celebrate && !reduceMotion, locked: locked, onDone: onDone)
        }
        .background {
            Button("Close", action: onDone)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .gesture(
            DragGesture()
                .onChanged { drag = $0.translation.width * 0.9 }
                .onEnded { value in
                    // A flick keeps it turning; it always comes to rest face on.
                    let flick = drag + (value.predictedEndTranslation.width - value.translation.width) * 0.9
                    let rest = (flick / 360).rounded() * 360
                    withAnimation(.spring(response: 0.9, dampingFraction: 0.78)) {
                        drag = rest
                    } completion: {
                        drag = 0
                    }
                }
        )
        .task {
            try? await Task.sleep(for: .seconds(AwardRevealFrame.length))
            settled = true
        }
    }
}

/// One frame of the reveal at `t` seconds in.
struct AwardRevealFrame: View {
    static let length: Double = 3.7

    let design: MedalDesign
    let title: String
    let detail: String
    let colors: [Color]
    let t: Double
    var drag: Double = 0
    var fireworks = true
    var locked = false
    var onDone: () -> Void = {}

    var body: some View {
        let arrive = min(max(t / 0.75, 0), 1)
        let spin = min(max(t / 1.6, 0), 1)
        let words = min(max((t - 1.15) / 0.45, 0), 1)
        ZStack {
            Color.black.opacity(0.9)
            if fireworks && t < Self.length {
                AwardFireworks(t: t, colors: colors)
            }
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack {
                    RadialGradient(colors: [(colors.first ?? .white).opacity(0.45 * arrive), .clear],
                                   center: .center, startRadius: 0, endRadius: 170)
                        .frame(width: 360, height: 360)
                    SpinningMedal(design: design, angle: -720 * pow(1 - spin, 3) + drag, locked: locked)
                        .frame(width: 210, height: 210)
                        .scaleEffect(0.25 + 0.75 * Self.backOut(arrive))
                        .opacity(min(t / 0.2, 1))
                }
                .frame(height: 300)
                VStack(spacing: 6) {
                    Text(title)
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(detail)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }
                .opacity(words)
                .offset(y: 10 * (1 - words))
                Spacer(minLength: 0)
                Button("Done", action: onDone)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .opacity(words)
                    .padding(.bottom, 28)
            }
        }
    }

    /// Overshoots a touch and settles, like the medal landing.
    static func backOut(_ p: Double) -> Double {
        let c1 = 1.4, c3 = c1 + 1
        return 1 + c3 * pow(p - 1, 3) + c1 * pow(p - 1, 2)
    }
}

/// The medal turning on its vertical axis. The light on the metal follows the turn, and the
/// face is shown the right way round from behind.
struct SpinningMedal: View, Animatable {
    let design: MedalDesign
    var angle: Double
    var locked = false

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let radians = angle * .pi / 180
        MedalArt(design: design, tilt: sin(radians), muted: locked)
            .opacity(locked ? 0.6 : 1)
            .scaleEffect(x: cos(radians) < 0 ? -1 : 1, y: 1)
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }
}

/// Rockets that climb and burst into falling sparks.
struct AwardFireworks: View {
    let t: Double
    let colors: [Color]

    /// Where each burst goes off, as a share of the stage, and when.
    private static let bursts: [(x: Double, y: Double, at: Double)] = [
        (0.34, 0.13, 0.3), (0.2, 0.3, 0.7), (0.8, 0.2, 0.95),
        (0.27, 0.52, 1.35), (0.74, 0.46, 1.6), (0.52, 0.14, 2.0)
    ]
    private static let sparks = 64
    private static let life = 1.6
    private static let climb = 0.4

    var body: some View {
        Canvas { ctx, size in
            ctx.blendMode = .plusLighter
            let side = min(size.width, size.height)
            for (index, burst) in Self.bursts.enumerated() {
                let centre = CGPoint(x: burst.x * size.width, y: burst.y * size.height)
                let color = colors.isEmpty ? Color.white : colors[index % colors.count]
                let age = t - burst.at
                if index > 0, age > -Self.climb, age < 0 {
                    rocket(ctx, to: centre, height: size.height, progress: 1 + age / Self.climb)
                }
                guard age >= 0, age < Self.life else { continue }
                if age < 0.18 {
                    var flash = ctx
                    flash.addFilter(.blur(radius: side * 0.025))
                    let r = side * 0.03 * (1 - age / 0.18)
                    flash.fill(Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: r * 2, height: r * 2)),
                               with: .color(.white.opacity(0.8)))
                }
                let fade = pow(1 - age / Self.life, 1.4)
                for spark in 0..<Self.sparks {
                    let angle = Double(spark) / Double(Self.sparks) * 2 * .pi + Self.noise(index, spark) * 0.25
                    let speed = 0.34 + 0.2 * Self.noise(spark, index + 11)
                    let head = position(centre, angle, speed, age, side)
                    let tail = position(centre, angle, speed, max(0, age - 0.12), side)
                    var twinkle = 1.0
                    if age > 0.75 { twinkle = 0.45 + 0.55 * abs(sin(age * 26 + Double(spark))) }
                    let tint = spark.isMultiple(of: 3) ? Color.white : color
                    var trail = Path()
                    trail.move(to: tail)
                    trail.addLine(to: head)
                    ctx.stroke(trail, with: .color(tint.opacity(0.75 * fade * twinkle)),
                               style: StrokeStyle(lineWidth: 2.6 * fade + 0.8, lineCap: .round))
                    let r = 2.2 * fade + 0.8
                    ctx.fill(Path(ellipseIn: CGRect(x: head.x - r, y: head.y - r, width: r * 2, height: r * 2)),
                             with: .color(Color.white.opacity(fade * twinkle)))
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func position(_ c: CGPoint, _ angle: Double, _ speed: Double, _ age: Double, _ side: CGFloat) -> CGPoint {
        let k = 2.4
        let distance = speed * (1 - exp(-k * age)) / k
        return CGPoint(x: c.x + CGFloat(cos(angle) * distance) * side,
                       y: c.y + CGFloat(sin(angle) * distance + 0.06 * age * age) * side)
    }

    private func rocket(_ ctx: GraphicsContext, to centre: CGPoint, height: CGFloat, progress: Double) {
        let eased = 1 - pow(1 - progress, 2)
        let y = height + (centre.y - height) * eased
        var path = Path()
        path.move(to: CGPoint(x: centre.x, y: y + 26))
        path.addLine(to: CGPoint(x: centre.x, y: y))
        ctx.stroke(path, with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.85)]),
                                               startPoint: CGPoint(x: centre.x, y: y + 26), endPoint: CGPoint(x: centre.x, y: y)),
                   style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    /// A fixed scatter, so every showing looks the same and frames can be checked.
    static func noise(_ a: Int, _ b: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: a &* 7919 &+ b &* 104_729 &+ 12_345)
        x ^= x >> 33; x &*= 0xff51_afd7_ed55_8ccd
        x ^= x >> 33; x &*= 0xc4ce_b9fe_1a85_ec53
        x ^= x >> 33
        return Double(x % 10_000) / 10_000
    }
}
