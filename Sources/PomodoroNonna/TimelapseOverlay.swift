import AppKit
import CoreText
import CoreVideo

/// What the timer knows about the block being filmed.
struct TimelapseLive: Sendable, Equatable {
    var block: Int
    var list: String?
    /// The session's focus time at `asOf`, the moment the timer last started or stopped.
    var focusedSeconds: TimeInterval = 0
    var asOf = Date()

    /// Focus so far, for a frame taken while the block counts. Time with the camera off
    /// counts too, so it ends on the same number as the end card.
    func focused(at now: Date) -> TimeInterval { focusedSeconds + max(0, now.timeIntervalSince(asOf)) }
}

/// The numbers for the last two seconds of the movie.
struct TimelapseEndCard: Sendable {
    var focusedSeconds: Int
    var blocks: Int
    var topList: String?
    var streakDays: Int
    /// "2:10 to 6:45 PM", unless the time of day is off.
    var hours: String?
    /// The word for the session's average block rating, if any were rated.
    var quality: String?
}

/// The time of day on a video.
enum TimelapseClock {
    /// Moves in steps of five minutes: a long session plays in 20 seconds, and single
    /// minutes would change too fast to read.
    static func step(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 300).rounded(.down) * 300)
    }

    static func text(_ date: Date, style: Date.FormatStyle = Date.FormatStyle(date: .omitted, time: .shortened)) -> String {
        step(date).formatted(style)
    }

    /// "2:10 to 6:45 PM", with AM or PM once when both ends share it. These are exact.
    static func range(_ start: Date, _ end: Date, style: Date.FormatStyle = Date.FormatStyle(date: .omitted, time: .shortened)) -> String {
        let from = start.formatted(style), to = end.formatted(style)
        if let a = from.lastIndex(where: \.isWhitespace), let b = to.lastIndex(where: \.isWhitespace),
           from[a...].dropFirst() == to[b...].dropFirst(), !from[a...].contains(where: \.isNumber) {
            return "\(from[..<a]) to \(to)"
        }
        return "\(from) to \(to)"
    }
}

/// The session as a line: it climbs while you focus and runs flat on a break, so every
/// session draws its own shape. Only the corners are kept.
struct FocusTrace: Sendable {
    /// Seconds since the first frame, and seconds focused by then.
    private(set) var corners: [CGPoint] = [.zero]
    private(set) var last: CGPoint = .zero
    /// Where each block ended.
    private(set) var ends: [CGPoint] = []
    private var block: Int?

    mutating func add(wall: TimeInterval, focus: TimeInterval, afterGap: Bool, block: Int? = nil) {
        // The first frame of a new block: the one before it ended where the line stood.
        if let block, let before = self.block, block > before { ends.append(last) }
        self.block = block ?? self.block
        // The part of the gap with no focus in it runs flat. With only the camera off, focus
        // went on, and the line climbs on.
        let rest = (wall - last.x) - (focus - last.y)
        if afterGap, rest > 1 {
            corners.append(last)
            corners.append(CGPoint(x: last.x + rest, y: last.y))
        }
        last = CGPoint(x: wall, y: focus)
    }

    /// The corners, with every break widened to at least a tenth of the session so a short
    /// break still shows as a step.
    var points: [CGPoint] { shape.points }

    /// `points`, and where the block ends fall on them.
    var shape: (points: [CGPoint], ends: [CGPoint]) {
        let raw = corners + [last]
        let minimum = 0.1 * max(last.x, 1)
        var out = [raw[0]], shift: CGFloat = 0
        var marks: [CGPoint] = [], waiting = ends[...]
        for i in 1..<raw.count {
            let a = raw[i - 1], b = raw[i]
            // An end at the start of a break sits before the widening, not after it.
            while let end = waiting.first, end.x <= a.x || (b.y > a.y && end.x <= b.x) {
                marks.append(CGPoint(x: end.x + shift, y: end.y))
                waiting.removeFirst()
            }
            if b.y == a.y, b.x > a.x { shift += max(0, minimum - (b.x - a.x)) }
            out.append(CGPoint(x: b.x + shift, y: b.y))
        }
        return (out, marks)
    }
}

