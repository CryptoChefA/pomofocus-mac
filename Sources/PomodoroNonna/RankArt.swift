import AppKit
import CoreText
import SwiftUI

/// The rank emblems, drawn in code: a black pennant over cloth in the rank's colour, hanging
/// from a rod with a timer, a stone or a crown on top.
struct RankEmblem: View, Equatable {
    /// Nil before placement: the pennant alone, in grey.
    let rank: Rank?
    /// Colours from a pack, in place of the rank's own.
    var look: PackItem?
    /// The light crossing the emblem, 0 to 1. Outside that there's none.
    var glint: Double = -1

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            var ctx = context
            ctx.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            RankPainter(ctx: ctx, s: side, rank: rank, look: look).paint()
            guard glint > 0, glint < 1 else { return }
            var light = ctx
            light.clipToLayer { mask in RankPainter(ctx: mask, s: side, rank: rank, look: look).paint() }
            light.blendMode = .plusLighter
            let x = side * (-0.4 + 1.8 * glint)
            var band = Path()
            band.move(to: CGPoint(x: x, y: 0))
            band.addLine(to: CGPoint(x: x + side * 0.16, y: 0))
            band.addLine(to: CGPoint(x: x - side * 0.14, y: side))
            band.addLine(to: CGPoint(x: x - side * 0.3, y: side))
            band.closeSubpath()
            light.fill(band, with: .color(.white.opacity(0.5)))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel(rank?.title ?? "Not placed yet")
    }
}

extension RankTier {
    /// The cloth, the darker cloth behind it, and the accent on the stripes.
    var hexes: (main: String, dark: String, accent: String) {
        switch self {
        case .copper: ("A5461B", "6B2A0D", "D9825A")
        case .bronze: ("BD7E45", "7D5426", "E6B27C")
        case .silver: ("A9AEB6", "6C727B", "DDE1E7")
        case .gold: ("F0B135", "B57D1C", "FFE08A")
        case .platinum: ("38BFD0", "1C7A8C", "C9F6FA")
        case .emerald: ("22C765", "0E7F42", "A9F7C4")
        case .diamond: ("9B78F7", "5B3BB5", "E2D6FF")
        case .champion: ("E92C50", "8F1233", "FFC65C")
        }
    }

    var color: Color { Color(hex: hexes.main) }
    var dark: Color { Color(hex: hexes.dark) }
    var light: Color { Color(hex: hexes.accent) }
}

/// Flat shapes only: cloth in two or three solid tones with hard shadows, hardware drawn as
/// one thick line, and white marks on a black pennant. The pennant gets longer and gains a
/// chevron with each division; the cloth gains a layer with each tier.
private struct RankPainter {
    var ctx: GraphicsContext
    let s: CGFloat
    let rank: Rank?
    let look: PackItem?

    private var tier: RankTier { rank?.tier ?? .copper }
    private var cloth: Color { rank == nil ? Color(hex: "4A4E55") : look.map { Color(hex: $0.hexes[0]) } ?? tier.color }
    private var back: Color { rank == nil ? Color(hex: "33363B") : look.map { Color(hex: $0.hexes[1]) } ?? tier.dark }
    private var accent: Color { look.map { Color(hex: $0.hexes[2]) } ?? tier.light }
    private var metal: Color { rank != nil && tier >= .platinum ? .white : Color(hex: "C8CBD0") }
    /// Small emblems use fewer, heavier shapes, so they stay readable beside a name.
    private var isSmall: Bool { s < 44 }
    private var line: CGFloat { s * (isSmall ? 0.034 : 0.02) }

    private let left: CGFloat = 0.235, top: CGFloat = 0.27
    private let pennantLeft: CGFloat = 0.345

    /// Where the pennant's sides end. Its point is `drop` lower.
    private var pennantEnd: CGFloat {
        guard let rank else { return 0.6 }
        return rank.division.map { 0.565 + 0.0375 * CGFloat(Rank.divisions - $0) } ?? 0.715
    }
    private let drop: CGFloat = 0.088

