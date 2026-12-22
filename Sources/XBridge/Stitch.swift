import AppKit
import Core

/// Everything that's sewn: cloth, single stitches, pictures turned into stitches, and satin lettering.
/// Drawn once, off the main thread, and kept.
enum Stitch {
    struct RGB { var r, g, b: Double; init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }
        func times(_ k: Double) -> CGColor { CGColor(srgbRed: min(1, r * k / 255), green: min(1, g * k / 255), blue: min(1, b * k / 255), alpha: 1) } }
    static let red = RGB(204, 34, 62), deep = RGB(150, 16, 38), dark = RGB(42, 16, 18), scale = 2.0

    /// The same "random" numbers every time, so cloth and stitches don't jump between drawings.
    struct Dice { var s: UInt64; init(_ s: Int) { self.s = UInt64(bitPattern: Int64(s)) &+ 0x9E37_79B9_7F4A_7C15 }
        mutating func roll() -> Double { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Double(s % 100_000) / 100_000 } }

    static func canvas(_ w: Double, _ h: Double, _ draw: (CGContext) -> Void) -> CGImage? {
        guard w > 0, h > 0, let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: scale, y: scale); c.translateBy(x: 0, y: h); c.scaleBy(x: 1, y: -1)      // from the top left, like the design
        draw(c); return c.makeImage()
    }

    // MARK: Cloth

    static func weave(_ c: CGContext, _ r: CGRect, base: CGColor, low: CGColor, high: CGColor, seed: Int) {
        let p = 3.2; var d = Dice(seed)
        c.setFillColor(base); c.fill(r)
        for i in stride(from: 0, to: r.width, by: p) { c.setFillColor((d.roll() < 0.5 ? low : high).copy(alpha: 0.10 + d.roll() * 0.22)!); c.fill(CGRect(x: r.minX + i, y: r.minY, width: p * 0.55, height: r.height)) }
        for j in stride(from: 0, to: r.height, by: p) { c.setFillColor((d.roll() < 0.5 ? low : high).copy(alpha: 0.10 + d.roll() * 0.22)!); c.fill(CGRect(x: r.minX, y: r.minY + j, width: r.width, height: p * 0.55)) }
        c.setFillColor(low.copy(alpha: 0.4)!)
        var dots: [CGRect] = []
        for j in stride(from: 0, to: r.height, by: p) { for i in stride(from: 0, to: r.width, by: p) { dots.append(CGRect(x: r.minX + i + p * 0.62, y: r.minY + j + p * 0.62, width: 0.95, height: 0.95)) } }
        c.fill(dots)
    }
    static func hex(_ v: Int) -> CGColor { CGColor(srgbRed: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1) }
    static func linen(_ c: CGContext, _ r: CGRect, _ seed: Int = 5) { weave(c, r, base: hex(0xE6DBC7), low: hex(0xC4B496), high: hex(0xF7EFE0), seed: seed) }

    /// The oxblood cloth, torn along its right side, with a soft light on it.
    static func torn(_ w: Double, _ h: Double) -> CGImage? {
        guard let cloth = canvas(w + 60, h, { c in
            weave(c, CGRect(x: 0, y: 0, width: w + 60, height: h), base: hex(0x17070A), low: hex(0x050102), high: hex(0x431219), seed: 9)
            let g = CGGradient(colorsSpace: nil, colors: [hex(0x5A141D).copy(alpha: 0.34)!, hex(0x5A141D).copy(alpha: 0)!] as CFArray, locations: [0, 1])!
            c.drawRadialGradient(g, startCenter: CGPoint(x: w / 2, y: 300), startRadius: 0, endCenter: CGPoint(x: w / 2, y: 300), endRadius: 600, options: [])
            var d = Dice(21); c.setBlendMode(.clear)
            for j in stride(from: 0, to: h, by: 1.6) {
                let e = w + sin(j * 0.02) * 5 + sin(j * 0.11) * 3 + (d.roll() < 0.3 ? d.roll() * 34 : d.roll() * 9)
                c.fill(CGRect(x: e, y: j, width: 90, height: 1.7)); if d.roll() < 0.5 { c.fill(CGRect(x: e - d.roll() * 8, y: j, width: 6, height: 0.7)) }
            }
        }) else { return nil }
        return canvas(w + 60, h) { c in c.setShadow(offset: CGSize(width: 5 * scale, height: 0), blur: 18 * scale, color: hex(0x2A0D11).copy(alpha: 0.6)!); c.translateBy(x: 0, y: h); c.scaleBy(x: 1, y: -1); c.draw(cloth, in: CGRect(x: 0, y: 0, width: w + 60, height: h)) }
    }

    // MARK: Stitches

    /// One X: two threads that cross, the second one on top.
    static func one(_ c: CGContext, _ x: Double, _ y: Double, _ s: Double, _ col: RGB, _ k: Double = 1) {
        let a = s * 0.13, z = s - a; c.setLineCap(.round); c.setLineWidth(s * 0.31)
        func thread(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ m: Double) {
            c.setStrokeColor(col.times(0.42 * m)); c.strokeLineSegments(between: [CGPoint(x: x + x1 + 0.35, y: y + y1 + s * 0.12), CGPoint(x: x + x2 + 0.35, y: y + y2 + s * 0.12)])
            c.setStrokeColor(col.times(m)); c.strokeLineSegments(between: [CGPoint(x: x + x1, y: y + y1), CGPoint(x: x + x2, y: y + y2)])
        }
        thread(a, a, z, z, 0.80 * k); thread(z, a, a, z, 1.12 * k)
    }

    /// The picture's colours, one for each stitch.
    static func grid(_ img: CGImage, _ n: Int, _ m: Int) -> [RGB] {
        var d = [UInt8](repeating: 0, count: n * m * 4)
        d.withUnsafeMutableBytes { b in
            guard let c = CGContext(data: b.baseAddress, width: n, height: m, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
            c.interpolationQuality = .high; c.draw(img, in: cover(img, CGRect(x: 0, y: 0, width: n, height: m), flipped: false))
        }
        return (0..<n * m).map { RGB(Double(d[$0 * 4]), Double(d[$0 * 4 + 1]), Double(d[$0 * 4 + 2])) }
    }
    /// Fills a frame without squeezing. A tall picture shows its top, because that's where its point usually is.
    static func cover(_ i: CGImage, _ r: CGRect, flipped: Bool) -> CGRect {
        let w = Double(i.width), h = Double(i.height), s = max(r.width / w, r.height / h), H = h * s, W = w * s
        return CGRect(x: r.midX - W / 2, y: h > w ? (flipped ? r.minY : r.maxY - H) : r.midY - H / 2, width: W, height: H)
    }

    /// Keep is stitched in full colour, Look only in red, Skip is just the holes.
    static func picture(_ img: CGImage, _ n: Int, _ m: Int, _ s: Double, _ pile: Pile, seed: Int, part: (Int, Int) -> Bool = { _, _ in true }) -> CGImage? {
        let g = grid(img, n, m), light = g.map { $0.r * 0.3 + $0.g * 0.59 + $0.b * 0.11 }, mean = light.reduce(0, +) / Double(max(1, light.count))
        // Look sews what stands out: the light parts of a dark picture, the dark parts of a light one. At least a fifth, so no pattern comes out empty.
        let far = light.map { mean > 128 ? mean - $0 : $0 - mean }, cut = max(3, min(mean * 0.12 + 6, far.sorted()[far.count * 4 / 5]))
        return canvas(Double(n) * s + 1, Double(m) * s + 1) { c in
            var d = Dice(seed)
            for j in 0..<m { for i in 0..<n {
                let k = j * n + i, l = light[k], x = Double(i) * s, y = Double(j) * s, jit = 0.92 + d.roll() * 0.16, rim = i == 0 || j == 0 || i == n - 1 || j == m - 1
                guard part(i, j) else { continue }
                switch pile {
                case .keep:
                    c.setFillColor(hex(0x17070A)); c.fill(CGRect(x: x, y: y, width: s + 0.5, height: s + 0.5))
                    func f(_ v: Double) -> Double { max(14, min(255, (l + (v - l) * 1.35) * 1.08 + 6)) }
                    one(c, x, y, s, RGB(f(g[k].r), f(g[k].g), f(g[k].b)), jit)
                case .look:
                    if rim ? (i + j) % 2 == 0 : far[k] > cut { one(c, x, y, s, far[k] > max(cut * 2.4, mean * 0.4) ? RGB(160, 18, 42) : RGB(204, 40, 66), jit) }
                    else if (i + j) % 3 == 0 { c.setFillColor(hex(0xB9A68D)); c.fill(CGRect(x: x + s * 0.4, y: y + s * 0.4, width: 1.1, height: 1.1)) }
                case .skip: c.setFillColor(rim || l < mean * 0.86 ? hex(0x7D6954) : hex(0xCDBFA8)); c.fill(CGRect(x: x + s * 0.35, y: y + s * 0.35, width: 1.5, height: 1.5))
                }
            } }
        }
    }
    /// For a post without a picture: its first letter, sewn.
    static func letter(_ s: String, wide: Bool = false) -> CGImage? {
        canvas(180, wide ? 102.3 : 100) { c in
            c.setFillColor(hex(0x2A0D12)); c.fill(CGRect(x: 0, y: 0, width: 180, height: 103))
            let t = NSAttributedString(string: s, attributes: [.font: NSFont(name: "Gloock-Regular", size: 84) ?? .systemFont(ofSize: 84), .foregroundColor: NSColor(srgbRed: 0.86, green: 0.2, blue: 0.3, alpha: 1)]), z = t.size()
            c.saveGState(); c.translateBy(x: 90 - z.width / 2, y: 50 + z.height / 2); c.scaleBy(x: 1, y: -1); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false); t.draw(at: .zero); c.restoreGState()
        }
    }

    /// An agent's first letter on linen, with a ring round it that runs out with the time. The live thread sews it.
    static func monogram(_ s: String) -> CGImage? {
        canvas(256, 256) { c in
            c.setFillColor(hex(0xE6DBC7)); c.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            let red = NSColor(srgbRed: 0.64, green: 0.075, blue: 0.17, alpha: 1), t = NSAttributedString(string: s, attributes: [.font: NSFont(name: "Gloock-Regular", size: 150) ?? .systemFont(ofSize: 150), .foregroundColor: red, .strokeColor: red, .strokeWidth: -3.5]), z = t.size(), b = t.boundingRect(with: z, options: [.usesDeviceMetrics])
            c.saveGState(); c.translateBy(x: 128 - b.midX, y: 128 + b.midY); c.scaleBy(x: 1, y: -1); let old = NSGraphicsContext.current; NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false); t.draw(with: CGRect(origin: .zero, size: z), options: []); NSGraphicsContext.current = old; c.restoreGState()
            c.setStrokeColor(red.cgColor); c.setLineWidth(6.5); c.setLineDash(phase: 0, lengths: [13, 10]); c.strokeEllipse(in: CGRect(x: 21, y: 21, width: 214, height: 214))
        }
    }
    /// How tall satin lettering gets, so nothing lies on top of it.
    static func height(_ text: String, size: Double, width: Double) -> CGFloat {
        let style = NSMutableParagraphStyle(); style.lineHeightMultiple = 0.92; style.lineBreakMode = .byWordWrapping
        return ceil(NSAttributedString(string: text, attributes: [.font: NSFont(name: "Gloock-Regular", size: size) ?? .systemFont(ofSize: size, weight: .bold), .paragraphStyle: style]).boundingRect(with: CGSize(width: width - 12, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading]).height) + 14
    }

    /// Lettering in satin stitch, one line of thread beside the other.
    static func satin(_ text: String, size: Double, width: Double) -> CGImage? {
        let font = NSFont(name: "Gloock-Regular", size: size) ?? .systemFont(ofSize: size, weight: .bold), style = NSMutableParagraphStyle(); style.lineHeightMultiple = 0.92; style.lineBreakMode = .byWordWrapping
        let t = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white, .paragraphStyle: style])
        let box = t.boundingRect(with: CGSize(width: width - 12, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading]), h = ceil(box.height) + 14
        guard let mask = canvas(width, h, { c in
            c.saveGState(); c.translateBy(x: 0, y: h); c.scaleBy(x: 1, y: -1); let old = NSGraphicsContext.current; NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            t.draw(with: CGRect(x: 4, y: 8, width: width - 12, height: box.height), options: [.usesLineFragmentOrigin, .usesFontLeading]); NSGraphicsContext.current = old; c.restoreGState()
            c.setBlendMode(.sourceAtop); c.setFillColor(red.times(0.62)); c.fill(CGRect(x: 0, y: 0, width: width, height: h)); c.setLineWidth(1.05); var d = Dice(3)
            for i in stride(from: -h, to: width + h, by: 1.45) { c.setStrokeColor(RGB(214, 34, 62).times(0.76 + d.roll() * 0.55)); c.strokeLineSegments(between: [CGPoint(x: i, y: 0), CGPoint(x: i + h * 0.26, y: h)]) }
        }) else { return nil }
        return canvas(width, h) { c in
            c.translateBy(x: 0, y: h); c.scaleBy(x: 1, y: -1); let r = CGRect(x: 0, y: 0, width: width, height: h)
            c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -3 * scale), blur: 5 * scale, color: CGColor(gray: 0, alpha: 0.75)); c.draw(mask, in: r); c.restoreGState()
            c.setBlendMode(.plusLighter); c.setAlpha(0.30); c.draw(mask, in: r.offsetBy(dx: 0, dy: 0.7))
        }
    }

    /// The needle with its thread, resting where the sewing stopped.
    static func needle() -> CGImage? {
        canvas(180, 140) { c in
            let X = 160.0, Y = 6.0, p = CGMutablePath(); p.move(to: CGPoint(x: X, y: Y)); p.addCurve(to: CGPoint(x: X - 96, y: Y + 50), control1: CGPoint(x: X - 40, y: Y + 54), control2: CGPoint(x: X - 120, y: Y - 40)); p.addCurve(to: CGPoint(x: X - 52, y: Y + 78), control1: CGPoint(x: X - 72, y: Y + 140), control2: CGPoint(x: X - 10, y: Y + 100))
            c.setLineCap(.round); c.saveGState(); c.translateBy(x: 1, y: 2.4); c.addPath(p); c.setStrokeColor(hex(0x3A0610).copy(alpha: 0.8)!); c.setLineWidth(3.2); c.strokePath(); c.restoreGState(); c.addPath(p); c.setStrokeColor(hex(0xE0304C)); c.setLineWidth(2.4); c.strokePath()
            let n = CGMutablePath(); n.move(to: CGPoint(x: X - 46, y: Y + 78)); n.addQuadCurve(to: CGPoint(x: X - 58, y: Y + 81), control: CGPoint(x: X - 50, y: Y + 84)); n.addLine(to: CGPoint(x: X - 158, y: Y + 28)); n.addLine(to: CGPoint(x: X - 54, y: Y + 72)); n.closeSubpath()
            c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -5 * scale), blur: 6 * scale, color: CGColor(gray: 0, alpha: 0.6)); c.setFillColor(hex(0xE9E9EE)); c.addPath(n); c.fillPath(); c.restoreGState()
            c.saveGState(); c.addPath(n); c.clip(); c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [hex(0x8F8F96), hex(0xFFFFFF), hex(0xC4C4CC)] as CFArray, locations: [0, 0.4, 1])!, start: CGPoint(x: X - 52, y: Y + 82), end: CGPoint(x: X - 110, y: Y + 40), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]); c.restoreGState()
        }
    }

    // MARK: Small patterns

    static func logo(_ s: Double, _ col: RGB = RGB(214, 34, 62)) -> CGImage? { canvas(s * 5, s * 5) { c in for (j, r) in ["x...x", ".x.x.", "..x..", ".x.x.", "x...x"].enumerated() { for (i, q) in r.enumerated() where q == "x" { one(c, Double(i) * s, Double(j) * s, s, col) } } } }

    static func border(_ w: Double) -> CGImage? {
        canvas(w, 28) { c in
            let s = 5.4, rows = ["x...xx..", "..xx..xx"].map(Array.init)
            for i in 0..<Int(w / s) {
                for j in 0..<2 where rows[j][i % 8] == "x" { one(c, Double(i) * s, 16 + Double(j) * s, s, RGB(176, 22, 46)) }
                let q = i % 16; if q == 5 { one(c, Double(i) * s, 16 - 3 * s + 1, s, dark); one(c, Double(i) * s, 16 - s, s, dark) }; if q == 4 || q == 6 { one(c, Double(i) * s, 16 - 2 * s, s, dark) }
            }
        }
    }
    /// The pattern that grows: one stitch for every saved post. Crimson for Keep, dark for Look, pale for Skip.
    static func pattern(_ piles: [Pile], width: Double, height: Double) -> CGImage? {
        canvas(width, height) { c in
            // Diamonds that touch, 16 stitches wide. When they're full, the ground between them fills up.
            var s = 7.0
            while s > 2.6, Int(width / s) * Int(height / s) < Int(Double(piles.count) * 2.4) { s -= 0.4 }
            let n = Int(width / s), m = Int(height / s), mid = Double(m - 1) / 2; var order: [(Double, Int, Int)] = []
            for i in 0..<n { for j in 0..<m {
                let u = abs(Double(i % 16) - 7.5), v = abs(Double(j) - mid), e = u + v, half = min(7.5, mid) + 0.5
                let step = abs(e - half) < 1.05 ? 0.0 : e < half && abs(u - v) < 1.1 ? 1 : abs(e - half - 3) < 1.05 ? 2 : 3
                order.append((step * 1000 + Double(i) + Double(j) * 0.001, i, j))
            } }
            order.sort { $0.0 < $1.0 }; var d = Dice(77)
            for (k, o) in order.enumerated() {
                let x = Double(o.1) * s, y = Double(o.2) * s
                if k < piles.count { one(c, x, y, s, piles[k] == .keep ? RGB(190, 24, 50) : piles[k] == .look ? RGB(92, 20, 30) : RGB(178, 152, 122), 0.92 + d.roll() * 0.16) }
                else if o.0 < 3000 { c.setFillColor(hex(0xBFAE95)); c.fill(CGRect(x: x + s * 0.42, y: y + s * 0.42, width: 1, height: 1)) }
            }
        }
    }
}

/// Finished drawings, so scrolling through hundreds of posts stays smooth.
@MainActor @Observable final class Drawings {
    static let shared = Drawings()
    private(set) var ready: [String: CGImage] = [:]
    @ObservationIgnored private var asked = Set<String>()
    @ObservationIgnored private var order: [String] = []

    func get(_ key: String, _ make: @escaping @Sendable () -> CGImage?) -> CGImage? {
        if let i = ready[key] { return i }
        guard asked.insert(key).inserted else { return nil }
        Task.detached(priority: .userInitiated) { let i = make(); await MainActor.run { self.keep(key, i) } }
        return nil
    }
    private func keep(_ k: String, _ i: CGImage?) {
        guard let i else { asked.remove(k); return }
        ready[k] = i; order.append(k)
        while order.count > 420 { let old = order.removeFirst(); ready[old] = nil; asked.remove(old) }
    }
    func forget(_ prefix: String) { for k in ready.keys where k.hasPrefix(prefix) { ready[k] = nil; asked.remove(k); order.removeAll { $0 == k } } }
    nonisolated static func load(_ path: String?, _ most: Int) -> CGImage? {
        guard let path, let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: most, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
    }
}
