import AppKit
import Carbon
import Core
@preconcurrency import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import SwiftUI

/// Touch ID, in XBridge's own window. The sensor listens by itself while a request is in front, so there's nothing to click first.
@MainActor @Observable final class Touch {
    /// What the card says right now, so nobody is stuck.
    enum Step { case touch, press, filling }
    let guests: Guests
    /// Set while the sensor waits for a finger. `Sensor` has to be in the window for as long as it's set.
    private(set) var sensor: LAContext?
    private(set) var missed = false
    private(set) var filling = false
    /// macOS only reads a finger for the window that has the keyboard.
    var active = false { didSet { if active, !oldValue { since = .now } } }
    /// True while macOS shows its own Touch ID window.
    @ObservationIgnored private(set) var asking = false
    @ObservationIgnored private var since = Date.distantPast
    @ObservationIgnored let pretends: Bool
    init(_ guests: Guests, pretends: Bool) { self.guests = guests; self.pretends = pretends }

    func step(_ a: Ask) -> Step { filling || a.answer == .yes ? .filling : missed || !active && !pretends ? .press : .touch }

    /// The card's task. It ends when the finger was read, when it was refused, or when the card goes away.
    func listen(_ a: Ask) async {
        guard !pretends else { return }
        try? await Task.sleep(for: .seconds(0.7))       // a finger that was already on the sensor doesn't count
        guard sensor == nil, a.answer == nil, !Task.isCancelled else { return }
        let c = LAContext(); c.localizedFallbackTitle = ""      // no "Use Password" on the sensor itself
        guard c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { missed = true; return }
        sensor = c; missed = false
        try? await Task.sleep(for: .seconds(0.1))       // `Sensor` has to be in the window first, or macOS opens a window of its own
        let ok = (try? await c.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason(a))) ?? false
        guard sensor === c else { return }              // stopped or replaced meanwhile
        sensor = nil; missed = !ok; if ok { await yes(a) }
    }
    /// The button: macOS's own window. It also takes the Mac's password when Touch ID can't be used, such as with the lid closed.
    func allow(_ a: Ask) async {
        guard !filling, !asking, a.answer == nil else { return }
        // The press that brings the card back to the front only wakes its sensor.
        if sensor != nil, since.timeIntervalSinceNow > -0.5 { return }
        stop(); if pretends { return await yes(a) }
        let c = LAContext(); c.localizedFallbackTitle = ""; let finger = c.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        asking = true; let ok = (try? await c.evaluatePolicy(finger ? .deviceOwnerAuthenticationWithBiometrics : .deviceOwnerAuthentication, localizedReason: reason(a))) ?? false; asking = false
        if ok { await yes(a) } else { missed = true }
    }
    func refuse(_ a: Ask) { stop(); guests.answer(a, .no) }
    func stop() { let c = sensor; sensor = nil; missed = false; c?.invalidate() }
    /// The owner sees the ridges being sewn in before anything else happens.
    private func yes(_ a: Ask) async { filling = true; try? await Task.sleep(for: .seconds(0.75)); guests.answer(a, .yes); filling = false }
    private func reason(_ a: Ask) -> String { a.own ? a.title : "let \(a.agent) \(a.title)" }
}

