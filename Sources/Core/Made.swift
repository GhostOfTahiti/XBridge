import Foundation

/// A made-up post for `XBridge demo`, read from `docs/demo/posts.json`.
public struct Made: Codable, Sendable {
    var title: String, summary: String, handle: String, name: String, text: String, picture: String?, pile: String, words: String?, kind: String?, repo: String?, stars: Int?, video: Double?, about: String?
    /// Puts it on the shelf as if it had been read and judged. `i` is its place, newest first.
    public func put(_ i: Int, in shelf: Shelf, from: String) {
        let when = Date.now.addingTimeInterval(-Double(i) * 9000 - 600); var c = Card(id: String(2_140_000_000_000 + i * 7919), words: words ?? "", from: "Demo", saved: when), links: [String] = []
        c.title = title; c.summary = summary; c.state = .ready; c.repliesRead = 12 + i * 3
        if let repo { links.append("https://github.com/\(repo)"); c.repos = [Repo(name: repo, exists: true, about: nil, stars: stars, licence: "MIT", updated: .now.addingTimeInterval(-86_400), archived: false)] }; if let about { links.append(about) }
        var v = Verdict(); v.useful = pile == "keep" ? 0.95 : pile == "look" ? 0.55 : 0.1; v.depth = pile == "keep" ? 0.8 : 0.3; v.shown = pile == "keep" ? 0.9 : pile == "look" ? 0.45 : 0.1; v.kind = kind ?? "look"; v.place = video == nil ? "text" : "video"; c.verdict = v
        c.post = Post(id: c.id, url: "https://x.com/\(handle)/status/\(c.id)", handle: handle, name: name, date: when.addingTimeInterval(-5000), text: text, language: "en", links: links, photos: [], videos: video.map { [Video(still: nil, seconds: $0, sizes: [], said: "[0:02] Here is how it works.", heard: true)] } ?? [])
        try? shelf.save(c); if let picture, let d = FileManager.default.contents(atPath: from + "/" + picture) { shelf.savePicture(d, "picture.jpg", c) }
    }
}
