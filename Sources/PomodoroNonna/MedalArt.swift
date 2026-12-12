import AppKit
import CoreText
import SwiftUI

/// The award medals, drawn in code: thin polished wire around satin enamel, each shaped like
/// what it's for. Vector, so they're sharp at any size and add nothing to the download.
struct MedalArt: View, Equatable {
    let design: MedalDesign
    /// How far the medal is turned, from -1 to 1. Moves the reflections across the metal.
    var tilt: Double = 0
    /// Not earned yet: drawn in grey.
    var muted = false

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            var ctx = context
            if muted { ctx.addFilter(.grayscale(1)) }
            ctx.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            MedalPainter(ctx: ctx, s: side, tilt: tilt).paint(design)
            // A soft band of light across the whole medal, the way polished metal and glazed
            // enamel catch a window.
            var light = ctx
            light.clipToLayer { mask in
                MedalPainter(ctx: mask, s: side, tilt: tilt, shadows: false).paint(design)
            }
            light.blendMode = .screen
            let shift = CGFloat(tilt) * 0.7
            let stops: [Gradient.Stop] = [
                .init(color: .clear, location: 0),
                .init(color: .clear, location: max(0, 0.16 + shift)),
                .init(color: .white.opacity(0.34), location: min(1, max(0, 0.3 + shift))),
                .init(color: .clear, location: min(1, max(0, 0.44 + shift))),
                .init(color: .white.opacity(0.14), location: min(1, max(0, 0.56 + shift))),
                .init(color: .clear, location: min(1, max(0, 0.64 + shift))),
                .init(color: .clear, location: 1)
            ]
            light.fill(Path(CGRect(x: 0, y: 0, width: side, height: side)),
                       with: .linearGradient(Gradient(stops: stops), startPoint: .zero, endPoint: CGPoint(x: side, y: side)))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The metal of a medal's wire: silver for common awards, gold for rare and epic ones,
/// shimmering opal for the legendary ones.
enum MedalFinish: Hashable, Sendable {
    case silver, gold, iridescent

    var colors: [Color] {
        switch self {
        case .silver: ["FFFFFF", "C9CFD8", "8D96A3", "EEF1F5", "A3ABB6", "F5F7FA"].map(Color.init(hex:))
        case .gold: ["FFF6D6", "EBC05C", "A9741F", "FFE09A", "B9832B", "FFF0C4"].map(Color.init(hex:))
        case .iridescent: ["FFD1EC", "BFE3FF", "FFF2BD", "D9C8FF", "B9F3E4", "FFC6E4"].map(Color.init(hex:))
        }
    }

    var shade: [Color] {
        switch self {
        case .silver: ["6E7682", "4A515B"].map(Color.init(hex:))
        case .gold: ["7A5318", "4A320C"].map(Color.init(hex:))
        case .iridescent: ["8E7BB8", "5C4E86"].map(Color.init(hex:))
        }
    }
}

/// One medal. Each award series shares a shape: a coin with a dial for hours, a flame for
/// streaks, a silver disc for moments and a gold hexagon for feats.
enum MedalDesign: Hashable, Sendable {
    case hours(numeral: String, finish: MedalFinish, field: [String])
    case flame(numeral: String, finish: MedalFinish, colors: [String])
    case seedling, sunrise, owl, mug, rings
    case wave, mountain, target, calendar, marathon, week
    case comeback, workweek, fullSet, books, alarm, trophy, friends, hundred
}

/// Draws one medal into a square `s` points wide. Shapes are laid out on a 1 by 1 square
/// and scaled up.
struct MedalPainter {
    var ctx: GraphicsContext
    let s: CGFloat
    var tilt: Double = 0
    var shadows = true

    // MARK: Geometry

    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
    func u(_ v: CGFloat) -> CGFloat { v * s }

    func unit(_ build: (inout Path) -> Void) -> Path {
        var path = Path()
        build(&path)
        return path.applying(CGAffineTransform(scaleX: s, y: s))
    }

    func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        unit { $0.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
    }

    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        unit { $0.addRoundedRect(in: CGRect(x: x, y: y, width: w, height: h), cornerSize: CGSize(width: r, height: r), style: .continuous) }
    }

