import AppKit
import Core

// One program: the app, the helper for AI agents (XBridge connect Ada), and a few words for Terminal.
let words = CommandLine.arguments.dropFirst().map { $0 }
switch words.first {
case "connect": Connect.run(as: words.count > 1 ? words[1] : "An agent")
case "read", "find", "save":
    let rest = words.dropFirst().joined(separator: " "), links = Links.posts(in: rest).map { JSON.string($0) }
    let said = words.count > 2 && words[0] == "save" ? words.dropFirst(2).joined(separator: " ") : "", shelf = Shelf(Settings.load().library)
    do {
        // Saves go in a folder that the app watches, so they also work while it's closed.
        print(try await Agents.call(words[0], words[0] == "find" ? ["words": .string(rest)] : ["posts": .array(links), "words": .string(said)], "Terminal", cards: { Shelf.Index(shelf.all()) }, save: { n in let old = n.ids.count { shelf.card($0) != nil }; try? n.post(); return (n.ids.count - old, old) })); exit(0)
    } catch { print(error); exit(1) }
case "key": print(Proof.publicKey() ?? "This Mac has no security chip."); exit(0)      // for scripts/address.sh
default: break
}
let app = NSApplication.shared, delegate = AppDelegate(demo: ["demo", "picture"].contains(words.first) ? Demo(page: words.count > 1 ? words[1] : "library", file: words.count > 2 ? words[2] : nil) : nil)
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
