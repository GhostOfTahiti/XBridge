import AppKit
import Core
import SwiftUI

/// The library: one post on dark cloth, all of them on linen.
struct Window: View {
    @Environment(Library.self) private var library
    @Environment(Room.self) private var room
    static let cut: CGFloat = 606
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                Linen()
                Group { if room.page == .setup { Setup() } else { Pattern() } }.padding(.leading, Self.cut + 50).padding(.trailing, 34)
                Sewn("torn \(Int(g.size.height / 200))", Self.cut + 60, g.size.height) { [h = ceil(g.size.height / 200) * 200 + 200] in Stitch.torn(606, h) }.clipped().allowsHitTesting(false)
                Sewn("logo", 28, 28) { Stitch.logo(5.6) }.offset(x: 94, y: 15)
                if !room.said.isEmpty { Text(room.said).type(14, .medium, Look.bone).lineLimit(1).frame(maxWidth: 420, alignment: .leading).offset(x: 140, y: 20).transition(.opacity) }
                else if let w = status { Text(w).type(14, .regular, Look.boneQuiet).lineLimit(1).frame(maxWidth: 420, alignment: .leading).offset(x: 140, y: 20) }
                if let c = shown { One(card: c, tall: g.size.height).padding(.leading, 34).padding(.top, 62).frame(width: Self.cut - 26, alignment: .topLeading) } else { Empty().padding(.leading, 34).padding(.top, 90).frame(width: Self.cut - 40, alignment: .topLeading) }
            }
            .animation(.easeOut(duration: 0.2), value: room.said)
        }
    }
    private var shown: Card? { room.open.flatMap(library.has) ?? library.cards.first { $0.state != .waiting && $0.pile == .keep } ?? library.cards.first }
    private var status: String? {
        if let t = library.trouble { return t }; if library.waiting > 0 { return "Reading \(library.waiting) \(library.waiting == 1 ? "post" : "posts")" }
        if let c = library.hearing.flatMap(library.has) { return "Listening to the video of \(c.title)" }
        return library.settings.judge && !room.hasKey ? "The judge needs your Google key. Paste it in Setup." : nil
    }
}

private struct Empty: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Sewn("satin empty", 540, 110) { Stitch.satin("Save your first post", size: 44, width: 540) }
            Text("Copy a post's link on X. A small card shows up. Press Save, and it's stitched in here.").title(21, Look.bone).lineSpacing(5)
            Text("On your iPhone it's in the Share menu, once you've set that up in Setup.").type(16, .regular, Look.boneSoft)
        }
    }
}

/// One post in full. The picture stays in its frame when the post changes, and the next one is sewn over it.
private struct One: View {
    @Environment(Library.self) private var library
    @Environment(Room.self) private var room
    let card: Card, tall: CGFloat
    @State private var over = false
    @State private var sewn = false
    private let w = 536.8
    private var h: CGFloat { max(200, min(305, tall * 0.62 - 178)) }      // in a low window the words need the room more
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { picture.padding(.bottom, 8); Details(card: card).id(card.id) }
    }
    /// The real picture on the left, sewn on the right. Point at it, and the threads part.
    private var picture: some View {
        ZStack(alignment: .topLeading) {
            if Loom.works {
                Live(key: card.mark, kind: library.picture(card) == nil ? .full : card.pile == .keep ? .full : card.pile == .look ? .red : .holes, half: library.picture(card) != nil && card.pile == .keep, onSewn: { sewn = true; if room.just == card.id { room.just = nil } }) { [p = library.picture(card), l = card.letter] in p.map { Drawings.load($0, 1400) } ?? Stitch.letter(l, wide: true) }
            } else if let p = library.picture(card), let i = Drawings.shared.get("real \(card.id)", { Drawings.load(p, 1200) }) { Image(decorative: i, scale: 1).resizable().scaledToFill().frame(width: w, height: h, alignment: i.height > i.width ? .top : .center).clipped() } else { Color(rgb: 0x2A0D12) }
            if card.pile == .keep, library.picture(card) != nil { Sewn("needle", 180, 140) { Stitch.needle() }.offset(x: 28, y: 84).opacity(over || !sewn ? 0 : 1).animation(.easeOut(duration: 0.3), value: sewn).allowsHitTesting(false) }
        }
        .frame(width: w, height: h).clipped().contentShape(.rect).onHover { o in withAnimation(.easeOut(duration: 0.25)) { over = o } }
        .onChange(of: card.mark) { sewn = false }
        .overlay(alignment: .bottomLeading) { if over, let v = card.post?.all.flatMap(\.videos).first?.link, let u = URL(string: v) { Button("Play the video") { NSWorkspace.shared.open(u) }.buttonStyle(Patch(height: 40)).padding(14) } }
        .accessibilityLabel("The picture of \(card.title)")
    }
}

