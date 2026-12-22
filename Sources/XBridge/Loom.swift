import AppKit
import Core
import Metal
import QuartzCore
import SwiftUI

/// The live thread. A picture turned into stitches that catch the light, part around the pointer, and get sewn over by the next one.
final class Loom: NSView {
    enum Kind: Float { case full = 0, red, holes, bare }
    var hoop = false, half = false                       // half: the left of it stays the real picture
    var left: Float = 1 { didSet { if left != oldValue { stir() } } }
    var onSewn: () -> Void = {}
    private let sheet = CAMetalLayer()
    private var now: MTLTexture?, next: MTLTexture?, kinds: (Kind, Kind) = (.bare, .bare), shapes: (Float, Float) = (1, 1)
    private var wave: Float = 0, going = false, light = SIMD2<Float>(-0.4, -0.7), aim: SIMD2<Float>?, lens = SIMD3<Float>(0, 0, 0), open: Float = 0, tied: Float = 0
    private var link: CADisplayLink?, last = 0.0, awake = 0.0, key = ""
    /// For pictures: everything is sewn at once.
    static var poses = false
    private var still: Bool { Self.poses || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// One graphics program for every loom in the app.
    @MainActor private static let shop: (gpu: MTLDevice, queue: MTLCommandQueue, pipe: MTLRenderPipelineState)? = {
        guard let gpu = MTLCreateSystemDefaultDevice(), let q = gpu.makeCommandQueue(), let u = Bundle.main.resourceURL?.appendingPathComponent("thread.metal"), let text = try? String(contentsOf: u, encoding: .utf8) else { return nil }
        do {
            let code = try gpu.makeLibrary(source: text, options: nil), d = MTLRenderPipelineDescriptor()
            d.vertexFunction = code.makeFunction(name: "plane"); d.fragmentFunction = code.makeFunction(name: "sewn"); d.colorAttachments[0].pixelFormat = .bgra8Unorm
            return (gpu, q, try gpu.makeRenderPipelineState(descriptor: d))
        } catch { NSLog("The thread can't be drawn: \(error)"); return nil }
    }()
    @MainActor static var works: Bool { shop != nil }

    override init(frame: NSRect) {
        super.init(frame: frame); layer = sheet; wantsLayer = true
        sheet.device = Self.shop?.gpu; sheet.pixelFormat = .bgra8Unorm; sheet.colorspace = CGColorSpace(name: CGColorSpace.sRGB); sheet.isOpaque = false; sheet.framebufferOnly = true
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    /// Sews a picture over the one that's there. The first one is sewn onto bare cloth.
    func sew(_ picture: CGImage?, _ kind: Kind, key: String, at once: Bool = false) {
        guard key != self.key else { return }; self.key = key
        guard let picture, let t = texture(picture) else { return }
        if going, next != nil { now = next; kinds.0 = kinds.1; shapes.0 = shapes.1 }
        if now == nil { now = t; shapes.0 = Float(picture.width) / Float(picture.height); kinds.0 = .bare }
        next = t; kinds.1 = kind; shapes.1 = Float(picture.width) / Float(picture.height); wave = 0; going = true
        if once || still { land() }; stir()
    }
    private func land() { now = next; kinds.0 = kinds.1; shapes.0 = shapes.1; wave = 0; going = false; onSewn() }
    /// Something was allowed: the hoop glows.
    func tie() { tied = 1; stir() }

    private func texture(_ i: CGImage) -> MTLTexture? {
        guard let s = Self.shop else { return nil }
        let k = min(1, 1400 / Double(max(i.width, i.height))), w = max(4, Int(Double(i.width) * k)), h = max(4, Int(Double(i.height) * k))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.interpolationQuality = .high; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)); guard let bytes = c.data else { return nil }
        let t = s.gpu.makeTexture(descriptor: .texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: true)); t?.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * 4)
        if let t, let b = s.queue.makeCommandBuffer(), let m = b.makeBlitCommandEncoder() { m.generateMipmaps(for: t); m.endEncoding(); b.commit() }
        return t
    }

    // MARK: Drawing. Only while there's something to see, and only as often as it needs.

    override func viewDidMoveToWindow() {
        link?.invalidate(); link = nil; guard window != nil else { return }
        link = displayLink(target: self, selector: #selector(tick)); link?.preferredFrameRateRange = CAFrameRateRange(minimum: 24, maximum: 60, preferred: 60); link?.add(to: .main, forMode: .common); resize(); stir()
    }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); resize(); stir() }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); resize(); stir() }
    private func resize() { let s = window?.backingScaleFactor ?? 2; sheet.contentsScale = s; sheet.drawableSize = CGSize(width: max(1, bounds.width * s), height: max(1, bounds.height * s)) }
    private func stir(_ seconds: Double = 0.6) { awake = max(awake, CACurrentMediaTime() + seconds) }

    @objc private func tick() {
        guard let window, window.occlusionState.contains(.visible) || CACurrentMediaTime() < awake, bounds.width > 4 else { return }
        let t = CACurrentMediaTime(), busy = going || t < awake || aim != nil
        // Full speed while something happens. The light drifts at half speed, and rests when the owner is in another app.
        if !busy, still || !NSApp.isActive && !hoop || t - last < 0.032 { return }
        let dt = Float(min(0.05, t - last)); last = t
        if going { wave = min(1, wave + dt * 1.15); if wave >= 1 { land() }; stir() }
        let to = aim ?? SIMD2(Float(sin(t / 2.9)) * 0.95 - 0.1, -0.62 + Float(cos(t / 3.7)) * 0.34); light += (to - light) * min(1, dt * (aim == nil ? 1.6 : 9))
        lens.z += (open - lens.z) * min(1, dt * 9); if lens.z < 0.004, open == 0 { lens.z = 0 } else if abs(open - lens.z) > 0.002 { stir() }
        if tied > 0 { tied = max(0, tied - dt * 1.1); stir() }
        draw(t)
    }
    private func draw(_ t: Double) {
        guard now != nil, next != nil, let target = sheet.nextDrawable(), let b = Self.shop?.queue.makeCommandBuffer() else { return }
        draw(t, on: target.texture, b); b.present(target); b.commit()
    }
    private func draw(_ t: Double, on cloth: MTLTexture, _ b: MTLCommandBuffer) {
        guard let s = Self.shop, let now, let next else { return }
        let w = Float(sheet.drawableSize.width), h = Float(sheet.drawableSize.height), r = min(w, h) / 2 / 1.19
        let u: [SIMD4<Float>] = [SIMD4(w, h, hoop ? 1 : 0, hoop ? min(62, (Float(bounds.width) / 1.19 / 4.4).rounded()) : 88), SIMD4(w / 2, h / 2 + r * 0.03, r, left), SIMD4(light.x, light.y, 1, Float(t.truncatingRemainder(dividingBy: 10))),
                                 SIMD4(lens.x, lens.y, lens.z, half ? 1 : 0), SIMD4(wave, 1, tied, 0), SIMD4(kinds.0.rawValue, kinds.1.rawValue, shapes.0, shapes.1)]
        let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = cloth; d.colorAttachments[0].loadAction = .clear; d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); d.colorAttachments[0].storeAction = .store
        guard let e = b.makeRenderCommandEncoder(descriptor: d) else { return }
        e.setRenderPipelineState(s.pipe); u.withUnsafeBytes { e.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }; e.setFragmentTexture(now, index: 0); e.setFragmentTexture(next, index: 1)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    }
    /// Lays a still picture of the thread on itself, because macOS leaves live graphics out when a window draws itself into a file.
    func freeze() {
        let w = Int(sheet.drawableSize.width), h = Int(sheet.drawableSize.height), d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false); d.usage = .renderTarget; d.storageMode = .shared
        guard let s = Self.shop, let cloth = s.gpu.makeTexture(descriptor: d), let b = s.queue.makeCommandBuffer() else { return }
        draw(1.3, on: cloth, b); b.commit(); b.waitUntilCompleted()
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), let to = c.data else { return }
        cloth.getBytes(to, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0); guard let i = c.makeImage() else { return }
        let v = NSImageView(frame: bounds); v.image = NSImage(cgImage: i, size: bounds.size); v.imageScaling = .scaleAxesIndependently; addSubview(v)
    }

    // MARK: The pointer. Light follows it, and the threads part to show the real picture.

    override func updateTrackingAreas() { trackingAreas.forEach(removeTrackingArea); addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow], owner: self)) }
    override func mouseMoved(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil), k = Float(hoop ? min(bounds.width, bounds.height) / 2 / 1.19 : bounds.width / 2), at = SIMD2(Float(p.x - bounds.midX) / k, Float(p.y - bounds.midY) / k)
        aim = at + SIMD2(0, -0.25); if !hoop { lens.x = at.x; lens.y = at.y; open = 0.30 }; stir()
    }
    override func mouseExited(with e: NSEvent) { aim = nil; open = 0; stir() }
}

/// The live thread in a SwiftUI page. The same one stays when the post changes, so the next picture is sewn over the last.
struct Live: NSViewRepresentable {
    let key: String, kind: Loom.Kind
    var hoop = false, half = false, left = 1.0, tied = false, onSewn: () -> Void = {}
    let make: @Sendable () -> CGImage?
    final class Keeper { var key = "", tied = false }
    func makeCoordinator() -> Keeper { Keeper() }
    func makeNSView(context c: Context) -> Loom { let l = Loom(frame: .zero); l.hoop = hoop; return l }
    func updateNSView(_ l: Loom, context c: Context) {
        l.half = half; l.left = Float(left); l.onSewn = onSewn; if tied, !c.coordinator.tied { l.tie() }; c.coordinator.tied = tied
        guard c.coordinator.key != key else { return }; c.coordinator.key = key
        let k = key, m = make, kind = kind; Task.detached(priority: .userInitiated) { let i = m(); await MainActor.run { if c.coordinator.key == k { l.sew(i, kind, key: k) } } }
    }
}
