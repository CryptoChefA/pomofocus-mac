import AppKit
import SwiftUI

extension AwardRarity {
    var packColor: Color {
        switch self {
        case .common: Color(hex: "A7B0BC")
        case .rare: Color(hex: "4C9BFF")
        case .epic: Color(hex: "B26BFF")
        case .legendary: Color(hex: "FFB62E")
        }
    }
}

// MARK: - The pack

/// A foil pack, flat like the emblems. `tear` runs from 0 to 1 along the top, and the light
/// that gets out is the colour of what's inside.
struct PackArt: View, Equatable {
    var tear: Double = 0
    /// Which end the tear started from.
    var fromRight = false
    var glow = Color.white
    /// The torn strip flying off, 0 to 1.
    var away: Double = 0

    static let ratio: CGFloat = 0.72
    private static let seam: CGFloat = 0.135
    /// Room around the pack for the strip to fly into.
    private static let room: CGFloat = 0.4

    var body: some View {
        GeometryReader { proxy in
            art
                .frame(width: proxy.size.width * (1 + Self.room * 2), height: proxy.size.height * (1 + Self.room * 2))
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .aspectRatio(Self.ratio, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var art: some View {
        Canvas { canvas, size in
            var context = canvas
            let w = size.width / (1 + Self.room * 2), h = size.height / (1 + Self.room * 2), seam = h * Self.seam
            context.translateBy(x: w * Self.room, y: h * Self.room)
            let p = CGFloat(min(1, max(0, tear)))
            // Everything is drawn torn from the left. From the right, the edges are mirrored.
            func x(_ value: CGFloat) -> CGFloat { fromRight ? w - value : value }
            func shape(_ points: [(CGFloat, CGFloat)]) -> Path {
                var path = Path()
                path.addLines(points.map { CGPoint(x: x($0.0), y: $0.1) })
                path.closeSubpath()
                return path
            }
            func edge(_ y: CGFloat, _ depth: CGFloat, _ count: Int) -> [(CGFloat, CGFloat)] {
                (0...count).map { (w * CGFloat($0) / CGFloat(count), y + ($0.isMultiple(of: 2) ? 0 : depth)) }
            }
            // A fixed ragged line, so the tear looks the same every time it's drawn.
            let rough: [CGFloat] = [0, 0.6, -0.5, 0.35, -0.8, 0.5, -0.2, 0.8, -0.6, 0.25, -0.45, 0.7, -0.3, 0.45, -0.7, 0.3, 0]
            let line = rough.enumerated().map { (w * CGFloat($0.offset) / CGFloat(rough.count - 1), seam + $0.element * h * 0.011) }

            let body = shape(line + edge(h - h * 0.012, h * 0.012, 28).reversed())
            context.fill(body, with: .color(Color(hex: "222932")))
            var on = context
            on.clip(to: body)
            // The print stays the right way round whichever end it's torn from.
            func slant(_ from: CGFloat, _ width: CGFloat, _ color: String) {
                var path = Path()
                path.addLines([(from, h), (from + 0.52, 0), (from + 0.52 + width, 0), (from + width, h)].map { CGPoint(x: $0.0 * w, y: $0.1) })
                path.closeSubpath()
                on.fill(path, with: .color(Color(hex: color)))
            }
            slant(0.2, 0.42, "2E3742")
            slant(0.72, 0.055, "3BA3FF")
            on.fill(Path(CGRect(x: 0, y: h * 0.925, width: w, height: h * 0.075)), with: .color(Color(hex: "171C22")))
            for i in 0..<14 {
                on.fill(Path(CGRect(x: w * (0.02 + CGFloat(i) * 0.072), y: h * 0.938, width: w * 0.012, height: h * 0.04)), with: .color(.white.opacity(0.1)))
            }
            hourglass(on, center: CGPoint(x: w * 0.5, y: h * 0.52), size: h * 0.25)
            on.draw(Text("Pomofocus").font(.system(size: h * 0.052, weight: .bold)).foregroundStyle(.white),
                    at: CGPoint(x: w * 0.5, y: h * 0.8))

            // Light through the opening.
            if p > 0 {
                var light = context
                light.blendMode = .plusLighter
                let width = w * p
                // A round glow squashed flat, so it fades out evenly all round.
                let reach = width * 0.62
                light.translateBy(x: x(width / 2), y: seam)
                light.scaleBy(x: 1, y: min(1, h * 0.15 / max(1, reach)))
                light.fill(Path(ellipseIn: CGRect(x: -reach, y: -reach, width: reach * 2, height: reach * 2)),
                           with: .radialGradient(Gradient(colors: [glow.opacity(0.85 * (1 - away)), .clear]),
                                                 center: .zero, startRadius: 0, endRadius: max(1, reach)))
                var opening = Path()
                opening.addLines(line.filter { $0.0 <= width }.map { CGPoint(x: x($0.0), y: $0.1) })
                context.stroke(opening, with: .color(glow.opacity(1 - away)), style: StrokeStyle(lineWidth: h * 0.012, lineCap: .round, lineJoin: .round))
            }

            // The strip along the top: still attached past the tear, lifting away before it.
            func strip(_ from: CGFloat, _ to: CGFloat, _ context: GraphicsContext) {
                guard to > from else { return }
                var clipped = context
                clipped.clip(to: Path(CGRect(x: min(x(from), x(to)), y: -h, width: to - from, height: h * 3)))
                let whole = shape(edge(0, h * 0.012, 28) + line.reversed())
                clipped.fill(whole, with: .color(Color(hex: "3C4652")))
                for i in 0..<14 {
                    clipped.fill(Path(CGRect(x: w * (0.02 + CGFloat(i) * 0.072), y: h * 0.026, width: w * 0.012, height: h * 0.06)), with: .color(.white.opacity(0.14)))
                }
            }
            strip(w * p, w, context)
            if p > 0 {
                var lifted = context
                let pivot = CGPoint(x: x(w * p), y: seam)
                let side: CGFloat = fromRight ? -1 : 1
                lifted.opacity = 1 - away
                lifted.translateBy(x: pivot.x + side * w * 0.5 * away, y: pivot.y - h * 0.5 * away)
                lifted.rotate(by: .degrees(Double(side) * (4 + 17 * Double(p) + 70 * away)))
                lifted.translateBy(x: -pivot.x, y: -pivot.y)
                strip(0, w * p, lifted)
            }
        }
    }

    /// The app's hourglass, as one thick line.
    private func hourglass(_ context: GraphicsContext, center: CGPoint, size: CGFloat) {
        let a = size * 0.36, b = size * 0.5
        var path = Path()
        path.addLines([(-a, -b), (a, -b), (0, 0), (a, b), (-a, b), (0, 0)].map { CGPoint(x: center.x + $0.0, y: center.y + $0.1) })
        path.closeSubpath()
        context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round, lineJoin: .round))
    }
}

// MARK: - Opening one

/// Opening a pack: it rises into place, you drag across the top and it tears under the
/// pointer, light builds inside (longer and in the rarity's colour for rarer packs), then
/// it bursts and what's inside comes up out of it. The clock only runs while something moves.
struct PackStage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pack: Pack
    let onDone: () -> Void