private struct Details: View {
    @Environment(Library.self) private var library
    @Environment(Room.self) private var room
    let card: Card
    @State private var words = ""
    private var name: String { card.title.isEmpty ? "Reading the post" : card.title }
    private var size: Double { name.count > 30 ? 31 : 38 }
    var body: some View {
        let others = library.index.others(card)
        VStack(alignment: .leading, spacing: 0) {
            Sewn("satin \(name)", 548, Stitch.height(name, size: size, width: 548)) { [name, size] in Stitch.satin(name, size: size, width: 548) }.offset(x: -4).accessibilityLabel(name)
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    Line(hint: "A few words about it", text: $words, size: 19, dark: true, long: true) { keepWords() }.frame(maxWidth: 520)
                    if !card.summary.isEmpty { Text(card.summary).type(16, .regular, Look.bone).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }
                    if card.state != .waiting { Text(card.reason).type(15, .medium, Look.boneSoft).fixedSize(horizontal: false, vertical: true) }
                    VStack(alignment: .leading, spacing: 5) { ForEach(card.facts, id: \.self) { f in HStack(alignment: .top, spacing: 9) { cross; Text(f).type(14.5, .regular, Look.boneSoft).fixedSize(horizontal: false, vertical: true) } } }
                    if !others.isEmpty {
                        Text("Also about this").type(14.5, .bold, Look.bone).padding(.top, 5)
                        VStack(alignment: .leading, spacing: 5) { ForEach(others) { o in Button { keepWords(); room.open = o.id } label: { HStack(alignment: .top, spacing: 9) { cross; Text("\(o.title), by @\(o.post?.handle ?? "")").type(14.5, .regular, Look.bone).underline(true, pattern: .dash, color: Color(rgb: 0x9A6561)).multilineTextAlignment(.leading) } }.buttonStyle(Plain()) } }
                    }
                }.padding(.trailing, 14).padding(.top, 2).padding(.bottom, 22)
            }.scrollIndicators(.never).frame(maxHeight: .infinity).mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 26) } }
            HStack(spacing: 10) {
                Button("Give to an agent") { keepWords(); room.copy(give(others)); room.say("Copied. Paste it to your agent.") }.buttonStyle(Patch())
                Button("Open on X") { if let u = URL(string: card.url) { NSWorkspace.shared.open(u) } }.buttonStyle(Patch(kind: .cloth))
                Spacer(minLength: 0)
            }.padding(.top, 8)
            HStack(spacing: 8) {
                Text("Pile").type(14, .regular, Look.boneQuiet)
                ForEach(Pile.allCases, id: \.self) { p in Button(p.name) { library.change(card.id) { $0.moved = p }; room.say("Moved to \(p.name).") }.buttonStyle(Patch(kind: .cloth, height: 36, on: card.pile == p && card.state != .waiting)) }
            }.padding(.top, 10).padding(.bottom, 22)
        }
        .onAppear { words = card.words }.onChange(of: card.words) { words = card.words }.onDisappear { keepWords() }
    }
    private var cross: some View { Sewn("dot", 11, 11) { Stitch.canvas(11, 11) { Stitch.one($0, 0, 0, 11, Stitch.red) } }.padding(.top, 5).accessibilityHidden(true) }
    private func give(_ others: [Card]) -> String { "\(card.page(with: others))\nThis post is saved in \(library.shelf.root)/Posts, in the folder that ends with \(card.id)." }
    private func keepWords() { let w = words.trimmingCharacters(in: .whitespacesAndNewlines); if w != card.words { library.change(card.id) { $0.words = w } } }
}

