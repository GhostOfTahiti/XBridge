import Core
import Foundation

/// `XBridge demo library|look|setup|phone|ask|card|fresh [picture.png]`: made-up posts and agents in a throwaway folder, for
/// pictures and for trying the look. The posts come from `docs/demo`, or from the folder in XBRIDGE_DEMO.
@MainActor struct Demo {
    let page: String, file: String?
    let folder = NSTemporaryDirectory() + "XBridge-demo-\(ProcessInfo.processInfo.processIdentifier)"
    var isSmall: Bool { page == "ask" || page == "card" }

    func library() -> Library {
        var s = Settings(); s.folder = folder + "/Posts of the demo"; s.address = "xbridge.example.com"; s.judge = false
        let from = ProcessInfo.processInfo.environment["XBRIDGE_DEMO"] ?? "docs/demo"
        if page != "fresh", let d = FileManager.default.contents(atPath: from + "/posts.json"), let l = try? JSONDecoder().decode([Made].self, from: d) { for (i, m) in l.enumerated() { m.put(i, in: Shelf(s.library), from: from) } }
        return Library(settings: s, saves: false)
    }
    func first(_ l: Library) -> String? { l.cards.first?.id }
    func play(_ room: Room, _ guests: Guests, _ library: Library) {
        guests.pretend()
        switch page {
        case "setup": room.page = .setup
        case "phone": room.page = .setup; guests.pretendPairing()
        case "look": room.pile = .look; room.open = library.cards.first { $0.pile == .look }?.id
        case "ask": guests.pretendAsk()
        case "fresh": room.hasKey = false
        default: room.just = library.cards.first?.id
        }
    }
}