    @State private var tear = 0.0
    @State private var fromRight = false
    /// The tear easing on its own: finishing after a release or the Open button, or falling back.
    @State private var glide: (from: Double, to: Double, start: Date, length: Double)?
    @State private var appeared: Date?
    @State private var opened: Date?
    @State private var settled = true
    @State private var runToken = 0
    @State private var showsOdds = false

    private var item: PackItem? { PackItem.named(pack.itemID) }
    private var lead: Double { PackStageFrame.lead(for: item?.rarity) }

    var body: some View {
        TimelineView(.animation(paused: settled)) { timeline in
            let now = timeline.date
            PackStageFrame(pack: pack, item: item, tear: shownTear(at: now), fromRight: fromRight,
                           t: opened.map { reduceMotion ? lead + PackStageFrame.length : now.timeIntervalSince($0) },
                           enter: reduceMotion ? 1 : appeared.map { min(1, now.timeIntervalSince($0) / PackStageFrame.enterLength) } ?? 0,
                           fireworks: !reduceMotion, showsOdds: showsOdds, odds: model.data.packs?.odds ?? [],
                           isUsing: item.map(model.isUsing) ?? false, left: model.data.packs?.waiting.count ?? 0,
                           onDrag: drag, onRelease: release, onOpen: openByButton,
                           onUse: { if let item { model.toggle(item) } },
                           onHear: { if let item { model.hearChime(item.id) } },
                           onOdds: { withAnimation(NonnaMotion.quick) { showsOdds.toggle() } },
                           onNext: { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { model.openNextPack() } },
                           onDone: onDone)
        }
        .environment(\.colorScheme, .dark)
        .background {
            Button("Close", action: onDone)
                .keyboardShortcut(.cancelAction)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onAppear {
            appeared = Date()
            run(for: PackStageFrame.enterLength)
        }
    }

    /// Keeps the clock going for a while, then lets it rest.
    private func run(for seconds: Double) {
        guard !reduceMotion else { return }
        settled = false
        runToken += 1
        let token = runToken
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds + 0.05))
            if runToken == token { settled = true }
        }
    }

    private func shownTear(at now: Date) -> Double {
        guard let glide else { return tear }
        let p = min(1, max(0, now.timeIntervalSince(glide.start) / glide.length))
        if glide.to > glide.from {
            return glide.from + (glide.to - glide.from) * (1 - pow(1 - p, 3))
        }
        // Falling back: a small dip past closed, then settle.
        return glide.from * (1 - AwardRevealFrame.backOut(p))
    }

    /// `share` is how far across the pack the pointer has gone, negative for leftwards.
    private func drag(_ share: Double) {
        guard opened == nil, glide == nil || glide!.to == 0 else { return }
        glide = nil
        if tear < 0.02 { fromRight = share < 0 }
        let now = min(1, max(0, fromRight ? -share : share))
        // A tick under the finger every little way, on trackpads that have them.
        if Int(now * 14) != Int(tear * 14) {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        tear = now
        if now >= 0.96 { open() }
    }

    private func release() {
        guard opened == nil, glide == nil else { return }
        if tear >= 0.6 {
            finishTear()
        } else if tear > 0 {
            glide = (tear, 0, Date(), 0.4)
            tear = 0
            run(for: 0.4)
        }
    }

    private func openByButton() {
        guard opened == nil, glide == nil || glide!.to == 0 else { return }
        if reduceMotion { tear = 1; open() } else { finishTear() }
    }

    private func finishTear() {
        let from = glide == nil ? tear : shownTear(at: Date())
        let length = 0.12 + 0.2 * (1 - from)
        glide = (from, 1, Date(), length)
        tear = 1
        run(for: length)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(length))
            open()
        }
    }

    private func open() {
        guard opened == nil else { return }
        glide = nil
        tear = 1
        opened = Date()
        run(for: lead + PackStageFrame.length)
        model.tearOpen(pack)
        let wait = reduceMotion ? 0 : lead
        Task { @MainActor in
            // The burst: a firmer knock than the ticks while tearing.
            try? await Task.sleep(for: .seconds(wait))
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            if let item, item.kind == .chime, model.settings.playSounds {
                try? await Task.sleep(for: .milliseconds(700))
                model.hearChime(item.id)
            }
        }
    }
}