    private func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }

    private func poly(_ points: [(CGFloat, CGFloat)], closed: Bool = true) -> Path {
        var path = Path()
        path.addLines(points.map { point($0.0, $0.1) })
        if closed { path.closeSubpath() }
        return path
    }

    private func fill(_ points: [(CGFloat, CGFloat)], _ color: Color) { ctx.fill(poly(points), with: .color(color)) }

    /// The same shape on both sides.
    private func both(_ points: [(CGFloat, CGFloat)], _ color: Color) {
        fill(points, color)
        fill(points.map { (1 - $0.0, $0.1) }, color)
    }

    private func wire(_ path: Path, _ color: Color? = nil, _ width: CGFloat = 1) {
        ctx.stroke(path, with: .color(color ?? metal), style: StrokeStyle(lineWidth: line * width, lineCap: .round, lineJoin: .round))
    }

    private func wire(_ points: [(CGFloat, CGFloat)], closed: Bool = true, _ color: Color? = nil) { wire(poly(points, closed: closed), color) }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: (x - r) * s, y: (y - r) * s, width: r * 2 * s, height: r * 2 * s))
    }

    func paint() {
        if rank != nil, tier >= .platinum { ticks() }
        drape()
        rod()
        pennant()
        ornament()
    }

    // MARK: Cloth

    private func drape() {
        let right = 1 - left
        guard rank != nil else {
            fill([(left, top), (right, top), (right, 0.76), (0.5, 0.91), (left, 0.76)], cloth)
            return
        }
        // Behind: a long cloth cut into two tails from gold up, a short one for bronze and silver.
        if tier >= .gold {
            let end: CGFloat = tier >= .diamond ? 0.97 : 0.93
            both([(left - 0.03, top), (0.5, top), (0.5, end - 0.11), (left - 0.03, end)], back)
            if !isSmall {
                both([(left - 0.03, end - 0.085), (0.5, end - 0.195), (0.5, end - 0.165), (left - 0.03, end - 0.055)],
                     tier >= .platinum ? accent : cloth)
            }
        } else if tier >= .bronze {
            fill([(left - 0.03, top), (right + 0.03, top), (right + 0.03, 0.7), (0.5, 0.86), (left - 0.03, 0.7)], back)
        }
        // Wings for the top two.
        if tier >= .diamond {
            both([(left - 0.03, 0.36), (left - 0.12, 0.42), (left - 0.12, 0.62), (left - 0.03, 0.7)], cloth)
            both([(left - 0.03, 0.46), (left - 0.12, 0.52), (left - 0.12, 0.57), (left - 0.03, 0.51)], accent)
        }
        // In front: one cloth to a point.
        let front: [(CGFloat, CGFloat)] = [(left, top), (right, top), (right, 0.755), (0.5, 0.905), (left, 0.755)]
        fill(front, cloth)
        var on = ctx
        on.clip(to: poly(front))
        func band(_ y: CGFloat, _ height: CGFloat, _ color: Color) {
            on.fill(poly([(left, y), (0.5, y + 0.15), (right, y), (right, y + height), (0.5, y + 0.15 + height), (left, y + height)]), with: .color(color))
        }
        // A shaded shoulder where the cloth folds over the rod.
        if tier >= .silver, !isSmall { on.fill(poly([(left, top), (right, top), (right, top + 0.055), (left, top + 0.055)]), with: .color(back.opacity(0.65))) }
        switch tier {
        case .copper, .bronze, .silver: break
        case .gold:
            band(0.69, 0.02, accent)
        case .platinum:
            band(0.47, 0.045, accent); band(0.69, 0.02, accent)
        case .emerald:
            band(0.38, 0.045, accent); band(0.47, 0.045, back); band(0.56, 0.045, accent); band(0.69, 0.02, accent)
        case .diamond:
            band(0.34, 0.03, accent); band(0.4, 0.075, back); band(0.505, 0.03, accent); band(0.565, 0.075, back); band(0.69, 0.022, accent)
        case .champion:
            band(0.34, 0.05, accent); band(0.425, 0.03, back); band(0.49, 0.05, accent); band(0.575, 0.03, back); band(0.67, 0.035, accent)
        }
        // The pennant's hard shadow.
        let end = pennantEnd + 0.038
        on.fill(poly([(pennantLeft + 0.012, top), (1 - pennantLeft - 0.012, top), (1 - pennantLeft - 0.012, end), (0.5, end + drop), (pennantLeft + 0.012, end)]),
                with: .color(.black.opacity(0.32)))
    }

    /// Clock marks either side, from platinum up.
    private func ticks() {
        let count = tier == .platinum ? 3 : tier == .emerald ? 5 : 7
        let reach: CGFloat = tier >= .diamond ? 0.475 : 0.425
        for i in 0..<count where !isSmall || i.isMultiple(of: 2) {
            let angle = (CGFloat(i) - CGFloat(count - 1) / 2) * .pi / 13
            let long = (i - count / 2).isMultiple(of: 2)
            for side in [CGFloat(1), -1] {
                let from = reach - (long ? 0.075 : 0.045)
                wire([(0.5 + side * cos(angle) * from, 0.54 + sin(angle) * from), (0.5 + side * cos(angle) * reach, 0.54 + sin(angle) * reach)],
                     closed: false, accent)
            }
        }
    }

    // MARK: Hardware

    /// A hollow rod, and from bronze up a clasp that holds the pennant to it.
    private func rod() {
        let height: CGFloat = 0.058
        let wide: CGFloat = 0.325
        wire(Path(roundedRect: CGRect(x: (0.5 - wide) * s, y: (top - height) * s, width: wide * 2 * s, height: height * s),
                  cornerRadius: height / 2 * s))
    }

    private func pennant() {
        let l = pennantLeft, r = 1 - pennantLeft, end = pennantEnd
        let start: CGFloat = top - 0.012
        let shape = poly([(l, start), (r, start), (r, end), (0.5, end + drop), (l, end)])
        ctx.fill(shape, with: .color(Color(hex: "08090B")))
        if rank != nil, tier >= .bronze, !isSmall {
            for x in [l + 0.035, r - 0.035] {
                wire(Path(roundedRect: CGRect(x: (x - 0.016) * s, y: (top - 0.075) * s, width: 0.032 * s, height: 0.1 * s), cornerRadius: 0.016 * s))
            }
        }
        var on = ctx
        on.clip(to: shape)
        guard let rank else {
            fillText("?", y: 0.46, height: 0.19, color: .white)
            return
        }
        // Chevrons stack up from the point.
        let count = rank.division.map { Rank.divisions - $0 } ?? 4
        let thick: CGFloat = isSmall ? 0.03 : 0.0165, gap: CGFloat = isSmall ? 0.055 : 0.0335
        for i in 0..<(isSmall ? min(count, 2) : count) {
            let y = end - 0.018 - thick - CGFloat(i) * gap
            on.fill(poly([(l, y), (0.5, y + drop), (r, y), (r, y + thick), (0.5, y + drop + thick), (l, y + thick)]),
                    with: .color(rank == .champion ? accent : .white))
        }
        if rank == .champion {
            ctx.fill(star(0.5, 0.435, outer: 0.125, inner: 0.052), with: .color(.white))
        } else if rank.division == 1 {
            hourglass(x: 0.5, y: 0.43, width: 0.15, height: 0.21)
        } else if let numeral = rank.numeral {
            fillText(numeral, y: rank.division == 5 ? 0.45 : 0.43, height: 0.195, color: .white)
        }
    }

    /// Division I: a solid hourglass.
    private func hourglass(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        let w = width / 2, h = height / 2, cap: CGFloat = 0.028
        fill([(x - w, y - h), (x + w, y - h), (x + w, y - h + cap), (x - w, y - h + cap)], .white)
        fill([(x - w, y + h - cap), (x + w, y + h - cap), (x + w, y + h), (x - w, y + h)], .white)
        let i = w * 0.82, from = h - cap - 0.011
        fill([(x - i, y - from), (x + i, y - from), (x + 0.012, y), (x + i, y + from), (x - i, y + from), (x - 0.012, y)], .white)
    }

    // MARK: On top

    /// One line drawing per tier, standing on the rod.
    private func ornament() {
        guard rank != nil else { return }
        let base: CGFloat = top - 0.058
        func stem(_ y: CGFloat) { wire([(0.5, y), (0.5, base)], closed: false) }
        switch tier {
        case .copper:
            wire(circle(0.5, base - 0.047, 0.036)); stem(base - 0.011)
        case .bronze:
            wire([(0.455, 0.07), (0.545, 0.07), (0.5, 0.125), (0.545, 0.18), (0.455, 0.18), (0.5, 0.125)]); stem(0.18)
        case .silver:
            // An alarm clock.
            wire(circle(0.5, 0.135, 0.05)); stem(0.185)
            wire([(0.5, 0.11), (0.5, 0.137), (0.517, 0.147)], closed: false)
            wire([(0.425, 0.09), (0.452, 0.066)], closed: false); wire([(0.575, 0.09), (0.548, 0.066)], closed: false)
        case .gold:
            // A stopwatch.
            wire(circle(0.5, 0.125, 0.06)); stem(0.185)
            wire([(0.5, 0.065), (0.5, 0.036)], closed: false); wire([(0.475, 0.032), (0.525, 0.032)], closed: false)
            wire([(0.5, 0.125), (0.526, 0.099)], closed: false); wire([(0.557, 0.066), (0.571, 0.052)], closed: false)
        case .platinum:
            // An hourglass with light either side.
            wire([(0.44, 0.03), (0.56, 0.03), (0.5, 0.1), (0.56, 0.17), (0.44, 0.17), (0.5, 0.1)]); stem(0.17)
            for side in [CGFloat(1), -1] {
                wire([(0.5 + side * 0.1, 0.1), (0.5 + side * 0.15, 0.1)], closed: false)
                wire([(0.5 + side * 0.095, 0.055), (0.5 + side * 0.13, 0.035)], closed: false)
            }
        case .emerald:
            // A step cut stone.
            wire([(0.46, 0.025), (0.54, 0.025), (0.58, 0.065), (0.58, 0.13), (0.54, 0.17), (0.46, 0.17), (0.42, 0.13), (0.42, 0.065)])
            wire([(0.475, 0.07), (0.525, 0.07), (0.525, 0.125), (0.475, 0.125)]); stem(0.17)
        case .diamond:
            // A kite cut stone between two small ones.
            wire([(0.5, 0.015), (0.575, 0.075), (0.5, 0.18), (0.425, 0.075)])
            wire([(0.425, 0.075), (0.5, 0.1), (0.575, 0.075)], closed: false); wire([(0.5, 0.1), (0.5, 0.18)], closed: false); stem(0.18)
            for side in [CGFloat(1), -1] {
                let x = 0.5 + side * 0.15
                wire([(x, 0.09), (x + 0.032, 0.125), (x, 0.17), (x - 0.032, 0.125)]); wire([(x, 0.17), (x, base)], closed: false)
            }
        case .champion:
            wire([(0.375, 0.055), (0.445, 0.105), (0.5, 0.02), (0.555, 0.105), (0.625, 0.055), (0.6, 0.175), (0.4, 0.175)], accent)
            wire([(0.46, 0.14), (0.54, 0.14)], closed: false, accent); wire([(0.5, 0.175), (0.5, base)], closed: false, accent)
        }
    }

    // MARK: Pieces

    private func star(_ x: CGFloat, _ y: CGFloat, outer: CGFloat, inner: CGFloat) -> Path {
        poly((0..<10).map { i in
            let angle = CGFloat(i) * .pi / 5 - .pi / 2
            let r = i.isMultiple(of: 2) ? outer : inner
            return (x + cos(angle) * r, y + sin(angle) * r)
        })
    }

    private func fillText(_ text: String, y: CGFloat, height: CGFloat, color: Color) {
        let font = NSFont.systemFont(ofSize: 100, weight: .heavy, width: .compressed)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .kern: 9]))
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
        var place = CGAffineTransform(translationX: 0.5 * s, y: y * s).scaledBy(x: scale, y: -scale)
            .translatedBy(x: -bounds.midX, y: -font.capHeight / 2)
        ctx.fill(Path(glyphs.copy(using: &place) ?? glyphs), with: .color(color))
    }
}
