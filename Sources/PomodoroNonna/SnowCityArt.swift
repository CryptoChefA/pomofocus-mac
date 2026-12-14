import CoreGraphics
import Foundation

/// The painting behind the First Snow theme: city towers at dusk in red, gold and plum, a
/// lit tree and people out in the snow. It's built from thousands of brush dabs, the same
/// every time, and painted once.
enum SnowCityArt {
    static let size = CGSize(width: 2000, height: 1250)

    static func paint() -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        // Measured from the top left, like the rest of the app.
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        var brush = Brush(ctx: ctx)
        sky(&brush)
        distance(&brush)
        towers(&brush)
        street(&brush)
        snow(&brush)
        tree(&brush, x: 1690, foot: 1120, height: 470)
        people(&brush)
        flakesAndGrain(&brush)
        return ctx.makeImage()
    }

    private struct Brush {
        let ctx: CGContext
        private var state: UInt64 = 0x51C7

        init(ctx: CGContext) { self.ctx = ctx }

        mutating func random(_ low: Double, _ high: Double) -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return low + (high - low) * Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }

        /// A colour near `hex`, as paint never mixes the same way twice.
        mutating func color(_ hex: UInt32, vary: Double = 0.05, alpha: Double = 1) -> CGColor {
            let all = random(-vary, vary)
            func part(_ shift: UInt32) -> Double { min(1, max(0, Double((hex >> shift) & 0xFF) / 255 + all)) }
            return CGColor(srgbRed: part(16) + random(-vary, vary) * 0.35, green: part(8) + random(-vary, vary) * 0.35,
                           blue: part(0) + random(-vary, vary) * 0.35, alpha: alpha)
        }

        /// One stroke of a flat brush.
        mutating func dab(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ hex: UInt32, vary: Double = 0.05, alpha: Double = 0.8, turn: Double = 0.1) {
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: random(-turn, turn))
            ctx.setFillColor(color(hex, vary: vary, alpha: alpha))
            ctx.addPath(CGPath(roundedRect: CGRect(x: -w / 2, y: -h / 2, width: w, height: h), cornerWidth: min(w, h) * 0.3, cornerHeight: min(w, h) * 0.3, transform: nil))
            ctx.fillPath()
            ctx.restoreGState()
        }

        func fill(_ points: [CGPoint], _ color: CGColor) {
            ctx.addLines(between: points)
            ctx.closePath()
            ctx.setFillColor(color)
            ctx.fillPath()
        }
    }

    private static func mix(_ a: UInt32, _ b: UInt32, _ t: Double) -> UInt32 {
        func part(_ s: UInt32) -> UInt32 { UInt32(Double((a >> s) & 0xFF) * (1 - t) + Double((b >> s) & 0xFF) * t) << s }
        return part(16) | part(8) | part(0)
    }

    // MARK: The scene

    private static func sky(_ b: inout Brush) {
        b.ctx.setFillColor(b.color(0x3F5A50, vary: 0))
        b.ctx.fill(CGRect(origin: .zero, size: size))
        for _ in 0..<9000 {
            let y = b.random(0, 1060), t = y / 1060
            let hex = b.random(0, 1) < 0.06 ? 0x5F7768 : mix(0x2F483F, 0x6C8676, t * t)
            b.dab(b.random(0, 2000), y, b.random(26, 90), b.random(7, 20), hex, vary: 0.028, alpha: 0.42, turn: 0.35)
        }
    }

    private static func distance(_ b: inout Brush) {
        var x = -20.0
        while x < 2020 {
            let w = b.random(50, 120), top = b.random(690, 880)
            let hex: UInt32 = [0x5B6F68, 0x66606A, 0x735A5E, 0x5F7468][Int(b.random(0, 3.99))]
            for _ in 0..<Int(w * (1060 - top) / 260) {
                b.dab(x + b.random(0, w), b.random(top, 1060), b.random(14, 34), b.random(16, 44), hex, vary: 0.04, alpha: 0.55)
            }
            x += w * b.random(0.8, 1.2)
        }
    }

    /// A tower that steps in as it rises: widths as shares of its own, from the street up.
    private static func tower(_ b: inout Brush, x: Double, w: Double, top: Double, tiers: [(to: Double, width: Double)],
                              body: UInt32, lit: UInt32, shade: UInt32, crown: UInt32, window: UInt32, spire: Double, bead: UInt32? = nil) {
        let foot = 1070.0, tall = foot - top
        var from = 0.0
        for (n, tier) in tiers.enumerated() {
            let half = w * tier.width / 2
            let low = foot - tall * from, high = foot - tall * tier.to
            let isCrown = n == tiers.count - 1 && tiers.count > 2
            let base = isCrown ? crown : body
            let taper = half * (isCrown ? 0.72 : 0.97)
            b.fill([CGPoint(x: x - half, y: low), CGPoint(x: x + half, y: low), CGPoint(x: x + taper, y: high), CGPoint(x: x - taper, y: high)], b.color(base, vary: 0.01))
            // Upright strokes, lighter on the left where the light falls.
            for _ in 0..<Int(half * (low - high) / 70) {
                let across = b.random(-1, 1)
                let hex = isCrown ? crown : across < -0.35 ? lit : across > 0.45 ? shade : body
                let y = b.random(high, low)
                b.dab(x + across * half * 0.96, y, b.random(6, 15), b.random(16, 46), hex, vary: 0.06, alpha: 0.6, turn: 0.06)
            }
            // Windows, some lit, none quite in line.
            let columns = max(2, Int(half * 2 / 19))
            var y = high + 16
            while y < low - 8 {
                for c in 0..<columns where b.random(0, 1) < 0.8 {
                    let wx = x - half * 0.86 + (Double(c) + 0.5) * half * 1.72 / Double(columns)
                    let hex = b.random(0, 1) < 0.16 ? 0xF7DC8C : window
                    b.dab(wx + b.random(-1.5, 1.5), y + b.random(-2, 2), b.random(5, 8), b.random(9, 14), hex, vary: 0.08, alpha: 0.78)
                }
                y += 23
            }
            // A ledge of snow on each step.
            if n < tiers.count - 1 {
                for _ in 0..<Int(half / 5) { b.dab(x + b.random(-half, half), high + b.random(-3, 3), b.random(10, 22), b.random(3, 6), 0xD9DCC8, vary: 0.05, alpha: 0.6) }
            }
            from = tier.to
        }
        for i in 0..<Int(spire / 7) {
            let t = Double(i) / (spire / 7)
            b.dab(x + b.random(-1, 1), top - t * spire, 13 * (1 - t) + 3, 13, crown, vary: 0.05, alpha: 0.9, turn: 0.05)
        }
        if let bead { for _ in 0..<14 { b.dab(x + b.random(-6, 6), top - spire * 0.35 + b.random(-7, 7), 10, 10, bead, vary: 0.08, alpha: 0.75, turn: 1) } }
    }

    private static func towers(_ b: inout Brush) {
        let red: (UInt32, UInt32, UInt32) = (0xB9393A, 0xD95446, 0x7A2C3C)
        let gold: (UInt32, UInt32, UInt32) = (0xD6A84A, 0xF0CE7C, 0x94703F)
        let plum: (UInt32, UInt32, UInt32) = (0x54425A, 0x75607A, 0x382E45)
        func block(_ x: Double, _ w: Double, _ top: Double, _ c: (UInt32, UInt32, UInt32), _ window: UInt32) {
            tower(&b, x: x, w: w, top: top, tiers: [(1, 1)], body: c.0, lit: c.1, shade: c.2, crown: c.2, window: window, spire: 0)
        }
        block(60, 150, 640, plum, 0x2C2638)
        block(1960, 130, 600, red, 0x4E2336)
        tower(&b, x: 1830, w: 150, top: 500, tiers: [(0.62, 1), (0.86, 0.76), (1, 0.5)], body: plum.0, lit: plum.1, shade: plum.2, crown: 0x3B5A50, window: 0x2A2436, spire: 90)
        block(1490, 170, 690, red, 0x57263A)
        block(690, 130, 600, gold, 0x6B5A4A)
        // The tall gold one, left of the middle.
        tower(&b, x: 470, w: 230, top: 250, tiers: [(0.5, 1), (0.74, 0.82), (0.89, 0.62), (1, 0.42)], body: gold.0, lit: gold.1, shade: gold.2, crown: 0x3A3040, window: 0x55606A, spire: 150)
        block(250, 190, 590, red, 0x57263A)
        tower(&b, x: 1290, w: 190, top: 390, tiers: [(0.48, 1), (0.78, 0.74), (1, 0.46)], body: red.0, lit: red.1, shade: red.2, crown: 0x4A3350, window: 0x4C2238, spire: 70, bead: 0xF2B544)
        block(1120, 150, 660, plum, 0x2C2638)
        block(1400, 90, 640, gold, 0x6B5A4A)
        tower(&b, x: 880, w: 170, top: 480, tiers: [(0.55, 1), (0.82, 0.72), (1, 0.44)], body: plum.0, lit: plum.1, shade: plum.2, crown: 0x35564C, window: 0x2A2436, spire: 120)
        block(1005, 110, 740, red, 0x57263A)
        block(600, 110, 790, plum, 0x2C2638)
    }

    /// Haze and lights where the towers meet the snow.
    private static func street(_ b: inout Brush) {
        for _ in 0..<1500 {
            let y = b.random(960, 1090)
            let hex: UInt32 = [0x3E3A48, 0x5A4652, 0x55685F, 0x74403F][Int(b.random(0, 3.99))]
            b.dab(b.random(0, 2000), y, b.random(14, 40), b.random(10, 34), hex, vary: 0.05, alpha: 0.2 + 0.4 * (y - 960) / 130)
        }
        for _ in 0..<150 { b.dab(b.random(0, 2000), b.random(960, 1075), b.random(4, 9), b.random(4, 9), b.random(0, 1) < 0.7 ? 0xF6CF78 : 0xE4614E, vary: 0.08, alpha: 0.8, turn: 1) }
    }

    private static func bank(_ x: Double) -> Double { 1082 + 24 * sin(x / 310 + 0.6) + 10 * sin(x / 120) }

    private static func snow(_ b: inout Brush) {
        var edge = [CGPoint(x: 0, y: 1250)]
        for x in stride(from: 0.0, through: 2000, by: 20) { edge.append(CGPoint(x: x, y: bank(x))) }
        b.fill(edge + [CGPoint(x: 2000, y: 1250)], b.color(0xB9C2B0, vary: 0))
        for _ in 0..<3600 {
            let x = b.random(0, 2000), top = bank(x), y = b.random(top, 1250)
            // Long sage shadows lying across the cream.
            let shadow = sin(x / 260 + (y - 1080) / 34) > 0.35
            b.dab(x, y + 5, b.random(40, 120), b.random(6, 15), shadow ? 0x7F9687 : 0xDCDCC8, vary: 0.035, alpha: 0.5, turn: 0.14)
        }
    }

    private static func tree(_ b: inout Brush, x: Double, foot: Double, height: Double) {
        for _ in 0..<700 {
            // A glow on the air around it.
            let a = b.random(0, 2 * .pi), r = b.random(0, 1)
            b.dab(x + cos(a) * r * 210, foot - height * 0.42 + sin(a) * r * 300, b.random(20, 50), b.random(12, 28), 0xE9C46E, vary: 0.04, alpha: 0.07, turn: 0.6)
        }
        for _ in 0..<2600 {
            let up = 1 - sqrt(b.random(0, 1)), tier = 0.82 + 0.18 * (1 - (up * 7).truncatingRemainder(dividingBy: 1))
            let half = height * 0.29 * (1 - up) * tier, across = b.random(-1, 1)
            let pick = b.random(0, 1)
            let hex: UInt32 = pick < 0.36 ? (across < 0.2 ? 0xF3E6B4 : 0xD8B968) : pick < 0.66 ? 0x4E7360 : pick < 0.82 ? 0x345346 : pick < 0.94 ? 0xF4C653 : 0xD9503F
            b.dab(x + across * half, foot - up * height, b.random(7, 19), b.random(6, 13), hex, vary: 0.06, alpha: 0.8, turn: 0.8)
        }
        for _ in 0..<26 { b.dab(x + b.random(-8, 8), foot - height - 6 + b.random(-10, 10), 12, 12, 0xFFE39A, vary: 0.05, alpha: 0.7, turn: 1) }
    }

    private static func people(_ b: inout Brush) {
        let coats: [UInt32] = [0x1F2430, 0x2B2638, 0x1F2430, 0xB23A37, 0x2F4A40, 0x3B2A35, 0x1F2430, 0xC9893B]
        let places: [(Double, Double)] = [(120, 0.8), (165, 0.9), (330, 1.05), (560, 0.75), (600, 0.7), (760, 1.2), (822, 1.1), (985, 0.7), (1060, 0.85),
                                          (1100, 0.9), (1240, 0.7), (1370, 1.1), (1440, 0.8), (1540, 1.0), (1590, 0.85), (1830, 1.0), (1880, 0.9), (1950, 0.75)]
        for (i, place) in places.enumerated() {
            let s = place.1 * 78, x = place.0, y = bank(x) + 12 + place.1 * 14
            let coat = coats[(i * 5 + 3) % coats.count]
            // The shadow first, then legs, coat and head.
            for _ in 0..<7 { b.dab(x + b.random(0, s * 0.5), y + b.random(-2, 5), s * 0.4, 6, 0x64796D, vary: 0.04, alpha: 0.4) }
            for side in [-1.0, 1.0] { b.dab(x + side * s * 0.09, y - s * 0.12, s * 0.1, s * 0.3, 0x1A1E28, vary: 0.02, alpha: 0.95, turn: 0.16) }
            for _ in 0..<16 {
                let up = b.random(0.22, 0.78)
                b.dab(x + b.random(-1, 1) * s * 0.13, y - s * up, s * (0.3 - 0.14 * up), s * 0.22, coat, vary: 0.05, alpha: 0.8, turn: 0.2)
            }
            b.dab(x, y - s * 0.89, s * 0.15, s * 0.17, 0xB98E74, vary: 0.04, alpha: 0.95)
            b.dab(x, y - s * 0.97, s * 0.2, s * 0.1, i.isMultiple(of: 3) ? 0xC5433C : 0x1A1E28, vary: 0.03, alpha: 0.95)
        }
    }

    private static func flakesAndGrain(_ b: inout Brush) {
        for _ in 0..<190 { let s = b.random(3, 9); b.dab(b.random(0, 2000), b.random(0, 1080), s, s, 0xEEF0E2, vary: 0.03, alpha: b.random(0.35, 0.85), turn: 1) }
        // Canvas showing through.
        for _ in 0..<26000 { b.dab(b.random(0, 2000), b.random(0, 1250), b.random(2, 6), 1.2, b.random(0, 1) < 0.5 ? 0xFFFFFF : 0x000000, vary: 0, alpha: 0.05, turn: 0.05) }
    }
}