/// Drawing on camera frames. Each overlay is drawn once into a small RGBA layer covering
/// only the part of the frame it uses, then mixed into the frame: straight into the
/// brightness and colour planes for the camera's own YUV frames, so the frame is never
/// converted as a whole.
enum TimelapseOverlay {
    static let gold = CGColor(srgbRed: 232 / 255, green: 196 / 255, blue: 120 / 255, alpha: 1)
    private static let icon: CGImage? = {
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
              let image = NSImage(contentsOf: url) else { return nil }
        var rect = CGRect(x: 0, y: 0, width: 128, height: 128)
        return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }()

    // MARK: The two overlays

    /// While the timelapse plays: the line drawing itself, focus so far, the block, and
    /// the time of day if `clock` has one.
    static func drawLive(on buffer: CVPixelBuffer, focused: TimeInterval, trace: FocusTrace, live: TimelapseLive?, clock: Date? = nil) {
        let s = scale(of: buffer)
        draw(on: buffer, region: CGRect(x: 40 * s, y: 40 * s, width: 620 * s, height: 360 * s)) { ctx, origin in
            ctx.translateBy(x: -origin.x, y: -origin.y)
            shadow(ctx, s, blur: 8)
            // Fills its box over the first ten minutes, then keeps the whole session in view.
            let (shaped, ends) = trace.shape
            let span = max(shaped.last?.x ?? 0, 600)
            let box = CGRect(x: 70 * s, y: 250 * s, width: 300 * s, height: 120 * s)
            func place(_ p: CGPoint) -> CGPoint { CGPoint(x: box.minX + box.width * p.x / span, y: box.minY + box.height * p.y / span) }
            stroke(ctx, shaped.map(place), marks: ends.map(place), width: 7 * s)
            text(ctx, duration(focused), at: CGPoint(x: 70 * s, y: 135 * s), font: rounded(72 * s, .bold))
            var detail = live.map { "Block \($0.block)" } ?? ""
            if let list = live?.list { detail += detail.isEmpty ? list : "   \(list)" }
            if !detail.isEmpty {
                text(ctx, detail, at: CGPoint(x: 70 * s, y: 90 * s), font: NSFont.systemFont(ofSize: 30 * s, weight: .semibold), alpha: 0.88)
            }
        }
        let right = CGFloat(CVPixelBufferGetWidth(buffer)) - 70 * s
        draw(on: buffer, region: CGRect(x: right - 430 * s, y: 40 * s, width: 460 * s, height: (clock == nil ? 110 : 190) * s)) { ctx, origin in
            ctx.translateBy(x: -origin.x, y: -origin.y)
            shadow(ctx, s, blur: 6)
            wordmark(ctx, at: CGPoint(x: right - wordmarkWidth(32 * s), y: 70 * s), size: 32 * s, alpha: 0.85)
            guard let clock else { return }
            // On the same line as the focus time, across the frame.
            shadow(ctx, s, blur: 8)
            let time = TimelapseClock.text(clock), font = rounded(72 * s, .bold)
            text(ctx, time, at: CGPoint(x: right - textWidth(time, font), y: 135 * s), font: font)
        }
    }

