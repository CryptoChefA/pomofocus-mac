import SwiftUI

/// The Dark Deco theme's scene: a brass sunburst rising behind a stepped skyline, with
/// nested corner lines. Drawn once for each window size, with nothing moving.
struct DecoScene: View {
    var body: some View {
        Canvas { context, size in DecoArt.draw(in: &context, size: size) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private enum DecoArt {
    static func draw(in ctx: inout GraphicsContext, size: CGSize) {
        let brass = Color(hex: "D8A648")
        let w = size.width, h = size.height
        let foot = CGPoint(x: w / 2, y: h)
        let reach = hypot(w / 2, h) * 0.95

        // The fan: wedges of light, every other one filled, fading as they climb.
        let wedges = 26
        for i in 0..<wedges {
            let from = Double.pi * (1 + Double(i) / Double(wedges)), to = Double.pi * (1 + Double(i + 1) / Double(wedges))
            var wedge = Path()
            wedge.move(to: foot)
            wedge.addLine(to: CGPoint(x: foot.x + cos(from) * reach, y: foot.y + sin(from) * reach))
            wedge.addLine(to: CGPoint(x: foot.x + cos(to) * reach, y: foot.y + sin(to) * reach))
            wedge.closeSubpath()
            let light = Gradient(colors: [brass.opacity(0.26), brass.opacity(0.085), brass.opacity(0.02)])
            if i.isMultiple(of: 2) { ctx.fill(wedge, with: .radialGradient(light, center: foot, startRadius: 0, endRadius: reach)) }
            ctx.stroke(wedge, with: .radialGradient(light, center: foot, startRadius: 0, endRadius: reach), lineWidth: 0.8)
        }
        for (radius, strength) in [(0.5, 0.3), (0.515, 0.15), (0.74, 0.2), (0.755, 0.1)] {
            let r = h * radius
            ctx.stroke(Path(ellipseIn: CGRect(x: foot.x - r, y: foot.y - r, width: r * 2, height: r * 2)), with: .color(brass.opacity(strength)), lineWidth: 1)
        }

        // Towers either side of a tall one: centre, width and height as shares of the window,
        // then how many times each steps in.
        let towers: [(x: Double, width: Double, height: Double, steps: Int)] = [
            (0.04, 0.10, 0.20, 2), (0.13, 0.08, 0.13, 1), (0.21, 0.09, 0.26, 3), (0.30, 0.08, 0.16, 2), (0.385, 0.08, 0.21, 2),
            (0.5, 0.12, 0.36, 4),
            (0.615, 0.08, 0.21, 2), (0.70, 0.08, 0.16, 2), (0.79, 0.09, 0.26, 3), (0.87, 0.08, 0.13, 1), (0.96, 0.10, 0.20, 2),
        ]
        for tower in towers.sorted(by: { $0.height > $1.height }) {
            let middle = w * tower.x, half = w * tower.width / 2, top = h * (1 - tower.height), tall = h * tower.height
            var right: [CGPoint] = [CGPoint(x: half, y: h)]
            for step in 0...tower.steps {
                let inset = half * (1 - 0.2 * Double(step))
                right.append(CGPoint(x: inset, y: h - tall * (0.55 + 0.45 * Double(step) / Double(tower.steps + 1))))
                let next: CGFloat = step == tower.steps ? 0 : half * (1 - 0.2 * Double(step + 1))
                right.append(CGPoint(x: next, y: right[right.count - 1].y))
            }
            var shape = Path()
            shape.addLines(right.map { CGPoint(x: middle + $0.x, y: $0.y) } + right.reversed().map { CGPoint(x: middle - $0.x, y: $0.y) })
            let edge = GraphicsContext.Shading.linearGradient(Gradient(colors: [brass.opacity(0.75), brass.opacity(0.16)]),
                                                              startPoint: CGPoint(x: middle, y: top), endPoint: CGPoint(x: middle, y: h))
            ctx.fill(shape, with: .linearGradient(Gradient(colors: [Color(hex: "15130F"), Color(hex: "08090B")]),
                                                  startPoint: CGPoint(x: middle, y: top), endPoint: CGPoint(x: middle, y: h)))
            ctx.stroke(shape, with: edge, lineWidth: 1)
            // Ribs up the front, and a mast.
            var lines = Path()
            for rib in [-0.12, 0.0, 0.12] {
                lines.move(to: CGPoint(x: middle + half * rib * 2, y: h))
                lines.addLine(to: CGPoint(x: middle + half * rib * 2, y: h - tall * 0.52))
            }
            let roof: CGFloat = right[right.count - 1].y
            lines.move(to: CGPoint(x: middle, y: roof))
            lines.addLine(to: CGPoint(x: middle, y: roof - tall * 0.16))
            ctx.stroke(lines, with: edge, lineWidth: 0.8)
        }

        // Nested, stepped lines in the top corners.
        for (side, x) in [(1.0, 0.0), (-1.0, w)] {
            for i in 0..<3 {
                let inset = 14 + Double(i) * 7, long = 150 - Double(i) * 34, notch = 16.0
                var corner = Path()
                corner.move(to: CGPoint(x: x + side * inset, y: inset + long))
                corner.addLine(to: CGPoint(x: x + side * inset, y: inset + notch))
                corner.addLine(to: CGPoint(x: x + side * (inset + notch), y: inset + notch))
                corner.addLine(to: CGPoint(x: x + side * (inset + notch), y: inset))
                corner.addLine(to: CGPoint(x: x + side * (inset + long), y: inset))
                ctx.stroke(corner, with: .color(brass.opacity(0.5 - Double(i) * 0.13)), lineWidth: 1)
            }
        }
    }
}