/// One frame of the opening, `t` seconds after the seal tore. Nil while it's sealed.
struct PackStageFrame: View {
    /// From the burst to everything in place.
    static let length = 3.7
    /// The sealed pack rising into place.
    static let enterLength = 0.55

    /// Light builds inside before the burst: a blink for common, a held breath for legendary.
    static func lead(for rarity: AwardRarity?) -> Double {
        switch rarity {
        case .legendary: 0.7
        case .epic: 0.5
        case .rare: 0.28
        default: 0.12
        }
    }

    let pack: Pack
    let item: PackItem?
    var tear = 0.0
    var fromRight = false
    var t: Double?
    /// The sealed pack rising into place, 0 to 1.
    var enter = 1.0
    var fireworks = false
    var showsOdds = false
    var odds: [(rarity: AwardRarity, share: Double)] = []
    var isUsing = false
    /// Packs still waiting.
    var left = 0
    var onDrag: (Double) -> Void = { _ in }
    var onRelease: () -> Void = {}
    var onOpen: () -> Void = {}
    var onUse: () -> Void = {}
    var onHear: () -> Void = {}
    var onOdds: () -> Void = {}
    var onNext: () -> Void = {}
    var onDone: () -> Void = {}

    private var color: Color { item?.rarity.packColor ?? .white }
    private var rarity: AwardRarity { item?.rarity ?? .common }
    private var lead: Double { Self.lead(for: item?.rarity) }
    /// Seconds since the burst; below zero while the light builds.
    private var u: Double { (t ?? 0) - lead }
    private func step(_ from: Double, _ length: Double) -> Double { min(max((u - from) / length, 0), 1) }
    /// The light building inside, 0 to 1, up to the burst.
    private var charge: Double { t.map { min(1, max(0, $0 / lead)) } ?? 0 }
    /// White while tearing, so the rarity stays a surprise, turning to its colour as the light builds.
    private var glow: Color {
        guard t != nil else { return Color(white: 0.96) }
        let mixed = NSColor.white.blended(withFraction: charge, of: NSColor(color)) ?? NSColor(color)
        return Color(nsColor: mixed)
    }