    /// The last two seconds: a dark band with the session's numbers and its whole line.
    static func drawEndCard(on buffer: CVPixelBuffer, card: TimelapseEndCard, trace: FocusTrace) {
        let s = scale(of: buffer)
        let width = CGFloat(CVPixelBufferGetWidth(buffer)), height = CGFloat(CVPixelBufferGetHeight(buffer))
        draw(on: buffer, region: CGRect(x: 0, y: 0, width: width, height: height)) { ctx, _ in
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.2))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let band = 380 * s
            if let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: [CGColor(gray: 0, alpha: 0.7), CGColor(gray: 0, alpha: 0)] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(fade, start: .zero, end: CGPoint(x: 0, y: band), options: [])
            }
            var stats = [("Focused", duration(TimeInterval(card.focusedSeconds))), ("Blocks", "\(card.blocks)")]
            if let quality = card.quality { stats.append(("Focus quality", quality)) }
            if let list = card.topList {
                stats.append(("Top list", list))
            } else if card.streakDays > 1 {
                stats.append(("Streak", "\(card.streakDays) days"))
            }
            let labelFont = NSFont.systemFont(ofSize: 30 * s, weight: .semibold)
            // Everything stays left of the line: the numbers shrink first, then a long list name is cut.
            let gap = 80 * s, room = 1290 * s - gap * CGFloat(stats.count - 1)
            var size = 84 * s
            func column(_ i: Int) -> CGFloat {
                max(textWidth(stats[i].0, labelFont), textWidth(stats[i].1, NSFont.systemFont(ofSize: size, weight: .bold)))
            }
            func needed() -> CGFloat { stats.indices.reduce(0) { $0 + column($1) } }
            while needed() > room, size > 56 * s { size -= 4 * s }
            if card.topList != nil {
                var name = stats[stats.count - 1].1
                while needed() > room, name.count > 1 {
                    name.removeLast()
                    stats[stats.count - 1].1 = name.trimmingCharacters(in: .whitespaces) + "…"
                }
            }
            var x = 90 * s
            for (i, stat) in stats.enumerated() {
                text(ctx, stat.0, at: CGPoint(x: x, y: 238 * s), font: labelFont, alpha: 0.8)
                text(ctx, stat.1, at: CGPoint(x: x, y: 150 * s), font: NSFont.systemFont(ofSize: size, weight: .bold))
                x += column(i) + gap
            }
            if let hours = card.hours {
                text(ctx, hours, at: CGPoint(x: 90 * s, y: 70 * s), font: NSFont.systemFont(ofSize: 36 * s, weight: .semibold), alpha: 0.9)
            }
            // The whole session, from the bottom left to the top right.
            let (points, ends) = trace.shape
            let w = max(1, points.last?.x ?? 1), f = max(1, points.last?.y ?? 1)
            let box = CGRect(x: 1460 * s, y: 135 * s, width: 360 * s, height: 200 * s)
            func place(_ p: CGPoint) -> CGPoint { CGPoint(x: box.minX + box.width * p.x / w, y: box.minY + box.height * p.y / f) }
            stroke(ctx, points.map(place), marks: ends.map(place), width: 9 * s)
            wordmark(ctx, at: CGPoint(x: 1460 * s, y: 64 * s), size: 36 * s)
        }
    }

    // MARK: Pieces

    private static func scale(of buffer: CVPixelBuffer) -> CGFloat { CGFloat(CVPixelBufferGetWidth(buffer)) / 1920 }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }

    private static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? font
    }

    private static func shadow(_ ctx: CGContext, _ s: CGFloat, blur: CGFloat) {
        ctx.setShadow(offset: CGSize(width: 0, height: -2 * s), blur: blur * s, color: CGColor(gray: 0, alpha: 0.45))
    }

    private static func text(_ ctx: CGContext, _ string: String, at point: CGPoint, font: NSFont, alpha: CGFloat = 1) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [
            .font: font, .foregroundColor: NSColor(white: 1, alpha: alpha),
        ]))
        ctx.textPosition = point
        CTLineDraw(line, ctx)
    }

    private static func textWidth(_ string: String, _ font: NSFont) -> CGFloat {
        CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font])), nil, nil, nil))
    }

    private static func wordmarkWidth(_ size: CGFloat) -> CGFloat {
        (icon == nil ? 0 : size * 1.6) + textWidth("Pomofocus", NSFont.systemFont(ofSize: size, weight: .heavy))
    }

    private static func wordmark(_ ctx: CGContext, at point: CGPoint, size: CGFloat, alpha: CGFloat = 1) {
        var x = point.x
        if let icon {
            let side = size * 1.25
            ctx.setAlpha(alpha)
            ctx.draw(icon, in: CGRect(x: x, y: point.y - size * 0.2, width: side, height: side))
            ctx.setAlpha(1)
            x += side + size * 0.35
        }
        text(ctx, "Pomofocus", at: CGPoint(x: x, y: point.y), font: NSFont.systemFont(ofSize: size, weight: .heavy), alpha: alpha)
    }

    /// The line with its corners rounded off, so it reads as drawn rather than charted.
    /// `marks` are points on it that get a white dot.
    private static func stroke(_ ctx: CGContext, _ points: [CGPoint], marks: [CGPoint] = [], width: CGFloat) {
        guard points.count > 1 else { return }
        let path = CGMutablePath()
        path.move(to: points[0])
        for i in 1..<points.count - 1 {
            let a = points[i - 1], b = points[i], c = points[i + 1]
            path.addLine(to: CGPoint(x: b.x + (a.x - b.x) * 0.3, y: b.y + (a.y - b.y) * 0.3))
            path.addQuadCurve(to: CGPoint(x: b.x + (c.x - b.x) * 0.3, y: b.y + (c.y - b.y) * 0.3), control: b)
        }
        path.addLine(to: points[points.count - 1])
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(gold)
        ctx.addPath(path)
        ctx.strokePath()
        if let end = points.last {
            ctx.setFillColor(gold)
            ctx.fillEllipse(in: CGRect(x: end.x - width, y: end.y - width, width: width * 2, height: width * 2))
        }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        for mark in marks {
            var at = mark
            // On a rounded corner, sit on the curve.
            if let i = points.firstIndex(of: mark), i > 0, i < points.count - 1 {
                let a = points[i - 1], c = points[i + 1]
                at = CGPoint(x: mark.x + 0.075 * (a.x + c.x - 2 * mark.x), y: mark.y + 0.075 * (a.y + c.y - 2 * mark.y))
            }
            ctx.fillEllipse(in: CGRect(x: at.x - width, y: at.y - width, width: width * 2, height: width * 2))
        }
    }

    // MARK: Mixing a layer into a frame

    /// Draws into an RGBA layer the size of `region` (in frame points, origin bottom left;
    /// the closure gets the region's origin) and mixes it into the frame.
    private static func draw(on buffer: CVPixelBuffer, region proposed: CGRect, _ body: (CGContext, CGPoint) -> Void) {
        let frameW = CVPixelBufferGetWidth(buffer), frameH = CVPixelBufferGetHeight(buffer)
        // Whole, even pixels inside the frame, so the half-size colour plane lines up.
        let x0 = max(0, Int(proposed.minX) / 2 * 2), y0 = max(0, Int(proposed.minY) / 2 * 2)
        let w = min(frameW - x0, Int(proposed.width.rounded(.up)) / 2 * 2 + 2) / 2 * 2
        let h = min(frameH - y0, Int(proposed.height.rounded(.up)) / 2 * 2 + 2) / 2 * 2
        guard w > 0, h > 0,
              let layer = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = layer.data?.assumingMemoryBound(to: UInt8.self)
        else { return }
        body(layer, CGPoint(x: x0, y: y0))

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        // The layer's first row is its top; the frame's first row is the top of the frame.
        let top = frameH - (y0 + h)
        if CVPixelBufferIsPlanar(buffer) {
            mixYUV(pixels, w: w, h: h, into: buffer, left: x0, top: top)
        } else if let base = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) {
            mixBGRA(pixels, w: w, h: h, into: base, rowBytes: CVPixelBufferGetBytesPerRow(buffer), left: x0, top: top)
        }
    }

    private static func mixBGRA(_ src: UnsafeMutablePointer<UInt8>, w: Int, h: Int, into dst: UnsafeMutablePointer<UInt8>, rowBytes: Int, left: Int, top: Int) {
        for r in 0..<h {
            let s = src + r * w * 4
            let d = dst + (top + r) * rowBytes + left * 4
            for c in 0..<w {
                let a = Int(s[c * 4 + 3])
                guard a > 0 else { continue }
                let keep = 255 - a
                d[c * 4 + 0] = UInt8((Int(d[c * 4 + 0]) * keep) / 255 + Int(s[c * 4 + 2]))
                d[c * 4 + 1] = UInt8((Int(d[c * 4 + 1]) * keep) / 255 + Int(s[c * 4 + 1]))
                d[c * 4 + 2] = UInt8((Int(d[c * 4 + 2]) * keep) / 255 + Int(s[c * 4 + 0]))
            }
        }
    }

    /// Mixes premultiplied RGBA into 4:2:0 YUV: brightness per pixel, colour per 2×2 block.
    private static func mixYUV(_ src: UnsafeMutablePointer<UInt8>, w: Int, h: Int, into buffer: CVPixelBuffer, left: Int, top: Int) {
        guard let yBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 0)?.assumingMemoryBound(to: UInt8.self),
              let cBase = CVPixelBufferGetBaseAddressOfPlane(buffer, 1)?.assumingMemoryBound(to: UInt8.self) else { return }
        let yRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0), cRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        let full = CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        let matrix = CVBufferCopyAttachment(buffer, kCVImageBufferYCbCrMatrixKey, nil) as? String
        let bt601 = matrix == (kCVImageBufferYCbCrMatrix_ITU_R_601_4 as String)
        let (kr, kb): (Float, Float) = bt601 ? (0.299, 0.114) : (0.2126, 0.0722)
        let kg = 1 - kr - kb
        let yScale: Float = full ? 1 : 219 / 255, yOffset: Float = full ? 0 : 16
        let cScale: Float = full ? 1 : 224 / 255
        let cbR = -kr / (2 * (1 - kb)), cbG = -kg / (2 * (1 - kb))
        let crG = -kg / (2 * (1 - kr)), crB = -kb / (2 * (1 - kr))

        for r in 0..<h {
            let s = src + r * w * 4
            let d = yBase + (top + r) * yRow + left
            for c in 0..<w {
                let a8 = s[c * 4 + 3]
                guard a8 > 0 else { continue }
                let a = Float(a8) / 255
                let luma = kr * Float(s[c * 4]) + kg * Float(s[c * 4 + 1]) + kb * Float(s[c * 4 + 2])
                let value = Float(d[c]) * (1 - a) + yOffset * a + yScale * luma
                d[c] = UInt8(max(0, min(255, value.rounded())))
            }
        }
        for r in stride(from: 0, to: h, by: 2) {
            let d = cBase + ((top + r) / 2) * cRow + left
            for c in stride(from: 0, to: w, by: 2) {
                let p0 = src + r * w * 4 + c * 4, p1 = p0 + w * 4
                let alpha = Int(p0[3]) + Int(p0[7]) + Int(p1[3]) + Int(p1[7])
                guard alpha > 0 else { continue }
                let R = Float(Int(p0[0]) + Int(p0[4]) + Int(p1[0]) + Int(p1[4]))
                let G = Float(Int(p0[1]) + Int(p0[5]) + Int(p1[1]) + Int(p1[5]))
                let B = Float(Int(p0[2]) + Int(p0[6]) + Int(p1[2]) + Int(p1[6]))
                var a = Float(alpha) / 255
                var cb = cbR * R + cbG * G + 0.5 * B
                var cr = 0.5 * R + crG * G + crB * B
                a /= 4; cb /= 4; cr /= 4
                let u = Float(d[c]) * (1 - a) + 128 * a + cScale * cb
                let v = Float(d[c + 1]) * (1 - a) + 128 * a + cScale * cr
                d[c] = UInt8(max(0, min(255, u.rounded())))
                d[c + 1] = UInt8(max(0, min(255, v.rounded())))
            }
        }
    }
}