/// A request: who wants what, on oxblood cloth, with the agent's monogram in the hoop.
struct AskPanel: View {
    static let size = NSSize(width: 660, height: 378)
    @Environment(Touch.self) private var touch
    let ask: Ask
    var body: some View {
        HStack(alignment: .top, spacing: 26) {
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Live(key: ask.id, kind: .full, hoop: true, left: ask.until.map { max(0, min(1, $0.timeIntervalSinceNow / ($0.timeIntervalSince(ask.made)))) } ?? 1, tied: touch.step(ask) == .filling) { [l = letter] in Stitch.monogram(l) }.frame(width: 266, height: 266)
                    }
                    Sensor().frame(width: 40, height: 40).offset(x: -28, y: -24)
                    Button { Task { await touch.allow(ask) } } label: { Thimble(on: touch.step(ask) == .filling) }.buttonStyle(.plain).pressable().offset(x: 2, y: 4).accessibilityLabel("Allow with Touch ID")
                }.frame(width: 266, height: 266)
                if ask.answer == nil { Text(touch.step(ask) == .press ? "Press the fingerprint" : touch.step(ask) == .touch ? "Touch to allow" : " ").type(16.5, .bold, Look.bone).padding(.top, 10); Left(ask: ask).padding(.top, 1) }
            }.frame(width: 266)
            VStack(alignment: .leading, spacing: 0) {
                if let r = ask.answer {
                    Spacer()
                    Sewn("satin said \(r)", 320, 60) { Stitch.satin(r == .yes ? "Done" : r == .no ? "Not allowed" : "Time ran out", size: 38, width: 320) }.offset(x: -4)
                    Text(ask.own ? r == .yes ? "XBridge carries on." : "Nothing changed." : r == .yes ? "\(ask.agent) can find, read and save posts." : "\(ask.agent) has been told. Nothing changed.").type(16, .regular, Look.boneSoft).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                } else {
                    Sewn("satin ask \(ask.id)", 320, tall) { [t = ask.sentence, big] in Stitch.satin(t, size: big, width: 320) }.offset(x: -4).accessibilityLabel(ask.sentence)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ask.quote).type(quoteIsNumber ? 34 : 16.5, .bold, quoteIsNumber ? Look.thread : Look.ink).fixedSize(horizontal: false, vertical: true)
                        Text(ask.note).type(15, .regular, Look.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }.padding(.horizontal, 18).padding(.vertical, 14).frame(width: 312, alignment: .leading).background { Linen().clipShape(.rect(cornerRadius: 3)) }.overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Color(rgb: 0xB3786F), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [5, 4.2])).padding(4) }.padding(.top, 6)
                    Spacer(minLength: 10)
                    Button("Don't allow") { touch.refuse(ask) }.buttonStyle(Patch(kind: .cloth, wide: true)).frame(width: 312)
                }
            }.frame(width: 320, alignment: .leading).padding(.top, 10)
        }
        .padding(.init(top: 24, leading: 22, bottom: 26, trailing: 22)).frame(width: Self.size.width, height: Self.size.height).background { Cloth() }
        .task(id: ask.id) { await touch.listen(ask) }.onDisappear { touch.stop() }
    }
    private var letter: String { String(ask.agent.prefix(1)).uppercased() }
    private var quoteIsNumber: Bool { ask.quote.count < 4 && ask.quote.allSatisfy(\.isNumber) }
    private var big: Double { ask.sentence.count > 34 ? 28 : 33 }
    private var tall: CGFloat { Stitch.height(ask.sentence, size: big, width: 320) }
}
private struct Left: View {
    let ask: Ask
    var body: some View { TimelineView(.periodic(from: .now, by: 1)) { _ in let s = max(0, Int(ask.until?.timeIntervalSinceNow ?? 0)); Text(ask.until == nil ? "Waits until you answer" : "\(s / 60):\(String(format: "%02d", s % 60)) left").type(14, .regular, Look.boneQuiet).monospacedDigit() } }
}

/// Apple's own sensor view. While it's in the window, macOS reads the finger here and doesn't open a window of its own.
private struct Sensor: View {
    @Environment(Touch.self) private var touch
    var body: some View { if let c = touch.sensor { Reader(context: c).id(ObjectIdentifier(c)).accessibilityHidden(true) } }
    private struct Reader: NSViewRepresentable {
        let context: LAContext
        func makeNSView(context c: Context) -> LAAuthenticationView { LAAuthenticationView(context: context, controlSize: .small) }
        func updateNSView(_ v: LAAuthenticationView, context c: Context) {}
    }
}
/// A linen patch with a fingerprint on it, one running stitch for every ridge. Crimson thread follows the ridges while the finger is read.
struct Thimble: View {
    let on: Bool
    var body: some View {
        ZStack {
            Circle().fill(Color(rgb: 0x17070A)).shadow(color: .black.opacity(0.55), radius: 8, y: 5); Linen().clipShape(Circle()).padding(4)
            Circle().stroke(Look.crimson, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 5.2])).padding(9)
            ZStack {
                Ridges().stroke(Color(rgb: 0xA58A70), style: .init(lineWidth: 2.4, lineCap: .round, dash: [4.4, 3.3]))
                Ridges().trim(from: 0, to: on ? 1 : 0).stroke(Look.crimson, style: .init(lineWidth: 2.8, lineCap: .round, dash: [4.4, 3.3])).animation(.timingCurve(0.4, 0, 0.3, 1, duration: 0.8), value: on)
            }.clipShape(Circle().inset(by: 12.5))
        }.frame(width: 100, height: 100).contentShape(Circle())
    }
}
struct Ridges: Shape {
    /// Loops, each one's ends (how far they stop before the edge of the finger), and where it breaks.
    private static let loops: [(radius: Double, left: Double, right: Double, gap: Double, wide: Double)] = [(3.6, 9, 2, 0, 0), (9.2, 1, 12, 318, 15), (14.8, 8, 1, 212, 12), (20.4, 0, 7, 338, 10), (26, 5, 0, 248, 9), (31.6, 0, 4, 292, 8)]
    func path(in r: CGRect) -> Path {
        var p = Path(); let k = r.width / 100
        for l in Self.loops {
            func leg(_ side: Double, _ short: Double) -> [CGPoint] {      // bends to the left, like a thumb rolled on a page
                let end = 52 + 35 * (max(0, 1 - pow(l.radius / 36, 2))).squareRoot() - short
                return stride(from: 0.0, through: max(0, end - 44), by: 2).map { (y: Double) -> CGPoint in
                    let narrow = 1 - 0.1 * pow(y / 28, 2), lean = 0.0063 * y * y
                    return CGPoint(x: 50 + side * l.radius * narrow - lean, y: 44 + y)
                }
            }
            var line = Array(leg(-1, l.left).reversed()); func draw() { if line.count > 1 { p.addLines(line.map { CGPoint(x: r.minX + $0.x * k, y: r.minY + $0.y * k) }) }; line = [] }
            for a in stride(from: 184.0, to: 357, by: 4) { if l.wide > 0, abs(a - l.gap) < l.wide { draw() } else { let q = a * .pi / 180; line.append(CGPoint(x: 50 + cos(q) * l.radius, y: 44 + sin(q) * l.radius * 1.06)) } }
            line += leg(1, l.right); draw()
        }
        return p
    }
}