    var body: some View {
        GeometryReader { proxy in
            let height = min(400, max(230, proxy.size.height - 300))
            ZStack {
                Color.black.opacity(0.92)
                RadialGradient(colors: [glow.opacity(t == nil ? 0.16 * tear : 0.16 + 0.14 * charge + 0.25 * (1 - step(0, 1.2)) * step(0, 0.05)), .clear],
                               center: .center, startRadius: 0, endRadius: height * (1 + 0.25 * step(0, 0.5)))
                if t != nil, rarity >= .rare { rays(height) }
                if fireworks, t != nil, u >= 0, u < Self.length, rarity >= .epic {
                    AwardFireworks(t: u, colors: [color, .white])
                }
                if t != nil, u >= 0, u < 1 { burst(height) }
                VStack(spacing: 0) {
                    Spacer(minLength: 12)
                    Text(pack.reason.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                        .opacity(enter * (1 - charge))
                        .padding(.bottom, 18)
                    ZStack {
                        // Behind the pack, so it comes up out of it as the pack drops away.
                        if t != nil, let item { found(item, height) }
                        sealed(height)
                    }
                    .frame(height: height)
                    words.frame(height: 108, alignment: .top).padding(.top, 20)
                    Spacer(minLength: 12)
                    buttons.padding(.bottom, 26)
                }
                .padding(.horizontal, 24)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            // Anywhere on the screen, so a drag can start well outside the pack and run past it.
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { onDrag(across($0, pack: height * PackArt.ratio, screen: proxy.size.width)) }
                    .onEnded { _ in onRelease() },
                including: t == nil ? .all : .subviews
            )
        }
    }

    /// How far across the pack a drag has gone, negative for leftwards. One that starts
    /// outside the pack counts from the edge it crosses.
    private func across(_ drag: DragGesture.Value, pack: CGFloat, screen: CGFloat) -> Double {
        let left = (screen - pack) / 2, right = (screen + pack) / 2
        let from = min(right, max(left, drag.startLocation.x)), now = drag.location.x
        let gone = drag.startLocation.x <= left ? max(0, now - from) : drag.startLocation.x >= right ? min(0, now - from) : now - from
        return Double(gone / (pack * 0.85))
    }

    private func sealed(_ height: CGFloat) -> some View {
        let fall = step(0.2, 0.65)
        // Building up: a tremble that grows, stronger for rarer packs, and a slight swell.
        let amount: [CGFloat] = [0, 0.006, 0.01, 0.014]
        let tremble = amount[rarity.rawValue] * height * CGFloat(charge * charge) * (u < 0 ? 1 : 0)
        let shake = tremble * CGFloat(sin((t ?? 0) * 70))
        let rise = AwardRevealFrame.backOut(enter)
        return PackArt(tear: tear, fromRight: fromRight, glow: glow, away: step(0, 0.45))
            .frame(height: height)
            .scaleEffect((0.94 + 0.06 * rise) * (1 + 0.035 * charge * (u < 0 ? 1 : 1 - step(0, 0.2))))
            .offset(x: shake, y: height * 1.15 * fall * fall + 50 * (1 - rise))
            .opacity(min(1, enter * 3) * (1 - step(0.55, 0.3)))
            .allowsHitTesting(t == nil)
            .accessibilityElement()
            .accessibilityLabel("Sealed pack")
            .accessibilityAction(named: "Open") { onOpen() }
    }

    private func found(_ item: PackItem, _ height: CGFloat) -> some View {
        let rise = step(0.15, 0.7)
        let side = height * 0.62
        return PackItemArt(item: item)
            .frame(width: side, height: side)
            .overlay {
                // A glint across it once it lands, for epic and legendary.
                if rarity >= .epic, u > 0.85, u < 1.6 {
                    let p = step(0.85, 0.6)
                    LinearGradient(colors: [.clear, .white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: side * 0.35)
                        .rotationEffect(.degrees(20))
                        .offset(x: side * (-0.9 + 1.8 * p))
                        .blendMode(.plusLighter)
                        .mask(PackItemArt(item: item).frame(width: side, height: side))
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(0.3 + 0.7 * AwardRevealFrame.backOut(rise))
            .rotationEffect(.degrees(-7 * (1 - rise)))
            .offset(y: height * 0.24 * (1 - rise))
            .opacity(min(1, rise * 4))
            .shadow(color: color.opacity(0.45 * rise), radius: 24)
    }

    /// The moment it opens: a bright bloom and a ring of the rarity's colour running outwards.
    private func burst(_ height: CGFloat) -> some View {
        let p = step(0, 0.7), fade = 1 - step(0, 0.35)
        let strength = [0.35, 0.5, 0.65, 0.8][rarity.rawValue]
        return ZStack {
            RadialGradient(colors: [.white.opacity(strength * fade * fade), color.opacity(0.5 * strength * fade), .clear],
                           center: .center, startRadius: 0, endRadius: height * 0.9)
            ForEach(0..<(rarity >= .epic ? 2 : 1), id: \.self) { ring in
                let q = step(Double(ring) * 0.1, 0.7)
                let eased = 1 - pow(1 - q, 3)
                Circle()
                    .stroke(color.opacity(0.85 * (1 - q)), lineWidth: max(0.5, 7 * (1 - q)))
                    .frame(width: height * (0.8 + 1.0 * eased), height: height * (0.8 + 1.0 * eased))
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
    }

    /// Soft beams turning slowly behind a rare or better find. They stop where they are
    /// once the opening has played, so nothing keeps moving.
    private func rays(_ height: CGFloat) -> some View {
        let shown = step(0.1, 0.6) * [0, 0.16, 0.22, 0.3][rarity.rawValue]
        let turn = min(u, Self.length) * 9
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let reach = height * 1.1
            for i in 0..<12 {
                let angle = (Double(i) / 12 * 360 + turn) * .pi / 180, spread = 0.09
                var beam = Path()
                beam.move(to: center)
                beam.addLine(to: CGPoint(x: center.x + reach * cos(angle - spread), y: center.y + reach * sin(angle - spread)))
                beam.addLine(to: CGPoint(x: center.x + reach * cos(angle + spread), y: center.y + reach * sin(angle + spread)))
                beam.closeSubpath()
                context.fill(beam, with: .radialGradient(Gradient(colors: [color.opacity(shown), .clear]),
                                                         center: center, startRadius: 0, endRadius: reach))
            }
        }
        .blendMode(.plusLighter)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var words: some View {
        if t == nil {
            if showsOdds {
                VStack(spacing: 5) {
                    Text(odds.map { "\($0.rarity.title) \(Int(($0.share * 100).rounded()))%" }.joined(separator: ", "))
                    Text("Every 25 minutes of focus is a chance at a pack, however you split them. It starts at 3% and goes up 1% each time you miss. You also get one for each new tier and each monthly challenge. Packs never repeat an item.")
                        .foregroundStyle(.white.opacity(0.6))
                }
                .font(.system(size: 12).monospacedDigit())
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
                .foregroundStyle(.white.opacity(0.85))
            } else {
                Text("Drag across the top to open it")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.85 * (1 - tear)))
            }
        } else if let item {
            VStack(spacing: 5) {
                Text(item.name)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(item.rarity.title) \(item.kind.single.lowercased())")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
            }
            .opacity(step(0.75, 0.4))
            .offset(y: 10 * (1 - step(0.75, 0.4)))
            .scaleEffect(0.96 + 0.04 * step(0.75, 0.4))
        }
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            if t == nil {
                Button(showsOdds ? "Hide odds" : "Odds", action: onOdds)
                Button("Later", action: onDone)
                Button("Open", action: onOpen).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            } else {
                if item?.kind == .chime { Button("Play", action: onHear) }
                Button(isUsing ? "In use" : "Use it", action: onUse).disabled(isUsing)
                if left > 0 {
                    Button("Done", action: onDone)
                    Button("Next pack", action: onNext).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                } else {
                    Button("Done", action: onDone).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .controlSize(.large)
        .opacity(t == nil ? min(1, enter * 2) : step(1, 0.4))
    }
}

// MARK: - What's inside

/// An item's picture: the emblem in its colours, the theme, or the chime's sound as bars.
struct PackItemArt: View {
    let item: PackItem
    var locked = false

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            Group {
                switch item.kind {
                case .emblem:
                    RankEmblem(rank: Rank(index: 22), look: item).equatable()
                case .theme:
                    ThemeMiniPreview(theme: ResolvedTheme((item.theme ?? CustomThemeSpec()).palette))
                        .frame(width: 138, height: 92)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.18), lineWidth: 1) }
                        .scaleEffect(side / 138)
                case .chime:
                    bars(side)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .saturation(locked ? 0 : 1)
        .opacity(locked ? 0.35 : 1)
        .accessibilityHidden(true)
    }

    private func bars(_ side: CGFloat) -> some View {
        // A shape of its own for each chime, from its name.
        let seed = item.id.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return HStack(spacing: side * 0.035) {
            ForEach(0..<11, id: \.self) { i in
                let wave = abs(sin(Double(seed % 97) + Double(i) * (1.1 + Double(seed % 13) * 0.09)))
                Capsule()
                    .fill(item.rarity.packColor)
                    .frame(width: side * 0.045, height: side * (0.1 + 0.55 * wave * (1 - abs(Double(i) - 4) / 12)))
            }
        }
    }
}

// MARK: - Around the app

/// Beside the rank on the Focus screen while there's a pack to open.
struct PackButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let count = model.data.packs?.waiting.count ?? 0
        Button {
            withAnimation(reduceMotion ? nil : NonnaMotion.page) { model.openNextPack() }
        } label: {
            PackArt()
                .equatable()
                .frame(height: 30)
                .rotationEffect(.degrees(hovering ? -4 : 0))
                .frame(width: 40, height: 40)
                .background(NonnaTheme.pane(NonnaTheme.raisedPaper, hovering ? 1 : 0.7), in: Circle())
                .overlay { Circle().stroke(NonnaTheme.line, lineWidth: 1) }
                .overlay(alignment: .topTrailing) {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 17, minHeight: 17)
                        .background(Color(hex: "1F7FE0"), in: Capsule())
                        .offset(x: 4, y: -3)
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(NonnaMotion.quick, value: hovering)
        .help(count == 1 ? "Open your pack" : "Open your \(count) packs")
        .accessibilityLabel(count == 1 ? "Open your pack" : "Open your \(count) packs")
    }
}

/// Everything there is to find, in the Awards tab. Click something you own to use it.
struct PackSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let owned = Set(model.data.packs?.owned ?? [])
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Packs")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(NonnaTheme.ink)
                Text("\(owned.count) of \(PackItem.all.count) found")
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            ForEach(PackItem.Kind.allCases, id: \.self) { kind in
                VStack(alignment: .leading, spacing: 10) {
                    Text(kind.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NonnaTheme.ink)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112, maximum: 140), spacing: 12)], alignment: .leading, spacing: 14) {
                        ForEach(PackItem.all.filter { $0.kind == kind }) { item in
                            PackItemTile(item: item, isOwned: owned.contains(item.id), isUsing: model.isUsing(item)) {
                                if kind == .theme {
                                    ThemeCrossfade.perform(reduceMotion: reduceMotion) { model.toggle(item) }
                                } else {
                                    model.toggle(item)
                                    if kind == .chime { model.hearChime(model.isUsing(item) ? item.id : "") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// What's waiting, or how close the next pack is. Beside the rank at the top of the Awards tab.
struct PackRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = model.data.packs
        let waiting = state?.waiting.count ?? 0
        HStack(spacing: 18) {
            PackArt().equatable().frame(height: 104).opacity(waiting > 0 ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 6) {
                Text(waiting > 0 ? (waiting == 1 ? "1 pack to open" : "\(waiting) packs to open")
                     : state?.left.isEmpty == true ? "You've found everything" : "Next pack")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(NonnaTheme.ink)
                Group {
                    if let state, !state.left.isEmpty {
                        Text("\(Int((state.chance * 100).rounded()))% chance after \(state.secondsToRoll.focusDurationString) more focus. It goes up until you get one.")
                    } else if state == nil {
                        Text("Your first one comes after 25 minutes of focus.")
                    }
                }
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(NonnaTheme.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                if waiting > 0 {
                    Button("Open") { withAnimation(reduceMotion ? nil : NonnaMotion.page) { model.openNextPack() } }
                        .buttonStyle(NonnaButtonStyle(prominent: true, compact: true))
                        .padding(.top, 3)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: 480)
        .frame(height: 144)
        .background(NonnaTheme.pane(NonnaTheme.raisedPaper, 0.8), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NonnaTheme.line, lineWidth: 0.8) }
    }
}

private struct PackItemTile: View {
    let item: PackItem
    let isOwned: Bool
    let isUsing: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                PackItemArt(item: item, locked: !isOwned)
                    .frame(height: 70)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(NonnaTheme.pane(NonnaTheme.raisedPaper, hovering && isOwned ? 1 : 0.6), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(isUsing ? NonnaTheme.terracotta : NonnaTheme.line, lineWidth: isUsing ? 2 : 0.8)
                    }
                Text(item.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isOwned ? NonnaTheme.ink : NonnaTheme.secondaryInk)
                    .lineLimit(1)
                Text(isUsing ? "In use" : item.rarity.title)
                    .font(.system(size: 10))
                    .foregroundStyle(isUsing ? NonnaTheme.terracotta : NonnaTheme.secondaryInk)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOwned)
        .onHover { hovering = $0 }
        .animation(NonnaMotion.quick, value: hovering)
        .help(isOwned ? (isUsing ? "Click to stop using it" : "Click to use it") : "Not found yet")
        .accessibilityLabel("\(item.name), \(item.kind.single), \(isOwned ? (isUsing ? "in use" : "yours") : "not found yet")")
    }
}

/// The chime picker in Settings: the bell and whatever packs have given you.
struct ChimePicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let chimes = PackItem.all.filter { $0.kind == .chime && model.data.packs?.owns($0) == true }
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Chime")
                    .font(.system(size: 12, weight: .medium))
                Text(chimes.isEmpty && model.settings.showsPacks ? "More come in packs" : "The sound for timer cues")
                    .font(.system(size: 10))
                    .foregroundStyle(NonnaTheme.secondaryInk)
            }
            Spacer()
            Picker("", selection: Binding(get: { chimes.contains { $0.id == model.settings.chimeID } ? model.settings.chimeID : "" },
                                          set: { id in model.updateSettings { $0.chimeID = id }; model.hearChime(id) })) {
                Text("Bell").tag("")
                ForEach(chimes) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .frame(width: 170)
        }
    }
}