/// All posts, as patches on linen, with the growing pattern underneath.
private struct Pattern: View {
    @Environment(Library.self) private var library
    @Environment(Room.self) private var room
    var body: some View {
        @Bindable var room = room
        // Old posts that are still being brought in stay out of the way until they're read.
        let all = library.index, coming = room.search.isEmpty && room.pile == .look ? library.cards.filter { $0.state == .waiting && $0.from != "Import" } : []
        let given = all.find(room.search, pile: room.search.isEmpty ? room.pile : nil, together: true), list = coming + given
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Line(hint: "Find a post", text: $room.search, size: 18)
                Button("Setup") { room.page = .setup }.buttonStyle(Plain()).type(15, .medium, Look.inkSoft).padding(.leading, 18).frame(height: 44)
            }.padding(.top, 12)
            HStack(alignment: .bottom, spacing: 26) {
                ForEach(Pile.allCases, id: \.self) { p in
                    Button { room.pile = p; room.search = "" } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 7) { Text(p.name).title(27, room.pile == p && room.search.isEmpty ? Look.thread : Look.inkSoft.opacity(0.75)); Text("\(all.find("", pile: p, together: true).count)").type(14, .medium, Look.inkSoft) }
                            .padding(.bottom, 5).overlay(alignment: .bottom) { if room.pile == p, room.search.isEmpty { Dashes().stroke(Look.crimson, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, dash: [6, 5])).frame(height: 2) } }
                    }.buttonStyle(Plain())
                }
                Spacer()
                if !given.isEmpty { let l = Array(given.prefix(60)); Button(l.count == 1 ? "Give this 1" : "Give these \(l.count)") { room.copy(batch(l, all)); room.say("\(l.count) \(l.count == 1 ? "post" : "posts") copied. Paste \(l.count == 1 ? "it" : "them") to your agent.") }.buttonStyle(Patch(kind: .linen, height: 38)) }
            }.padding(.top, 14).padding(.bottom, 14)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 144, maximum: 170), spacing: 13, alignment: .topLeading)], alignment: .leading, spacing: 16) { ForEach(list) { Small(card: $0, more: all.others($0).count) } }.padding(.top, 4).padding(.bottom, 20)
                if list.isEmpty { Text(room.search.isEmpty ? empty : "Nothing here has those words.").title(19, Look.inkSoft).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 20) }
            }.scrollIndicators(.never).mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.012), .init(color: .black, location: 0.95), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            GeometryReader { g in
                let piles = library.cards.reversed().filter { $0.state != .waiting }.map(\.pile), w = floor(g.size.width)
                VStack(alignment: .leading, spacing: 6) {
                    Sewn("border \(w)", w, 28) { Stitch.border(w) }
                    Sewn("pattern \(w) \(piles.map { String($0.rawValue.first!) }.joined().hashValue)", w, 98) { Stitch.pattern(piles, width: w, height: 98) }
                    Text(piles.isEmpty ? "Every post you save adds a stitch." : "\(piles.count) \(piles.count == 1 ? "post" : "posts"), one stitch each").type(13.5, .regular, Look.inkSoft)
                }
            }.frame(height: 166).padding(.bottom, 14)
        }
    }
    private var empty: String { switch room.pile { case .keep: "Nothing here yet."; case .look: "Nothing needs your eye."; case .skip: "Nothing skipped. Skipped posts stay here, they're never deleted." } }
    /// The whole batch for an agent: what he said about each one, and where to read it.
    private func batch(_ l: [Card], _ all: Shelf.Index) -> String {
        "Posts from X that I saved. Each one is a reference to learn from. Read `post.md` in its folder under \(library.shelf.root)/Posts, my words come first.\n\n" + l.map { c in "- \(c.title)\(c.words.isEmpty ? "" : "\n  I said: \(c.words.replacingOccurrences(of: "\n", with: " "))")\(c.summary.isEmpty ? "" : "\n  \(c.summary)")\n  Folder: \(folder(c))\n  \(c.url)" + all.others(c).map { "\n  Same thing: \($0.title). Folder: \(folder($0))" }.joined() }.joined(separator: "\n") + "\n"
    }
    private func folder(_ c: Card) -> String { [c.post?.handle, c.id].compactMap { $0 }.joined(separator: " ") }
}

private struct Small: View {
    @Environment(Library.self) private var library
    @Environment(Room.self) private var room
    let card: Card, more: Int; @State private var over = false
    var body: some View {
        Button { room.open = card.id } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    // More posts about the same thing lie underneath.
                    ForEach(Array((1...max(1, min(2, more))).reversed()), id: \.self) { i in if more >= i { RoundedRectangle(cornerRadius: 1).fill(Color(rgb: i == 1 ? 0x7A1626 : 0x4A0E18)).overlay { RoundedRectangle(cornerRadius: 1).strokeBorder(Color(rgb: 0xD9697A).opacity(0.5), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [4, 3.4])).padding(2) }.offset(x: Double(i) * 4, y: Double(i) * 4) } }
                    if card.state == .waiting { RoundedRectangle(cornerRadius: 1).strokeBorder(Look.thread.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [5, 5])) }
                    else if let p = library.picture(card) { Sewn("small \(card.mark)", 144, 80) { [pile = card.pile, seed = card.id.hashValue & 1023] in Drawings.load(p, 300).flatMap { Stitch.picture($0, 36, 20, 4, pile, seed: seed) } } }
                    else { Sewn("letter \(card.letter)", 180, 100) { [l = card.letter] in Stitch.letter(l) }.scaleEffect(0.8).frame(width: 144, height: 80).opacity(card.pile == .skip ? 0.35 : 1) }
                }.frame(width: 144, height: 80).offset(y: over ? -3 : 0).shadow(color: .black.opacity(over && card.pile == .keep ? 0.35 : 0), radius: 6, y: 5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(card.title.isEmpty ? "Reading" : card.title).type(13, .medium, Look.ink).lineLimit(2).multilineTextAlignment(.leading)
                    if more > 0 { Text("\(more + 1) posts on this").type(13, .regular, Look.thread) }
                }.frame(width: 144, alignment: .topLeading).padding(.top, more > 0 ? 6 : 0)
            }
        }.buttonStyle(Plain()).onHover { h in withAnimation(.easeOut(duration: 0.15)) { over = h } }.accessibilityLabel(card.title)
    }
}