    /// A polygon with softened corners.
    func softPolygon(_ points: [CGPoint], radius: CGFloat) -> Path {
        unit { path in
            let n = points.count
            let first = CGPoint(x: (points[0].x + points[n - 1].x) / 2, y: (points[0].y + points[n - 1].y) / 2)
            path.move(to: first)
            for i in 0..<n {
                path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % n], radius: radius)
            }
            path.closeSubpath()
        }
    }

    func union(_ a: Path, _ b: Path) -> Path { Path(a.cgPath.union(b.cgPath)) }
    func intersect(_ a: Path, _ b: Path) -> Path { Path(a.cgPath.intersection(b.cgPath)) }
    func subtract(_ a: Path, _ b: Path) -> Path { Path(a.cgPath.subtracting(b.cgPath)) }

    func star(_ x: CGFloat, _ y: CGFloat, outer: CGFloat, inner: CGFloat, points: Int) -> Path {
        unit { path in
            for i in 0..<(points * 2) {
                let angle = CGFloat(i) * .pi / CGFloat(points) - .pi / 2
                let r = i.isMultiple(of: 2) ? outer : inner
                let p = CGPoint(x: x + cos(angle) * r, y: y + sin(angle) * r)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            path.closeSubpath()
        }
    }

    /// Numerals as a path, `height` tall (cap height), centred on a point.
    func numerals(_ text: String, x: CGFloat, y: CGFloat, height: CGFloat, weight: NSFont.Weight = .heavy) -> Path {
        let base = NSFont.systemFont(ofSize: 100, weight: weight)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 100) } ?? base
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let glyphs = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as? [CTRun]) ?? [] {
            let count = CTRunGetGlyphCount(run)
            var ids = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &ids)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for (glyph, position) in zip(ids, positions) {
                var move = CGAffineTransform(translationX: position.x, y: position.y)
                if let outline = CTFontCreatePathForGlyph(font as CTFont, glyph, &move) { glyphs.addPath(outline) }
            }
        }
        let bounds = glyphs.boundingBoxOfPath
        let scale = height * s / font.capHeight
        var place = CGAffineTransform(translationX: x * s, y: y * s)
            .scaledBy(x: scale, y: -scale)
            .translatedBy(x: -bounds.midX, y: -font.capHeight / 2)
        return Path(glyphs.copy(using: &place) ?? glyphs)
    }

    // MARK: Materials

    /// Light comes from the upper left. `tilt` swings it across as the medal turns.
    var lightX: CGFloat { -0.35 + CGFloat(tilt) * 0.7 }

    func metal(_ finish: MedalFinish) -> GraphicsContext.Shading {
        // The bands of the metal swing round as the medal turns.
        let angle = Double.pi / 3 + tilt * 1.4
        let dx = CGFloat(cos(angle)) * 0.62, dy = CGFloat(sin(angle)) * 0.62
        return .linearGradient(Gradient(colors: finish.colors), startPoint: pt(0.5 - dx, 0.5 - dy), endPoint: pt(0.5 + dx, 0.5 + dy))
    }

    func shade(_ finish: MedalFinish) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: finish.shade), startPoint: pt(0, 0), endPoint: pt(1, 1))
    }

    /// The badge's shadow and its cast edge, so it reads as a thick piece of metal.
    func body(_ silhouette: Path, _ finish: MedalFinish) {
        if shadows {
            var shadow = ctx
            shadow.addFilter(.blur(radius: u(0.03)))
            shadow.fill(silhouette.offsetBy(dx: 0, dy: u(0.05)), with: .color(.black.opacity(0.6)))
        }
        for step in [0.034, 0.024, 0.014] {
            ctx.fill(silhouette.offsetBy(dx: 0, dy: u(step)), with: shade(finish))
        }
        var lip = ctx
        lip.clip(to: silhouette.offsetBy(dx: 0, dy: u(0.034)))
        lip.stroke(silhouette.offsetBy(dx: 0, dy: u(0.04)), with: .color(.white.opacity(0.25)), lineWidth: u(0.008))
    }

    /// Glazed enamel sunk between the metal: glassy at the top, shaded where the metal
    /// overhangs it, and lit a little along the bottom by light bouncing off the metal.
    func enamel(_ region: Path, _ hexes: [String], from: CGPoint = CGPoint(x: 0.5, y: 0.05),
                to: CGPoint = CGPoint(x: 0.5, y: 0.95), iridescent: Bool = false) {
        var layer = ctx
        layer.clip(to: region)
        layer.fill(region, with: .linearGradient(Gradient(colors: hexes.map(Color.init(hex:))),
                                                 startPoint: pt(from.x, from.y), endPoint: pt(to.x, to.y)))
        if iridescent {
            var sheen = layer
            sheen.blendMode = .overlay
            sheen.opacity = 0.4
            sheen.fill(region, with: .conicGradient(Gradient(colors: MedalFinish.iridescent.colors + [MedalFinish.iridescent.colors[0]]),
                                                    center: pt(0.5, 0.5), angle: .degrees(30 + tilt * 90)))
        }
        let box = region.boundingRect
        var glaze = layer
        glaze.blendMode = .screen
        glaze.fill(region, with: .linearGradient(Gradient(stops: [
            .init(color: .white.opacity(0.42), location: 0),
            .init(color: .white.opacity(0.1), location: 0.42),
            .init(color: .clear, location: 0.5),
            .init(color: .clear, location: 1)
        ]), startPoint: CGPoint(x: box.midX, y: box.minY), endPoint: CGPoint(x: box.midX, y: box.maxY)))
        var outside = Path(box.insetBy(dx: -u(0.2), dy: -u(0.2)))
        outside.addPath(region)
        var recess = layer
        recess.addFilter(.blur(radius: u(0.016)))
        recess.fill(outside.offsetBy(dx: -lightX * u(0.02), dy: u(0.022)), with: .color(.black.opacity(0.55)), style: FillStyle(eoFill: true))
        var bounce = layer
        bounce.blendMode = .screen
        bounce.addFilter(.blur(radius: u(0.012)))
        bounce.fill(outside.offsetBy(dx: 0, dy: -u(0.014)), with: .color(.white.opacity(0.22)), style: FillStyle(eoFill: true))
    }

    /// A rounded ridge of polished metal: lit along the top, shaded underneath, with a crisp
    /// glint where it catches the light.
    func ridge(_ path: Path, _ finish: MedalFinish, _ width: CGFloat) {
        let w = u(width)
        func line(_ k: CGFloat) -> StrokeStyle { StrokeStyle(lineWidth: w * k, lineCap: .round, lineJoin: .round) }
        let outline = path.strokedPath(line(1))
        var seat = ctx
        seat.addFilter(.blur(radius: w * 0.22))
        seat.stroke(path.offsetBy(dx: 0, dy: w * 0.3), with: .color(.black.opacity(0.55)), style: line(1.25))
        ctx.fill(outline, with: metal(finish))
        var face = ctx
        face.clip(to: outline)
        var low = face
        low.addFilter(.blur(radius: w * 0.16))
        low.stroke(path.offsetBy(dx: -lightX * w * 0.4, dy: w * 0.44), with: .color(.black.opacity(0.45)), style: line(0.7))
        var high = face
        high.addFilter(.blur(radius: w * 0.12))
        high.stroke(path.offsetBy(dx: lightX * w * 0.4, dy: -w * 0.38), with: .color(.white.opacity(0.75)), style: line(0.5))
        face.stroke(path.offsetBy(dx: lightX * w * 0.25, dy: -w * 0.2), with: .color(.white.opacity(0.9)), style: line(0.12))
    }

    /// A wire between two enamels.
    func wire(_ path: Path, _ finish: MedalFinish, _ width: CGFloat = 0.018) {
        ridge(path, finish, max(width, 0.012) * 1.4)
    }

    /// The heavy rolled rim around the outside of a badge.
    func rim(_ path: Path, _ finish: MedalFinish, _ width: CGFloat = 0.05) {
        ridge(path, finish, width)
    }

    /// Solid raised metal: numerals, stars and small marks, struck up from the surface.
    func raised(_ path: Path, _ finish: MedalFinish) {
        var drop = ctx
        drop.addFilter(.blur(radius: u(0.008)))
        drop.fill(path.offsetBy(dx: -lightX * u(0.01), dy: u(0.016)), with: .color(.black.opacity(0.55)))
        ctx.fill(path.offsetBy(dx: 0, dy: u(0.008)), with: shade(finish))
        ctx.fill(path, with: metal(finish))
        let d = u(0.006)
        var face = ctx
        face.clip(to: path)
        var high = face
        high.addFilter(.blur(radius: d * 0.4))
        high.stroke(path.offsetBy(dx: -lightX * d, dy: d), with: .color(.white.opacity(0.8)), lineWidth: d * 2)
        var low = face
        low.addFilter(.blur(radius: d * 0.4))
        low.stroke(path.offsetBy(dx: lightX * d, dy: -d), with: .color(.black.opacity(0.35)), lineWidth: d * 2)
    }

    // MARK: Designs

    func paint(_ design: MedalDesign) {
        switch design {
        case let .hours(numeral, finish, field): hours(numeral, finish, field)
        case let .flame(numeral, finish, colors): flame(numeral, finish, colors)
        case .sunrise: sunrise()
        case .seedling: moment(["F4FFF1", "CDEFD2", "86CFA6"], scale: 0.72, dy: 0.01) { $0.seedling() }
        case .owl: moment(["34479E", "1D286B", "0C1238"], scale: 0.8) { $0.owl() }
        case .mug: moment(["FFF1DE", "FFC994", "EE8A55"], scale: 0.7, dy: 0.01) { $0.mug() }
        case .rings: moment(["F3F6FF", "C9D6FF", "8FA5EE"], scale: 0.76) { $0.rings() }
        case .wave: wave(in: hexagon)
        case .mountain: feat(["E4F4FF", "A4D2F7", "5E93E0"], scale: 0.74, dy: 0.02) { $0.mountain() }
        case .target: feat(["FFF6DC", "FFDB8F", "F2A63A"], scale: 0.66, dy: 0.03) { $0.target() }
        case .calendar: feat(["E9F6FF", "B4DCFF", "6FA8F0"], scale: 0.7, dy: 0.01) { $0.calendar() }
        case .marathon: marathon(in: hexagon)
        case .week: week(in: hexagon)
        case .comeback: moment(["EFFFF8", "C4F0DF", "7CCFB0"], scale: 0.74) { $0.comeback() }
        case .workweek: moment(["F3F6FF", "D2DCF5", "98A9D6"], scale: 0.76) { $0.workweek() }
        case .fullSet: moment(["FFF4EC", "FFD9C4", "F2A486"], scale: 0.74) { $0.fullSet() }
        case .books: moment(["FFF8E8", "F3E1B8", "D2B47A"], scale: 0.76) { $0.books() }
        case .alarm: feat(["FFF4E0", "FFD59A", "F29A4A"], scale: 0.68, dy: 0.01) { $0.alarm() }
        case .trophy: feat(["F2ECFF", "CDBDFF", "8F72E8"], scale: 0.68, dy: 0.02) { $0.trophy() }
        case .friends: feat(["E9FBF4", "B4EBD6", "5FC4A0"], scale: 0.72, dy: 0.04) { $0.friends() }
        case .hundred: hundred(in: hexagon)
        }
    }

    // MARK: Series

    static let discRadius: CGFloat = 0.45

    /// The feats' shape: a hexagon standing on a point.
    var hexagon: Path {
        softPolygon((0..<6).map { i in
            let a = CGFloat(i) * .pi / 3 - .pi / 2
            return CGPoint(x: 0.5 + cos(a) * 0.475, y: 0.5 + sin(a) * 0.475)
        }, radius: 0.07)
    }

    /// Fine engraved rays across a field, the texture under the enamel on a struck medal.
    func guilloche(_ area: Path) {
        var lines = ctx
        lines.clip(to: area)
        lines.blendMode = .overlay
        let rays = unit { p in
            for i in 0..<72 {
                let a = CGFloat(i) * .pi / 36
                p.move(to: CGPoint(x: 0.5, y: 0.5))
                p.addLine(to: CGPoint(x: 0.5 + cos(a) * 0.7, y: 0.5 + sin(a) * 0.7))
            }
        }
        lines.stroke(rays, with: .color(.white.opacity(0.22)), lineWidth: u(0.004))
    }

    /// A series frame: a metal back with an enamel field, and the emblem set on it as a
    /// smaller raised piece.
    private func framed(_ shape: Path, _ finish: MedalFinish, _ field: [String], scale k: CGFloat, dy: CGFloat,
                        emblem: (MedalPainter) -> Void) {
        body(shape, finish)
        enamel(shape, field, from: CGPoint(x: 0.35, y: 0.05), to: CGPoint(x: 0.65, y: 0.95))
        guilloche(shape)
        var inner = ctx
        inner.clip(to: shape)
        inner.translateBy(x: u((1 - k) / 2), y: u((1 - k) / 2 + dy))
        emblem(MedalPainter(ctx: inner, s: s * k, tilt: tilt))
        rim(shape, finish, 0.055)
    }

    private func moment(_ field: [String], scale: CGFloat, dy: CGFloat = 0, emblem: (MedalPainter) -> Void) {
        framed(circle(0.5, 0.5, Self.discRadius), .silver, field, scale: scale, dy: dy, emblem: emblem)
    }

    private func feat(_ field: [String], scale: CGFloat, dy: CGFloat = 0, emblem: (MedalPainter) -> Void) {
        framed(hexagon, .gold, field, scale: scale, dy: dy, emblem: emblem)
    }

    /// The hours coin: a scalloped edge, a dial of 24 hour marks, and the number.
    private func hours(_ numeral: String, _ finish: MedalFinish, _ field: [String]) {
        let shiny = finish == .iridescent
        let coin = unit { p in
            for i in 0...360 {
                let a = CGFloat(i) / 360 * 2 * .pi
                let r = 0.452 + 0.006 * cos(a * 40)
                let point = CGPoint(x: 0.5 + cos(a) * r, y: 0.5 + sin(a) * r)
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            p.closeSubpath()
        }
        body(coin, finish)
        enamel(coin, field, from: CGPoint(x: 0.3, y: 0.06), to: CGPoint(x: 0.7, y: 0.96), iridescent: shiny)
        guilloche(coin)
        let marks = unit { p in
            for i in 0..<24 {
                let a = CGFloat(i) * .pi / 12 - .pi / 2
                let r0: CGFloat = i.isMultiple(of: 6) ? 0.315 : 0.34
                p.move(to: CGPoint(x: 0.5 + cos(a) * r0, y: 0.5 + sin(a) * r0))
                p.addLine(to: CGPoint(x: 0.5 + cos(a) * 0.37, y: 0.5 + sin(a) * 0.37))
            }
        }
        raised(marks.strokedPath(StrokeStyle(lineWidth: u(0.014), lineCap: .round)), finish)
        let glass = softPolygon([CGPoint(x: 0.44, y: 0.215), CGPoint(x: 0.56, y: 0.215), CGPoint(x: 0.508, y: 0.275),
                                 CGPoint(x: 0.56, y: 0.335), CGPoint(x: 0.44, y: 0.335), CGPoint(x: 0.492, y: 0.275)], radius: 0.012)
        raised(glass, finish)
        let height: CGFloat = numeral.count > 3 ? 0.13 : numeral.count == 3 ? 0.165 : 0.2
        raised(numerals(numeral, x: 0.5, y: 0.555, height: height), finish)
        rim(coin, finish, 0.055)
    }

    private func flamePath(scale k: CGFloat = 1) -> (outer: Path, inner: Path) {
        let t = CGAffineTransform(translationX: 0.5, y: 0.52).scaledBy(x: k, y: k).translatedBy(x: -0.5, y: -0.52)
        func f(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(t) }
        let outer = unit { p in
            p.move(to: f(0.5, 0.93))
            p.addCurve(to: f(0.17, 0.6), control1: f(0.28, 0.93), control2: f(0.17, 0.79))
            p.addCurve(to: f(0.3, 0.29), control1: f(0.17, 0.46), control2: f(0.24, 0.37))
            p.addCurve(to: f(0.41, 0.43), control1: f(0.31, 0.36), control2: f(0.35, 0.42))
            p.addCurve(to: f(0.56, 0.05), control1: f(0.41, 0.26), control2: f(0.47, 0.13))
            p.addCurve(to: f(0.83, 0.52), control1: f(0.68, 0.17), control2: f(0.83, 0.32))
            p.addCurve(to: f(0.5, 0.93), control1: f(0.83, 0.8), control2: f(0.71, 0.93))
            p.closeSubpath()
        }
        let inner = unit { p in
            p.move(to: f(0.5, 0.875))
            p.addCurve(to: f(0.31, 0.66), control1: f(0.38, 0.875), control2: f(0.31, 0.78))
            p.addCurve(to: f(0.52, 0.34), control1: f(0.31, 0.52), control2: f(0.45, 0.43))
            p.addCurve(to: f(0.69, 0.66), control1: f(0.58, 0.45), control2: f(0.69, 0.53))
            p.addCurve(to: f(0.5, 0.875), control1: f(0.69, 0.79), control2: f(0.61, 0.875))
            p.closeSubpath()
        }
        return (outer, inner)
    }

    private func flame(_ numeral: String, _ finish: MedalFinish, _ colors: [String]) {
        let shiny = finish == .iridescent
        let (outer, inner) = flamePath()
        body(outer, finish)
        enamel(outer, colors, from: CGPoint(x: 0.5, y: 0.95), to: CGPoint(x: 0.55, y: 0.08), iridescent: shiny)
        guilloche(outer)
        let light = shiny ? ["F9C6EE", "E08BE6", "A866E6"] : ["FFF7C2", "FFD95A", "FFB233"]
        enamel(inner, light, from: CGPoint(x: 0.5, y: 0.9), to: CGPoint(x: 0.5, y: 0.35), iridescent: shiny)
        wire(inner, finish, 0.014)
        rim(outer, finish)
        let height: CGFloat = 0.13 * (numeral.count > 2 ? 0.82 : 1)
        raised(numerals(numeral, x: 0.5, y: 0.68, height: height), finish)
    }

    fileprivate func seedling() {
        let finish = MedalFinish.silver
        let left = unit { p in
            p.move(to: CGPoint(x: 0.49, y: 0.52))
            p.addCurve(to: CGPoint(x: 0.13, y: 0.3), control1: CGPoint(x: 0.43, y: 0.33), control2: CGPoint(x: 0.27, y: 0.22))
            p.addCurve(to: CGPoint(x: 0.49, y: 0.52), control1: CGPoint(x: 0.15, y: 0.45), control2: CGPoint(x: 0.33, y: 0.55))
            p.closeSubpath()
        }
        let right = unit { p in
            p.move(to: CGPoint(x: 0.51, y: 0.47))
            p.addCurve(to: CGPoint(x: 0.88, y: 0.13), control1: CGPoint(x: 0.55, y: 0.24), control2: CGPoint(x: 0.72, y: 0.12))
            p.addCurve(to: CGPoint(x: 0.51, y: 0.47), control1: CGPoint(x: 0.89, y: 0.33), control2: CGPoint(x: 0.73, y: 0.47))
            p.closeSubpath()
        }
        let stem = unit { p in
            p.move(to: CGPoint(x: 0.5, y: 0.7))
            p.addCurve(to: CGPoint(x: 0.5, y: 0.47), control1: CGPoint(x: 0.49, y: 0.62), control2: CGPoint(x: 0.51, y: 0.55))
        }
        let seed = unit { $0.addEllipse(in: CGRect(x: 0.33, y: 0.66, width: 0.34, height: 0.24)) }
        let silhouette = union(union(union(left, right), seed), stem.strokedPath(StrokeStyle(lineWidth: u(0.05), lineCap: .round)))
        body(silhouette, finish)
        enamel(left, ["C8F25A", "5BC24A", "1E8A4C"], from: CGPoint(x: 0.15, y: 0.25), to: CGPoint(x: 0.5, y: 0.55))
        enamel(right, ["D8F76A", "6FD251", "1E8A4C"], from: CGPoint(x: 0.88, y: 0.12), to: CGPoint(x: 0.5, y: 0.5))
        enamel(seed, ["FFD58A", "F39A2E", "B8621A"])
        wire(unit { p in
            p.move(to: CGPoint(x: 0.47, y: 0.5)); p.addQuadCurve(to: CGPoint(x: 0.2, y: 0.31), control: CGPoint(x: 0.33, y: 0.36))
            p.move(to: CGPoint(x: 0.53, y: 0.45)); p.addQuadCurve(to: CGPoint(x: 0.83, y: 0.18), control: CGPoint(x: 0.68, y: 0.27))
        }, finish, 0.012)
        wire(stem, finish, 0.022)
        rim(left, finish, 0.04)
        rim(right, finish, 0.04)
        rim(seed, finish, 0.04)
    }

    private func sunrise() {
        let finish = MedalFinish.silver
        let disc = circle(0.5, 0.5, Self.discRadius)
        body(disc, finish)
        let sky = intersect(disc, unit { $0.addRect(CGRect(x: 0, y: 0, width: 1, height: 0.66)) })
        let ground = intersect(disc, unit { $0.addRect(CGRect(x: 0, y: 0.66, width: 1, height: 0.4)) })
        enamel(sky, ["7FB8FF", "C7B8FF", "FFB3C7", "FFD3A8"], from: CGPoint(x: 0.5, y: 0.1), to: CGPoint(x: 0.5, y: 0.66))
        enamel(ground, ["2E8C9A", "1C5E78"])
        let sun = intersect(circle(0.5, 0.66, 0.2), sky)
        enamel(sun, ["FFF3A8", "FFC83D", "FF8F2E"], from: CGPoint(x: 0.5, y: 0.46), to: CGPoint(x: 0.5, y: 0.66))
        let rays = unit { p in
            for i in 0..<7 {
                let a = CGFloat.pi + CGFloat(i) * .pi / 6
                p.move(to: CGPoint(x: 0.5 + cos(a) * 0.255, y: 0.66 + sin(a) * 0.255))
                p.addLine(to: CGPoint(x: 0.5 + cos(a) * 0.32, y: 0.66 + sin(a) * 0.32))
            }
        }
        wire(rays, finish, 0.016)
        wire(sun, finish)
        wire(unit { p in
            p.move(to: CGPoint(x: 0.62, y: 0.25))
            p.addQuadCurve(to: CGPoint(x: 0.68, y: 0.26), control: CGPoint(x: 0.65, y: 0.21))
            p.addQuadCurve(to: CGPoint(x: 0.74, y: 0.24), control: CGPoint(x: 0.71, y: 0.2))
        }, finish, 0.012)
        wire(unit { p in p.move(to: CGPoint(x: 0.08, y: 0.66)); p.addLine(to: CGPoint(x: 0.92, y: 0.66)) }, finish, 0.016)
        wire(unit { p in
            p.move(to: CGPoint(x: 0.2, y: 0.76)); p.addLine(to: CGPoint(x: 0.42, y: 0.76))
            p.move(to: CGPoint(x: 0.56, y: 0.76)); p.addLine(to: CGPoint(x: 0.8, y: 0.76))
            p.move(to: CGPoint(x: 0.32, y: 0.84)); p.addLine(to: CGPoint(x: 0.68, y: 0.84))
        }, finish, 0.01)
        rim(disc, finish, 0.055)
    }

    fileprivate func owl() {
        let finish = MedalFinish.silver
        let head = circle(0.62, 0.64, 0.17)
        let ears = unit { p in
            p.move(to: CGPoint(x: 0.47, y: 0.6)); p.addLine(to: CGPoint(x: 0.475, y: 0.43)); p.addLine(to: CGPoint(x: 0.6, y: 0.5)); p.closeSubpath()
            p.move(to: CGPoint(x: 0.77, y: 0.6)); p.addLine(to: CGPoint(x: 0.765, y: 0.43)); p.addLine(to: CGPoint(x: 0.64, y: 0.5)); p.closeSubpath()
        }
        let owlShape = union(head, ears)
        let moon = subtract(subtract(circle(0.47, 0.5, 0.41), circle(0.65, 0.38, 0.33)), owlShape)
        body(union(moon, owlShape), finish)
        enamel(moon, ["8E7CFF", "5B3FD9", "2B1C7A"], from: CGPoint(x: 0.2, y: 0.15), to: CGPoint(x: 0.6, y: 0.9))
        rim(moon, finish, 0.045)
        enamel(owlShape, ["C3B0FF", "7A5EE6", "3E2A9C"], from: CGPoint(x: 0.62, y: 0.45), to: CGPoint(x: 0.62, y: 0.82))
        let eyes = unit { p in
            p.addEllipse(in: CGRect(x: 0.505, y: 0.55, width: 0.11, height: 0.11))
            p.addEllipse(in: CGRect(x: 0.625, y: 0.55, width: 0.11, height: 0.11))
        }
        enamel(eyes, ["FFE08A", "FFA93A", "E07012"])
        ctx.fill(unit { p in
            p.addEllipse(in: CGRect(x: 0.542, y: 0.587, width: 0.036, height: 0.036))
            p.addEllipse(in: CGRect(x: 0.662, y: 0.587, width: 0.036, height: 0.036))
        }, with: .color(Color(hex: "1A1033")))
        ctx.fill(unit { p in
            p.addEllipse(in: CGRect(x: 0.546, y: 0.59, width: 0.012, height: 0.012))
            p.addEllipse(in: CGRect(x: 0.666, y: 0.59, width: 0.012, height: 0.012))
        }, with: .color(.white.opacity(0.9)))
        wire(eyes, finish, 0.012)
        raised(unit { p in
            p.move(to: CGPoint(x: 0.603, y: 0.665)); p.addLine(to: CGPoint(x: 0.637, y: 0.665)); p.addLine(to: CGPoint(x: 0.62, y: 0.705)); p.closeSubpath()
        }, finish)
        rim(owlShape, finish, 0.04)
        raised(star(0.66, 0.2, outer: 0.055, inner: 0.016, points: 4), finish)
        raised(star(0.85, 0.32, outer: 0.035, inner: 0.011, points: 4), finish)
        raised(star(0.5, 0.31, outer: 0.03, inner: 0.009, points: 4), finish)
    }

    fileprivate func mug() {
        let finish = MedalFinish.silver
        let cup = unit { p in
            p.move(to: CGPoint(x: 0.2, y: 0.4))
            p.addLine(to: CGPoint(x: 0.7, y: 0.4))
            p.addLine(to: CGPoint(x: 0.67, y: 0.78))
            p.addQuadCurve(to: CGPoint(x: 0.57, y: 0.88), control: CGPoint(x: 0.66, y: 0.88))
            p.addLine(to: CGPoint(x: 0.33, y: 0.88))
            p.addQuadCurve(to: CGPoint(x: 0.23, y: 0.78), control: CGPoint(x: 0.24, y: 0.88))
            p.closeSubpath()
        }
        let handle = subtract(unit { $0.addEllipse(in: CGRect(x: 0.56, y: 0.47, width: 0.28, height: 0.28)) },
                              unit { $0.addEllipse(in: CGRect(x: 0.62, y: 0.53, width: 0.16, height: 0.16)) })
        let handleOut = subtract(handle, unit { $0.addRect(CGRect(x: 0, y: 0, width: 0.66, height: 1)) })
        let silhouette = union(cup, handleOut)
        body(silhouette, finish)
        enamel(handleOut, ["FFF3E0", "E9C79B", "B8865A"])
        enamel(cup, ["FFF6E6", "F1D3A8", "C8925C"], from: CGPoint(x: 0.3, y: 0.4), to: CGPoint(x: 0.6, y: 0.9))
        let band = intersect(cup, unit { $0.addRect(CGRect(x: 0, y: 0.55, width: 1, height: 0.1)) })
        enamel(band, ["3FD0C4", "1C8F9A"])
        wire(band, finish, 0.012)
        rim(handleOut, finish, 0.04)
        rim(cup, finish)
        wire(unit { p in
            p.move(to: CGPoint(x: 0.37, y: 0.33))
            p.addCurve(to: CGPoint(x: 0.38, y: 0.12), control1: CGPoint(x: 0.31, y: 0.26), control2: CGPoint(x: 0.44, y: 0.2))
            p.move(to: CGPoint(x: 0.53, y: 0.33))
            p.addCurve(to: CGPoint(x: 0.54, y: 0.16), control1: CGPoint(x: 0.47, y: 0.27), control2: CGPoint(x: 0.6, y: 0.23))
        }, finish, 0.018)
    }

    fileprivate func rings() {
        let finish = MedalFinish.silver
        func ring(_ x: CGFloat) -> Path { subtract(circle(x, 0.5, 0.27), circle(x, 0.5, 0.165)) }
        let a = ring(0.37), b = ring(0.63)
        let both = intersect(a, b)
        body(union(a, b), finish)
        enamel(a, ["FF9A8A", "FF4F7B", "D42A6A"], from: CGPoint(x: 0.15, y: 0.25), to: CGPoint(x: 0.55, y: 0.8))
        enamel(b, ["7FD6FF", "5A8CFF", "7B4DE8"], from: CGPoint(x: 0.45, y: 0.25), to: CGPoint(x: 0.85, y: 0.8))
        enamel(both, ["B45CFF", "7A2FD6"])
        rim(a, finish, 0.04)
        rim(b, finish, 0.04)
    }

    private func wave(in disc: Path) {
        let finish = MedalFinish.gold
        body(disc, finish)
        enamel(disc, ["E8FBFF", "A6ECFF"], from: CGPoint(x: 0.5, y: 0.08), to: CGPoint(x: 0.5, y: 0.5))
        func crest(_ y: CGFloat, _ amp: CGFloat, _ phase: CGFloat) -> Path {
            unit { p in
                p.move(to: CGPoint(x: 0.0, y: y))
                var x: CGFloat = 0
                while x <= 1.0 {
                    p.addLine(to: CGPoint(x: x, y: y + sin((x * 2.2 + phase) * .pi) * amp))
                    x += 0.02
                }
            }
        }
        func below(_ line: Path) -> Path {
            var area = line
            area.addLine(to: pt(1.0, 1.0)); area.addLine(to: pt(0, 1.0)); area.closeSubpath()
            return intersect(area, disc)
        }
        let lines = [crest(0.42, 0.06, 0.1), crest(0.58, 0.045, 0.6), crest(0.73, 0.035, 0.2)]
        let colors = [["5FE3FF", "1FA7E0", "0F6FB8"], ["2C9BE6", "155FB0", "0D3F86"], ["1C5CB8", "0E3577", "081F4F"]]
        for (line, hexes) in zip(lines, colors) {
            enamel(below(line), hexes, from: CGPoint(x: 0.5, y: 0.35), to: CGPoint(x: 0.5, y: 0.95))
        }
        var inside = ctx
        inside.clip(to: disc)
        let water = MedalPainter(ctx: inside, s: s)
        for line in lines { water.wire(line, finish, 0.016) }
        // The curl on the top crest.
        let curl = unit { p in
            p.move(to: CGPoint(x: 0.22, y: 0.36))
            p.addCurve(to: CGPoint(x: 0.36, y: 0.3), control1: CGPoint(x: 0.24, y: 0.27), control2: CGPoint(x: 0.33, y: 0.25))
            p.addCurve(to: CGPoint(x: 0.3, y: 0.38), control1: CGPoint(x: 0.39, y: 0.35), control2: CGPoint(x: 0.34, y: 0.39))
            p.addCurve(to: CGPoint(x: 0.29, y: 0.33), control1: CGPoint(x: 0.27, y: 0.37), control2: CGPoint(x: 0.27, y: 0.35))
        }
        water.wire(curl, finish, 0.016)
        rim(disc, finish, 0.055)
    }

    fileprivate func mountain() {
        let finish = MedalFinish.gold
        let back = softPolygon([CGPoint(x: 0.3, y: 0.36), CGPoint(x: 0.6, y: 0.86), CGPoint(x: 0.04, y: 0.86)], radius: 0.03)
        let peak = softPolygon([CGPoint(x: 0.56, y: 0.12), CGPoint(x: 0.95, y: 0.86), CGPoint(x: 0.17, y: 0.86)], radius: 0.035)
        body(union(back, peak), finish)
        enamel(back, ["9C7CFF", "5A3FC9", "34237F"])
        enamel(peak, ["6FB8FF", "4A6CF0", "4B2FB8"], from: CGPoint(x: 0.6, y: 0.15), to: CGPoint(x: 0.5, y: 0.9))
        let snow = intersect(peak, unit { p in
            p.move(to: CGPoint(x: 0.3, y: 0.0)); p.addLine(to: CGPoint(x: 0.8, y: 0.0))
            p.addLine(to: CGPoint(x: 0.71, y: 0.4)); p.addLine(to: CGPoint(x: 0.64, y: 0.35)); p.addLine(to: CGPoint(x: 0.58, y: 0.42))
            p.addLine(to: CGPoint(x: 0.51, y: 0.34)); p.addLine(to: CGPoint(x: 0.42, y: 0.4)); p.closeSubpath()
        })
        enamel(snow, ["FFFFFF", "E4ECFF", "C3D2F5"])
        let backSnow = intersect(back, unit { p in
            p.move(to: CGPoint(x: 0.1, y: 0.2)); p.addLine(to: CGPoint(x: 0.5, y: 0.2))
            p.addLine(to: CGPoint(x: 0.4, y: 0.53)); p.addLine(to: CGPoint(x: 0.33, y: 0.49)); p.addLine(to: CGPoint(x: 0.27, y: 0.54))
            p.addLine(to: CGPoint(x: 0.21, y: 0.5)); p.closeSubpath()
        })
        enamel(backSnow, ["F5F2FF", "D3C9F5"])
        wire(backSnow, finish, 0.012)
        rim(subtract(back, peak), finish, 0.04)
        wire(snow, finish, 0.012)
        wire(unit { p in
            p.move(to: CGPoint(x: 0.6, y: 0.86))
            p.addCurve(to: CGPoint(x: 0.6, y: 0.62), control1: CGPoint(x: 0.44, y: 0.8), control2: CGPoint(x: 0.74, y: 0.7))
            p.addCurve(to: CGPoint(x: 0.57, y: 0.43), control1: CGPoint(x: 0.47, y: 0.55), control2: CGPoint(x: 0.66, y: 0.5))
        }, finish, 0.014)
        rim(peak, finish)
    }

    fileprivate func target() {
        let finish = MedalFinish.gold
        let c = CGPoint(x: 0.46, y: 0.54)
        let outer = circle(c.x, c.y, 0.4)
        body(outer, finish)
        let radii: [CGFloat] = [0.4, 0.3, 0.2, 0.1]
        let colors = [["C9F55A", "7ED321", "3E9A1A"], ["3FE0C8", "17A9A0", "0B6E72"], ["C9F55A", "7ED321", "3E9A1A"], ["FF7AB8", "FF2D7A", "C2125A"]]
        for (r, hexes) in zip(radii, colors) {
            enamel(circle(c.x, c.y, r), hexes, from: CGPoint(x: c.x - r, y: c.y - r), to: CGPoint(x: c.x + r, y: c.y + r))
        }
        for r in radii.dropFirst() { wire(circle(c.x, c.y, r), finish, 0.014) }
        rim(outer, finish)
        let feathers = unit { p in
            p.move(to: CGPoint(x: 0.8, y: 0.2)); p.addLine(to: CGPoint(x: 0.93, y: 0.13)); p.addLine(to: CGPoint(x: 0.88, y: 0.24)); p.closeSubpath()
            p.move(to: CGPoint(x: 0.8, y: 0.2)); p.addLine(to: CGPoint(x: 0.87, y: 0.07)); p.addLine(to: CGPoint(x: 0.76, y: 0.12)); p.closeSubpath()
        }
        body(feathers, finish)
        enamel(feathers, ["FF9BC9", "FF3D86"])
        wire(feathers, finish, 0.012)
        wire(unit { p in p.move(to: CGPoint(x: c.x + 0.01, y: c.y - 0.01)); p.addLine(to: CGPoint(x: 0.85, y: 0.15)) }, finish, 0.028)
        raised(circle(c.x, c.y, 0.025), finish)
    }

    fileprivate func calendar() {
        let finish = MedalFinish.gold
        let page = rounded(0.15, 0.2, 0.7, 0.68, 0.09)
        let head = intersect(page, unit { $0.addRect(CGRect(x: 0, y: 0, width: 1, height: 0.37)) })
        let sheet = intersect(page, unit { $0.addRect(CGRect(x: 0, y: 0.37, width: 1, height: 1)) })
        body(page, finish)
        enamel(head, ["FF5FA2", "FF2D6F"])
        enamel(sheet, ["FFB36B", "FF7A59", "FF4D7A"], from: CGPoint(x: 0.3, y: 0.38), to: CGPoint(x: 0.7, y: 0.9))
        let star5 = star(0.5, 0.63, outer: 0.18, inner: 0.078, points: 5)
        enamel(star5, ["FFF6B8", "FFD23F", "F2A007"])
        wire(star5, finish, 0.016)
        wire(unit { p in p.move(to: CGPoint(x: 0.16, y: 0.37)); p.addLine(to: CGPoint(x: 0.84, y: 0.37)) }, finish, 0.014)
        rim(page, finish)
        let binders = unit { p in
            p.addRoundedRect(in: CGRect(x: 0.32, y: 0.11, width: 0.065, height: 0.17), cornerSize: CGSize(width: 0.032, height: 0.032))
            p.addRoundedRect(in: CGRect(x: 0.615, y: 0.11, width: 0.065, height: 0.17), cornerSize: CGSize(width: 0.032, height: 0.032))
        }
        body(binders, finish)
        raised(binders, finish)
    }

    private func marathon(in disc: Path) {
        let finish = MedalFinish.gold
        body(disc, finish)
        enamel(disc, ["FF4FB8", "B42BD9", "4B1C9C"], from: CGPoint(x: 0.2, y: 0.12), to: CGPoint(x: 0.8, y: 0.9))
        let sun = circle(0.5, 0.5, 0.11)
        var glow = ctx
        glow.addFilter(.blur(radius: u(0.05)))
        glow.fill(circle(0.5, 0.5, 0.14), with: .color(Color(hex: "FFD34D").opacity(0.55)))
        enamel(sun, ["FFF7B0", "FFD23F", "FF9A1F"], from: CGPoint(x: 0.42, y: 0.4), to: CGPoint(x: 0.58, y: 0.6))
        let loop = unit { p in
            let a: CGFloat = 0.33
            for i in 0...240 {
                let t = CGFloat(i) / 240 * 2 * .pi
                let d = 1 + sin(t) * sin(t)
                let point = CGPoint(x: 0.5 + a * cos(t) / d, y: 0.5 + a * sin(t) * cos(t) / d * 1.25)
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            p.closeSubpath()
        }
        wire(loop, finish, 0.022)
        wire(sun, finish, 0.014)
        rim(disc, finish, 0.055)
    }

    private func week(in shape: Path) {
        let finish = MedalFinish.gold
        let center = CGPoint(x: 0.5, y: 0.5)
        let corners = (0..<7).map { i -> CGPoint in
            let a = CGFloat(i) * 2 * .pi / 7 - .pi / 2
            return CGPoint(x: center.x + cos(a) * 0.43, y: center.y + sin(a) * 0.43)
        }
        body(shape, finish)
        let colors = [["FF5A5F", "D7263D"], ["FF9F43", "E8681C"], ["FFE066", "F2B705"], ["7ED957", "2F9E44"],
                      ["3BC9DB", "1478A8"], ["5C7CFA", "3B3FC4"], ["B47CFF", "7A3FD1"]]
        for i in 0..<7 {
            let wedge = intersect(shape, unit { p in
                let a0 = CGFloat(i) * 2 * .pi / 7 - .pi / 2 - .pi / 7
                let a1 = a0 + 2 * .pi / 7
                p.move(to: center)
                p.addLine(to: CGPoint(x: center.x + cos(a0) * 0.8, y: center.y + sin(a0) * 0.8))
                p.addLine(to: CGPoint(x: center.x + cos(a1) * 0.8, y: center.y + sin(a1) * 0.8))
                p.closeSubpath()
            })
            enamel(wedge, colors[i], from: CGPoint(x: center.x, y: center.y), to: corners[i])
        }
        wire(unit { p in
            for i in 0..<7 {
                let a = CGFloat(i) * 2 * .pi / 7 - .pi / 2 - .pi / 7
                p.move(to: center)
                p.addLine(to: CGPoint(x: center.x + cos(a) * 0.4, y: center.y + sin(a) * 0.4))
            }
        }, finish, 0.01)
        rim(shape, finish, 0.055)
        let check = unit { p in
            p.move(to: CGPoint(x: 0.32, y: 0.53)); p.addLine(to: CGPoint(x: 0.45, y: 0.66)); p.addLine(to: CGPoint(x: 0.7, y: 0.37))
        }
        raised(check.strokedPath(StrokeStyle(lineWidth: u(0.07), lineCap: .round, lineJoin: .round)), finish)
    }

    // MARK: Study habits

    /// An arrow coming round, with a small sun in the middle: back again.
    fileprivate func comeback() {
        let finish = MedalFinish.silver
        let c = CGPoint(x: 0.5, y: 0.52)
        let r: CGFloat = 0.3
        let a0: CGFloat = -.pi / 3, a1: CGFloat = 1.22 * .pi
        let arc = unit { p in
            for i in 0...72 {
                let a = a0 + (a1 - a0) * CGFloat(i) / 72
                let point = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
        }
        let band = arc.strokedPath(StrokeStyle(lineWidth: u(0.11), lineCap: .round))
        let end = CGPoint(x: c.x + cos(a1) * r, y: c.y + sin(a1) * r)
        let n = CGPoint(x: cos(a1), y: sin(a1)), t = CGPoint(x: -sin(a1), y: cos(a1))
        let head = softPolygon([CGPoint(x: end.x + t.x * 0.15, y: end.y + t.y * 0.15),
                                CGPoint(x: end.x + n.x * 0.13, y: end.y + n.y * 0.13),
                                CGPoint(x: end.x - n.x * 0.13, y: end.y - n.y * 0.13)], radius: 0.015)
        let arrow = union(band, head)
        body(arrow, finish)
        enamel(arrow, ["7CF2C8", "2FBF9A", "13806E"], from: CGPoint(x: 0.2, y: 0.2), to: CGPoint(x: 0.8, y: 0.85))
        rim(arrow, finish, 0.035)
        let sun = circle(c.x, c.y, 0.1)
        body(sun, finish)
        enamel(sun, ["FFF3A8", "FFC83D", "FF8F2E"], from: CGPoint(x: c.x, y: c.y - 0.1), to: CGPoint(x: c.x, y: c.y + 0.1))
        rim(sun, finish, 0.03)
    }

    /// Five days, Monday to Friday, each ticked.
    fileprivate func workweek() {
        let finish = MedalFinish.silver
        let colors = [["FF8A8A", "E8434F"], ["FFB86B", "F07A2B"], ["FFE27A", "F2B705"], ["8FE388", "2F9E44"], ["7FD3FF", "1F8FD6"]]
        let xs = (0..<5).map { 0.075 + CGFloat($0) * 0.172 }
        let tiles = xs.map { rounded($0, 0.32, 0.15, 0.38, 0.045) }
        body(tiles.dropFirst().reduce(tiles[0], union), finish)
        for (tile, hexes) in zip(tiles, colors) {
            enamel(tile, hexes, from: CGPoint(x: 0.5, y: 0.32), to: CGPoint(x: 0.5, y: 0.7))
            rim(tile, finish, 0.03)
        }
        let checks = unit { p in
            for x in xs {
                let m = x + 0.075
                p.move(to: CGPoint(x: m - 0.04, y: 0.51))
                p.addLine(to: CGPoint(x: m - 0.008, y: 0.55))
                p.addLine(to: CGPoint(x: m + 0.045, y: 0.465))
            }
        }
        raised(checks.strokedPath(StrokeStyle(lineWidth: u(0.03), lineCap: .round, lineJoin: .round)), finish)
    }

    /// Four tomatoes: one full set of blocks.
    fileprivate func fullSet() {
        let finish = MedalFinish.silver
        for c in [CGPoint(x: 0.29, y: 0.33), CGPoint(x: 0.71, y: 0.33), CGPoint(x: 0.29, y: 0.72), CGPoint(x: 0.71, y: 0.72)] {
            let fruit = unit { $0.addEllipse(in: CGRect(x: c.x - 0.18, y: c.y - 0.15, width: 0.36, height: 0.31)) }
            body(fruit, finish)
            enamel(fruit, ["FF9A7A", "F0443A", "B3202A"], from: CGPoint(x: c.x - 0.1, y: c.y - 0.15), to: CGPoint(x: c.x + 0.1, y: c.y + 0.16))
            rim(fruit, finish, 0.03)
            let leaf = star(c.x, c.y - 0.13, outer: 0.085, inner: 0.03, points: 5)
            body(leaf, finish)
            enamel(leaf, ["B6F08A", "4CB043", "1E7A34"])
            wire(leaf, finish, 0.01)
        }
    }

    /// Three books in a pile, one for each list.
    fileprivate func books() {
        let finish = MedalFinish.silver
        let specs: [(x: CGFloat, y: CGFloat, w: CGFloat, hexes: [String])] = [
            (0.14, 0.27, 0.66, ["9BE38A", "2F9E54"]),
            (0.22, 0.465, 0.6, ["FFB36B", "F0703A"]),
            (0.12, 0.66, 0.72, ["7FB8FF", "3E6FE0"])
        ]
        let shapes = specs.map { rounded($0.x, $0.y, $0.w, 0.175, 0.03) }
        body(shapes.dropFirst().reduce(shapes[0], union), finish)
        for (shape, spec) in zip(shapes, specs) {
            enamel(shape, spec.hexes, from: CGPoint(x: spec.x, y: spec.y), to: CGPoint(x: spec.x + spec.w, y: spec.y + 0.175))
            let pages = intersect(shape, unit { $0.addRect(CGRect(x: spec.x + spec.w - 0.1, y: spec.y + 0.035, width: 0.1, height: 0.105)) })
            enamel(pages, ["FFFFFF", "E9E4D8"])
            wire(pages, finish, 0.008)
            wire(unit { p in
                p.move(to: CGPoint(x: spec.x + 0.075, y: spec.y)); p.addLine(to: CGPoint(x: spec.x + 0.075, y: spec.y + 0.175))
            }, finish, 0.012)
            rim(shape, finish, 0.03)
        }
    }

    /// An alarm clock at seven.
    fileprivate func alarm() {
        let finish = MedalFinish.gold
        let face = circle(0.5, 0.55, 0.3)
        let bells = union(circle(0.25, 0.25, 0.11), circle(0.75, 0.25, 0.11))
        let legs = unit { p in
            p.move(to: CGPoint(x: 0.31, y: 0.8)); p.addLine(to: CGPoint(x: 0.22, y: 0.93))
            p.move(to: CGPoint(x: 0.69, y: 0.8)); p.addLine(to: CGPoint(x: 0.78, y: 0.93))
        }.strokedPath(StrokeStyle(lineWidth: u(0.055), lineCap: .round))
        body(union(union(face, bells), legs), finish)
        enamel(bells, ["FF8FB1", "FF4F7B", "C2125A"], from: CGPoint(x: 0.5, y: 0.14), to: CGPoint(x: 0.5, y: 0.36))
        rim(bells, finish, 0.03)
        raised(legs, finish)
        enamel(face, ["FFFFFF", "FFF1D6", "FFD9A0"], from: CGPoint(x: 0.5, y: 0.25), to: CGPoint(x: 0.5, y: 0.85))
        wire(unit { p in
            for i in 0..<12 {
                let a = CGFloat(i) * .pi / 6
                p.move(to: CGPoint(x: 0.5 + cos(a) * 0.215, y: 0.55 + sin(a) * 0.215))
                p.addLine(to: CGPoint(x: 0.5 + cos(a) * 0.255, y: 0.55 + sin(a) * 0.255))
            }
        }, finish, 0.014)
        let hands = unit { p in
            p.move(to: CGPoint(x: 0.5, y: 0.55)); p.addLine(to: CGPoint(x: 0.5, y: 0.36))
            p.move(to: CGPoint(x: 0.5, y: 0.55)); p.addLine(to: CGPoint(x: 0.43, y: 0.67))
        }
        raised(hands.strokedPath(StrokeStyle(lineWidth: u(0.035), lineCap: .round)), finish)
        raised(circle(0.5, 0.55, 0.032), finish)
        rim(face, finish)
    }

    /// A cup with a star: your best week yet.
    fileprivate func trophy() {
        let finish = MedalFinish.gold
        let cup = unit { p in
            p.move(to: CGPoint(x: 0.25, y: 0.14)); p.addLine(to: CGPoint(x: 0.75, y: 0.14))
            p.addCurve(to: CGPoint(x: 0.5, y: 0.6), control1: CGPoint(x: 0.75, y: 0.44), control2: CGPoint(x: 0.65, y: 0.6))
            p.addCurve(to: CGPoint(x: 0.25, y: 0.14), control1: CGPoint(x: 0.35, y: 0.6), control2: CGPoint(x: 0.25, y: 0.44))
            p.closeSubpath()
        }
        let rings = subtract(union(circle(0.23, 0.3, 0.11), circle(0.77, 0.3, 0.11)),
                             union(circle(0.23, 0.3, 0.06), circle(0.77, 0.3, 0.06)))
        let handles = subtract(rings, cup)
        let stem = rounded(0.45, 0.57, 0.1, 0.16, 0.02)
        let base = rounded(0.28, 0.72, 0.44, 0.13, 0.035)
        body(union(union(union(cup, handles), stem), base), finish)
        raised(handles, finish)
        raised(stem, finish)
        enamel(cup, ["7FF0E0", "1FB8A8", "0B6E72"], from: CGPoint(x: 0.3, y: 0.14), to: CGPoint(x: 0.6, y: 0.6))
        rim(cup, finish)
        enamel(base, ["8C7CFF", "4B2FB8"])
        rim(base, finish, 0.03)
        raised(star(0.5, 0.33, outer: 0.11, inner: 0.047, points: 5), finish)
    }

    /// Two friends side by side.
    fileprivate func friends() {
        let finish = MedalFinish.gold
        func person(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat) -> (head: Path, torso: Path) {
            let head = circle(x, y, 0.115 * k)
            let torso = intersect(unit { $0.addEllipse(in: CGRect(x: x - 0.21 * k, y: y + 0.15 * k, width: 0.42 * k, height: 0.46 * k)) },
                                  unit { $0.addRect(CGRect(x: 0, y: 0, width: 1, height: y + 0.39 * k)) })
            return (head, torso)
        }
        let back = person(0.65, 0.28, 0.92), front = person(0.37, 0.36, 1.05)
        let frontShape = union(front.head, front.torso)
        let backShape = union(back.head, back.torso)
        body(union(backShape, frontShape), finish)
        enamel(subtract(back.torso, frontShape), ["9FD8FF", "3E8EE6", "2456B8"], from: CGPoint(x: 0.65, y: 0.42), to: CGPoint(x: 0.65, y: 0.65))
        enamel(subtract(back.head, frontShape), ["FFE0C2", "F5B98A"])
        rim(subtract(backShape, frontShape), finish, 0.03)
        enamel(front.torso, ["FFB3C7", "FF5A8A", "C2125A"], from: CGPoint(x: 0.37, y: 0.52), to: CGPoint(x: 0.37, y: 0.78))
        enamel(front.head, ["FFE8D0", "F7C08F"])
        rim(front.torso, finish, 0.035)
        rim(front.head, finish, 0.035)
    }

    /// A hundred: the number on a ring of ten beads.
    private func hundred(in shape: Path) {
        let finish = MedalFinish.gold
        body(shape, finish)
        enamel(shape, ["FF9A7A", "F0443A", "9C1A3A"], from: CGPoint(x: 0.3, y: 0.08), to: CGPoint(x: 0.7, y: 0.92))
        guilloche(shape)
        let beads = unit { p in
            for i in 0..<10 {
                let a = CGFloat(i) * .pi / 5 - .pi / 2
                p.addEllipse(in: CGRect(x: 0.5 + cos(a) * 0.31 - 0.026, y: 0.5 + sin(a) * 0.31 - 0.026, width: 0.052, height: 0.052))
            }
        }
        raised(beads, finish)
        raised(numerals("100", x: 0.5, y: 0.5, height: 0.17), finish)
        rim(shape, finish, 0.055)
    }
}

extension AwardID {
    var design: MedalDesign {
        switch self {
        case .firstBlock: .seedling
        case .earlyBird: .sunrise
        case .nightOwl: .owl
        case .weekend: .mug
        case .together: .rings
        case .comeback: .comeback
        case .workweek: .workweek
        case .fullSet: .fullSet
        case .threeLists: .books
        case .hours10: .hours(numeral: "10", finish: .silver, field: ["7FE3F0", "3BA8F5", "2A5BCB"])
        case .hours50: .hours(numeral: "50", finish: .silver, field: ["8EF0B8", "2FC47E", "137A5C"])
        case .hours100: .hours(numeral: "100", finish: .gold, field: ["C9A0FF", "9A4DE8", "56209F"])
        case .hours250: .hours(numeral: "250", finish: .gold, field: ["7FE0FF", "2F8FE8", "1C3F9F"])
        case .hours500: .hours(numeral: "500", finish: .gold, field: ["FFB36B", "FF5A7A", "B8265F"])
        case .hours1000: .hours(numeral: "1000", finish: .iridescent, field: ["5A48D8", "9A5FD9", "E07CB8"])
        case .hours2500: .hours(numeral: "2500", finish: .iridescent, field: ["1C2C7A", "3F6FD9", "7FD6E0"])
        case .streak7: .flame(numeral: "7", finish: .silver, colors: ["D7263D", "FF6A2B", "FFB02E"])
        case .streak30: .flame(numeral: "30", finish: .gold, colors: ["C81D3A", "FF5A1F", "FFB02E"])
        case .streak100: .flame(numeral: "100", finish: .gold, colors: ["B0128A", "E8243C", "FF7A1F", "FFC12E"])
        case .streak365: .flame(numeral: "365", finish: .iridescent, colors: ["3A1C8C", "7B3FD1", "D65DB1"])
        case .deepDay: .wave
        case .longHaul: .mountain
        case .teamGoal: .target
        case .challenge: .calendar
        case .marathon: .marathon
        case .perfectWeek: .week
        case .morningRoutine: .alarm
        case .personalBest: .trophy
        case .studyBuddy: .friends
        case .blocks100: .hundred
        }
    }

    /// The fireworks' colours: the medal's metal plus a few bright ones.
    var sparkColors: [Color] {
        switch rarity {
        case .common: ["EAF0F8", "9FD8FF", "FFFFFF", "B9F3E4"].map(Color.init(hex:))
        case .rare, .epic: ["FFE08A", "FFB347", "FFF4D6", "FF7A9A"].map(Color.init(hex:))
        case .legendary: ["B76BE8", "F49ACB", "7FD6FF", "FFD86B"].map(Color.init(hex:))
        }
    }
}
