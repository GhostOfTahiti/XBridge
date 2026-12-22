import AppKit
import Core
import SwiftUI

/// Colours and type, all in one place.
enum Look {
    static let crimson = Color(rgb: 0xC41E3A), thread = Color(rgb: 0xA3132C), cloth = Color(rgb: 0x17070A), linen = Color(rgb: 0xE6DBC7)
    static let ink = Color(rgb: 0x2A1512), inkSoft = Color(rgb: 0x6B4A40)              // on linen
    static let bone = Color(rgb: 0xEFE3D3), boneSoft = Color(rgb: 0xCDB9AB), boneQuiet = Color(rgb: 0xA08A7E)      // on cloth
    static func loadFonts() { for f in ["Gloock-Regular", "HankenGrotesk-Regular", "HankenGrotesk-Medium", "HankenGrotesk-Bold"] { CTFontManagerRegisterFontsForURL((Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")).appendingPathComponent("Fonts/\(f).ttf") as CFURL, .process, nil) } }
}
extension Color { init(rgb v: Int) { self.init(.sRGB, red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255) } }
extension View {
    func type(_ size: CGFloat, _ weight: Font.Weight = .regular, _ color: Color = Look.ink) -> some View { font(.custom(weight == .bold ? "HankenGrotesk-Bold" : weight == .medium ? "HankenGrotesk-Medium" : "HankenGrotesk-Regular", fixedSize: size)).foregroundStyle(color) }
    func title(_ size: CGFloat, _ color: Color = Look.ink) -> some View { font(.custom("Gloock-Regular", fixedSize: size)).foregroundStyle(color) }
    func pressable() -> some View { contentShape(.rect).pointerStyle(.link) }
}

/// A drawing that shows up when it's finished.
struct Sewn: View {
    let key: String, size: CGSize, make: @Sendable () -> CGImage?
    init(_ key: String, _ w: CGFloat, _ h: CGFloat, _ make: @escaping @Sendable () -> CGImage?) { self.key = key; size = CGSize(width: w, height: h); self.make = make }
    var body: some View { ZStack { if let i = Drawings.shared.get(key, make) { Image(decorative: i, scale: Stitch.scale).transition(.opacity) } }.frame(width: size.width, height: size.height, alignment: .topLeading).animation(.easeOut(duration: 0.2), value: Drawings.shared.ready[key] != nil) }
}
/// Linen of any size, laid from one piece.
struct Linen: View {
    var body: some View { ZStack { Look.linen; if let i = Drawings.shared.get("linen", { Stitch.canvas(640, 640) { Stitch.linen($0, CGRect(x: 0, y: 0, width: 640, height: 640)) } }) { Image(decorative: i, scale: Stitch.scale).resizable(resizingMode: .tile) } } }
}
/// The oxblood cloth, laid the same way.
struct Cloth: View {
    var body: some View { ZStack { Look.cloth; if let i = Drawings.shared.get("cloth", { Stitch.canvas(640, 640) { Stitch.weave($0, CGRect(x: 0, y: 0, width: 640, height: 640), base: Stitch.hex(0x17070A), low: Stitch.hex(0x050102), high: Stitch.hex(0x431219), seed: 9) } }) { Image(decorative: i, scale: Stitch.scale).resizable(resizingMode: .tile) }; RadialGradient(colors: [Color(rgb: 0x5A141D).opacity(0.38), .clear], center: .init(x: 0.25, y: 0.3), startRadius: 0, endRadius: 420) } }
}

/// A patch with a running stitch along its edge. The crimson one is the thing to press.
struct Patch: ButtonStyle {
    enum Kind { case main, cloth, linen }
    var kind = Kind.main, height: CGFloat = 46, wide = false, on = false
    func makeBody(configuration c: Configuration) -> some View { Face(c: c, s: self) }
    struct Face: View {
        let c: Configuration, s: Patch; @State private var over = false; @Environment(\.isEnabled) private var enabled
        var body: some View {
            let fill: Color = s.kind == .main || s.on ? Look.crimson : .clear, edge: Color = s.kind == .main || s.on ? Color(rgb: 0xFFB9B0) : s.kind == .cloth ? Color(rgb: 0x9A6561) : Color(rgb: 0xB3786F)
            c.label.type(15, .bold, s.kind == .main || s.on ? Color(rgb: 0xFFF6EE) : s.kind == .cloth ? Look.bone : Look.ink).lineLimit(1).padding(.horizontal, s.height < 40 ? 14 : 22).frame(height: s.height).frame(maxWidth: s.wide ? .infinity : nil)
                .background { RoundedRectangle(cornerRadius: 3).fill(fill).overlay { RoundedRectangle(cornerRadius: 3).fill(.white.opacity(c.isPressed ? 0.14 : over ? 0.07 : 0)) } }
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(edge, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [5, 4.2])).padding(4) }
                .opacity(enabled ? 1 : 0.45).pressable().onHover { over = $0 }
        }
    }
}
struct Plain: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.opacity(c.isPressed ? 0.6 : 1).pressable() } }

/// A line to write on, sewn into the cloth.
struct Line: View {
    let hint: String; @Binding var text: String; var size: CGFloat = 18, dark = false, secret = false, long = false, go: () -> Void = {}
    @FocusState private var on: Bool
    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty { Text(hint).title(size, dark ? Look.boneQuiet : Color(rgb: 0x8D7364)).allowsHitTesting(false) }
            Group { if secret { SecureField("", text: $text) } else if long { TextField("", text: $text, axis: .vertical).lineLimit(1...4).padding(.vertical, 9) } else { TextField("", text: $text) } }.textFieldStyle(.plain).title(size, dark ? Look.bone : Look.ink).focused($on).onSubmit(go).accessibilityLabel(hint)
        }
        .frame(minHeight: 44, maxHeight: long ? nil : 44).overlay(alignment: .bottom) { Rectangle().fill(.clear).frame(height: 2).overlay { Dashes().stroke(on ? Look.crimson : Look.thread.opacity(dark ? 0.9 : 0.75), style: StrokeStyle(lineWidth: on ? 2.4 : 2, lineCap: .round, dash: [6, 5])) } }
        .contentShape(.rect).onTapGesture { on = true }
    }
}
struct Dashes: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }

extension Card {
    /// Changes whenever the drawing of this post has to change.
    var mark: String { "\(id) \(pile.rawValue) \(state.rawValue)" }
    var letter: String { String((post?.handle ?? "X").prefix(1)).uppercased() }
}

/// What the app tells the views about itself.
@MainActor @Observable final class Room {
    enum Page { case library, setup }
    var page = Page.library
    var open: String?
    var pile = Pile.keep
    var search = ""
    var said = ""
    var hasKey = false
    var just: String?                  // the post that's being sewn in right now
    @ObservationIgnored var copy: (String) -> Void = { _ in }
    @ObservationIgnored var addressChanged: () -> Void = {}
    @ObservationIgnored var quit: () -> Void = {}
    @ObservationIgnored private var hush: Task<Void, Never>?
    func say(_ s: String) { said = s; hush?.cancel(); hush = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { said = "" } } }
}
