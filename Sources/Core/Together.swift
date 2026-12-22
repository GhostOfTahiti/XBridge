import Foundation

/// Posts about the same thing: ten people post the same new tool, and it becomes one card with the original first.
/// Decided by facts only: the same project, the same page, or one post quoting the other.
public struct Together: Sendable, Equatable {
    /// For every post in a group of two or more: the one that stands for it.
    public private(set) var first: [String: String] = [:]
    /// The whole group, oldest post first.
    public private(set) var all: [String: [String]] = [:]

    public init(_ cards: [Card] = []) {
        var up: [String: String] = [:], owner: [String: String] = [:]
        func root(_ s: String) -> String { var r = s; while let u = up[r], u != r { r = u }; return r }
        let ready = cards.filter { $0.state != .waiting && $0.post != nil }
        for c in ready { up[c.id] = c.id }
        for c in ready { for t in Together.things(c) { if let o = owner[t] { let a = root(o), b = root(c.id); if a != b { up[b] = a } } else { owner[t] = c.id } } }
        for (_, l) in Dictionary(grouping: ready, by: { root($0.id) }) where l.count > 1 {
            let old = l.sorted { ($0.post!.date, $0.id) < ($1.post!.date, $1.id) }.map(\.id); all[old[0]] = old; for id in old { first[id] = old[0] }
        }
    }
    static let everywhere: Set = ["x.com", "twitter.com", "t.co", "github.com", "youtube.com", "youtu.be", "substack.com", "linkedin.com", "instagram.com", "tiktok.com", "discord.gg", "discord.com", "t.me", "google.com", "openai.com", "chatgpt.com", "claude.ai", "anthropic.com", "huggingface.co", "medium.com", "reddit.com", "apple.com", "arxiv.org"]
    /// What a post is about, as far as links can tell. A list of twenty tools isn't about any one of them.
    static func things(_ c: Card) -> [String] {
        guard let p = c.post else { return [] }
        var out = ["post " + c.id] + p.quoted.map { "post " + $0.id }
        let mine = (p.all + c.thread + c.useful.filter { $0.handle == p.handle }).flatMap(\.links), repos = Set(mine.compactMap(Links.repo).map { $0.lowercased() })
        if (1...2).contains(repos.count) { out += repos.map { "project " + $0 } }
        let pages = Set(mine.filter { Links.repo($0) == nil }.compactMap { l -> String? in
            guard let u = URLComponents(string: l.lowercased()), var h = u.host else { return nil }; if h.hasPrefix("www.") { h.removeFirst(4) }
            let path = u.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")), known = everywhere.contains { h == $0 || h.hasSuffix("." + $0) }
            // On a big site, only a page of its own counts, not somebody's profile.
            if known, ["x.com", "twitter.com", "t.co", "linkedin.com", "instagram.com", "github.com"].contains(where: { h == $0 || h.hasSuffix("." + $0) }) || path.isEmpty || path.hasPrefix("@") && !path.contains("/") { return nil }
            return "page \(h)/\(path)\(u.query.map { "?" + $0 } ?? "")"
        })
        return (1...3).contains(pages.count) ? out + pages : out
    }
}
