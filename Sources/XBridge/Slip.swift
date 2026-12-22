import AppKit
import Core
import SwiftUI

private final class Host<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

/// A small piece of linen without a title bar. It never takes the keyboard by itself: only when he clicks into it.
final class Slip: NSPanel {
    init<V: View>(_ view: V) {
        let h = Host(rootView: view.background { Linen() }.clipShape(.rect(cornerRadius: 14)).overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(.black.opacity(0.18)) })
        super.init(contentRect: NSRect(origin: .zero, size: h.fittingSize), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = h; isOpaque = false; backgroundColor = .clear; hasShadow = true; level = .statusBar; collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; hidesOnDeactivate = false; isReleasedWhenClosed = false; title = "XBridge"; appearance = NSAppearance(named: .aqua); becomesKeyOnlyIfNeeded = true
    }
    override var canBecomeKey: Bool { true }
}

/// The card for a copied link. Without one, it shows the last saves.
struct SaveCard: View {
    @Environment(Library.self) private var library
    @Environment(Room.self) private var room
    let id: String?, close: () -> Void, open: (String?) -> Void
    @State private var words = ""
    @State private var preview: Post?
    @State private var trouble: String?
    @State private var image: NSImage?
    @State private var saved = false
    @State private var left = 1.0
    @State private var over = false
    private var have: Card? { id.flatMap(library.has) }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { if id != nil { post } else { recent } }.padding(18).frame(width: 300)
            .onHover { over = $0 }
            .task { await fetch() }
            .task { await wait() }
    }
    private var post: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack { Color(rgb: 0x2A0D12)
                if let i = image { Image(nsImage: i).resizable().scaledToFill() } else if preview == nil, trouble == nil { Text("Reading the post").title(17, Look.boneSoft) } else { Text(String((preview?.handle ?? "X").prefix(1)).uppercased()).title(60, Color(rgb: 0xDA3550)) }
            }.frame(width: 264, height: 146).clipped()
            Text(have?.title ?? preview.map(Eyes.plainTitle) ?? trouble ?? "A post on X").title(20).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            Text(saved ? "Saved. You can close this." : have != nil ? "You already have this one, in \(have!.pile.name)." : preview.map { "@\($0.handle). New to your library." } ?? "New to your library.").type(13.5, saved || have != nil ? .bold : .regular, saved || have != nil ? Look.thread : Look.inkSoft).padding(.top, 4)
            if !saved {
                Line(hint: "A few words, if you like", text: $words, size: 17) { save() }.padding(.top, 8).padding(.bottom, 14)
                Button(have == nil ? "Save" : words.isEmpty ? "Open it" : "Add the words") { have != nil && words.isEmpty ? open(id) : save() }.buttonStyle(Patch(wide: true))
            } else { Button("Open it") { open(id) }.buttonStyle(Patch(kind: .linen, wide: true)).padding(.top, 14) }
            GeometryReader { g in Dashes().stroke(Look.thread.opacity(0.55), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 5])).frame(width: g.size.width * left, height: 2) }.frame(height: 2).padding(.top, 12).opacity(left < 1 ? 1 : 0)
        }
    }
    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Copy a post's link on X").title(20); Text("It shows up here, ready to save.").type(14.5, .regular, Look.inkSoft)
            ForEach(library.cards.prefix(3)) { c in
                Button { open(c.id) } label: { HStack(spacing: 10) {
                    if let p = library.picture(c), c.state != .waiting { Sewn("small \(c.mark)", 144, 80) { [pile = c.pile, seed = c.id.hashValue & 1023] in Drawings.load(p, 300).flatMap { Stitch.picture($0, 36, 20, 4, pile, seed: seed) } }.scaleEffect(0.5).frame(width: 72, height: 40) } else { RoundedRectangle(cornerRadius: 1).strokeBorder(Look.thread.opacity(0.6), style: StrokeStyle(lineWidth: 1.4, dash: [4, 4])).frame(width: 72, height: 40) }
                    Text(c.title.isEmpty ? "Reading" : c.title).type(14, .medium).lineLimit(2).multilineTextAlignment(.leading); Spacer(minLength: 0) } }.buttonStyle(Plain())
            }
            Button("Open the library") { open(nil) }.buttonStyle(Patch(wide: true)).padding(.top, 4)
        }
    }
    private func save() { guard let id else { return }; let new = have == nil; library.save([id], words: words, from: "Mac"); words = ""; if new { room.just = id }; withAnimation(.easeOut(duration: 0.2)) { saved = true; left = 1 } }
    private func fetch() async {
        guard let id else { return }
        if let p = have.flatMap(library.picture) { image = NSImage(contentsOfFile: p) }; if have?.post != nil { preview = have?.post; return }
        do { let r = try await PublicReader().read(id); withAnimation(.easeOut(duration: 0.2)) { preview = r.post }
            var c = Card(id: id, words: "", from: ""); c.post = r.post; if let u = c.picture, let (d, code) = try? await Net.live.get(u), code == 200 { withAnimation(.easeOut(duration: 0.25)) { image = NSImage(data: d) } }
        } catch { trouble = (error as? Trouble)?.gone == true ? "This post is gone from X" : "Couldn't read it yet" }
    }
    /// Goes away by itself, but never while he's pointing at it or writing.
    private func wait() async {
        guard id != nil else { return }
        var t = 14.0
        while t > 0 { try? await Task.sleep(for: .milliseconds(200)); if Task.isCancelled { return }; if over || !words.isEmpty { t = max(t, 5) } else { t -= saved ? 0.6 : 0.2 }; withAnimation(.linear(duration: 0.2)) { left = min(1, t / 6) } }
        close()
    }
}
