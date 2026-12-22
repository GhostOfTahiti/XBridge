import Foundation

/// One post on X, with everything that was in it.
public struct Post: Codable, Sendable, Equatable, Identifiable {
    public var id: String, url: String, handle: String, name: String, date: Date
    public var text: String, language: String? = nil
    public var links: [String] = [], photos: [Photo] = [], videos: [Video] = []
    public var article: Article? = nil, quoted: [Post] = []          // none or one: a struct can't hold itself
    public var note: String? = nil                                   // what X's readers added underneath (Community Note)
    public var replyingTo: String? = nil

    /// The post and the posts it quotes, from the outside in.
    public var all: [Post] { [self] + quoted.flatMap(\.all) }
}
public struct Photo: Codable, Sendable, Equatable {
    public var url: String, about: String? = nil, words: String? = nil     // words: what's written in the picture
    /// X keeps every picture in several sizes under one name.
    public func size(_ s: String) -> String {
        guard url.contains("pbs.twimg.com/media/") else { return url }
        let base = url.components(separatedBy: "?")[0], ext = (base as NSString).pathExtension
        return ext.isEmpty ? "\(base)?format=jpg&name=\(s)" : "\(base.dropLast(ext.count + 1))?format=\(ext == "jpeg" ? "jpg" : ext)&name=\(s)"
    }
}
public struct Video: Codable, Sendable, Equatable {
    public struct Size: Codable, Sendable, Equatable { public var url: String, bitrate: Int, height: Int }
    public var still: String?
    public var seconds: Double
    public var sizes: [Size]                                   // biggest first
    public var said: String? = nil, shows: String? = nil       // the words spoken in it, and the words on its screen
    public var heard: Bool? = nil                              // true once the Mac has gone through it
    /// The link worth passing on: 720p is sharp enough to study and a fraction of the size.
    public var link: String? { (sizes.first { $0.height <= 720 } ?? sizes.last)?.url }
    /// The sharpest one that stays under a number of megabytes.
    public func under(_ megabytes: Double) -> String? { sizes.first { $0.height <= 480 && Double($0.bitrate) * seconds / 8_000_000 < megabytes }?.url }
}
public struct Article: Codable, Sendable, Equatable { public var title: String, text: String, cover: String? = nil, pictures: [String] = [] }

/// A post as it comes back: with its thread and the replies under it.
public struct Read: Sendable { public var post: Post, thread: [Post], replies: [Post] }

public enum Links {
    static let post = try! NSRegularExpression(pattern: #"(?:x|twitter|fxtwitter|vxtwitter|fixupx|fixvx)\.com/(?:i/web|i|[A-Za-z0-9_]{1,20})/(?:status|article)(?:es)?/(\d{2,25})"#, options: .caseInsensitive)

    /// Every post linked in a text, once each, in order.
    public static func posts(in s: String) -> [String] {
        var seen = Set<String>()
        return post.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range(at: 1), in: s).map { String(s[$0]) } }.filter { seen.insert($0).inserted }
    }
    /// The link without the marks that sharing and adverts add to it.
    public static func clean(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .,;)]>\"\n"))
        guard var c = URLComponents(string: t), let q = c.queryItems else { return t }
        let marks: Set = ["ref_src", "ref_url", "fbclid", "gclid", "si"], x = c.host?.hasSuffix("x.com") == true || c.host?.hasSuffix("twitter.com") == true
        let kept = q.filter { !$0.name.hasPrefix("utm_") && !marks.contains($0.name) && !(x && ["s", "t", "a"].contains($0.name)) }
        c.queryItems = kept.isEmpty ? nil : kept
        return c.string ?? t
    }
    /// "owner/name" for a link to a GitHub project, nil for any other page there.
    public static func repo(_ url: String) -> String? {
        guard let c = URLComponents(string: url), let h = c.host?.lowercased(), h == "github.com" || h == "www.github.com" else { return nil }
        let p = c.path.split(separator: "/").map(String.init)
        let pages: Set = ["features", "topics", "explore", "marketplace", "pricing", "settings", "login", "signup", "orgs", "users", "search", "sponsors", "enterprise", "security", "about", "blog", "collections", "trending", "new", "apps", "copilot"]
        guard p.count >= 2, !pages.contains(p[0].lowercased()) else { return nil }
        return p[0] + "/" + (p[1].hasSuffix(".git") ? String(p[1].dropLast(4)) : p[1])
    }
}

/// Text from the internet with its hidden characters made visible, so nothing can hide between the letters.
public enum Hidden {
    static func isHidden(_ u: Unicode.Scalar) -> Bool {
        switch u.value { case 0x200B, 0x2060...0x2064, 0x202A...0x202E, 0x2066...0x2069, 0xFEFF, 0xE0000...0xE007F, 0x00AD, 0x180E: true; default: false }
    }
    /// Marks that turn the direction of the writing around, and rare kinds of line breaks.
    static let turns: Set<UInt32> = [0x200E, 0x200F, 0x2028, 0x2029]
    /// Text from an agent or an app, made safe to show in a request: one line, nothing hidden, not too long.
    public static func line(_ s: String, _ limit: Int = 160) -> String {
        var ok = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            if u == "\n" || u == "\t" { ok.append(" ") }
            else if !isHidden(u), !turns.contains(u.value), u.properties.generalCategory != .control { ok.append(u) }
        }
        let one = String(ok).trimmingCharacters(in: .whitespaces)
        return one.count > limit ? one.prefix(limit - 1) + "…" : one
    }
    public static func show(_ s: String) -> String {
        guard s.unicodeScalars.contains(where: isHidden) else { return s }
        // Flags such as Scotland's are built from the same hidden letters, so those stay.
        var out = "", hidden = "", flag = false
        func flush() { if !hidden.isEmpty { out += "[hidden: \(hidden)]"; hidden = "" } }
        for u in s.unicodeScalars {
            if u.value == 0x1F3F4 { flush(); flag = true; out.unicodeScalars.append(u); continue }
            if (0xE0000...0xE007F).contains(u.value) {
                if flag { out.unicodeScalars.append(u); if u.value == 0xE007F { flag = false } }
                else if let c = Unicode.Scalar(u.value - 0xE0000), c.value >= 32, c.value < 127 { hidden.unicodeScalars.append(c) }
                continue
            }
            flag = false; flush()
            if !isHidden(u) { out.unicodeScalars.append(u) }
        }
        flush(); return out
    }
}