/// The window for a request. It stays in front, but the app underneath keeps the keyboard as long as somebody's typing.
final class AskWindow: NSPanel {
    var onKey: (Bool) -> Void = { _ in }
    init(_ a: Ask, _ touch: Touch) {
        let h = NSHostingView(rootView: AskPanel(ask: a).environment(touch).clipShape(.rect(cornerRadius: 16)).overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.08)) })
        super.init(contentRect: NSRect(origin: .zero, size: AskPanel.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = h; isOpaque = false; backgroundColor = .clear; hasShadow = true; level = .statusBar; collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; hidesOnDeactivate = false; isReleasedWhenClosed = false; animationBehavior = .none; title = "XBridge"; appearance = NSAppearance(named: .darkAqua); isMovableByWindowBackground = true
    }
    override var canBecomeKey: Bool { true }
    /// Keys typed while this is up belong to the app underneath, and are never kept. With the Accessibility permission they go straight there.
    /// XBridge doesn't ask for that permission. Without it the keyboard goes back at the first key.
    override func sendEvent(_ e: NSEvent) {
        guard [.keyDown, .keyUp, .flagsChanged].contains(e.type), !NSApp.isActive else { return super.sendEvent(e) }
        if let app = NSWorkspace.shared.frontmostApplication, app != .current, AXIsProcessTrusted() { e.cgEvent?.copy()?.postToPid(app.processIdentifier) } else { giveKeysBack() }
    }
    func giveKeysBack() { orderOut(nil); orderFrontRegardless() }
    override func becomeKey() { super.becomeKey(); onKey(true) }
    override func resignKey() { super.resignKey(); onKey(false) }

    /// Seconds since a real key or click.
    static func ownerActed(within s: Double) -> Bool { [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].contains { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) < s } }
    /// Typing, dragging, dictating or in a password field: a bad moment to take the keyboard.
    private static var ownerIsBusy: Bool {
        if IsSecureEventInputEnabled() || NSEvent.pressedMouseButtons != 0 || ownerActed(within: 0.8) { return true }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { ["Siri", "Spotlight", "DictationIM", "Emoji & Symbols"].contains($0[kCGWindowOwnerName as String] as? String ?? "") }
    }
    /// macOS only reads a finger for the window that has the keyboard. So the card takes it at a quiet moment, and gives it back for passwords and dictation.
    func settle(asking: Bool) {
        if !isVisible || !occlusionState.contains(.visible) { orderFrontRegardless() }
        let busy = Self.ownerIsBusy
        if isKeyWindow { if IsSecureEventInputEnabled() || busy && !Self.ownerActed(within: 0.8) { giveKeysBack() } }
        else if !busy, !asking, NSApp.isActive || AXIsProcessTrusted() || !Self.ownerActed(within: 3) { makeKey(); makeFirstResponder(nil) }
    }
}
