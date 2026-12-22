import Foundation

public struct Trouble: Error, CustomStringConvertible, Equatable { public let description: String, gone: Bool; public init(_ d: String, gone: Bool = false) { description = d; self.gone = gone } }

/// Where posts come from. One small door, so the source can be swapped when it disappears.
public protocol Source: Sendable { func read(_ id: String) async throws -> Read }

/// The free public reader. No account is involved, so none can be banned.
public struct PublicReader: Source {
    let net: Net
    public init(net: Net = .live) { self.net = net }

    public func read(_ id: String) async throws -> Read {
        var last: Error = Trouble("The post couldn't be read.")
        for wait in [0.0, 1.5, 4] {
            if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
            do {
                let (code, j) = try await net.json("https://api.fxtwitter.com/2/conversation/\(id)")
                if code == 404 || j["code"].int == 404 { throw Trouble("This post is gone from X, or it's from a private account.", gone: true) }
                guard code == 200, var r = Self.parse(j) else { throw Trouble("The free reader answered with an error (\(code)).") }
                // A quoted post comes back shortened: its Article and its own quote are missing. So it's asked for on its own.
                r.post.quoted = await fill(r.post.quoted, depth: 1)
                return r
            } catch let t as Trouble where t.gone { throw t } catch { last = error }
        }
        // Without replies, but better than nothing.
        if let (code, j) = try? await net.json("https://api.fxtwitter.com/i/status/\(id)"), code == 200, let p = Self.post(j["tweet"]) { return Read(post: p, thread: [], replies: []) }
        throw last
    }
    private func fill(_ quoted: [Post], depth: Int) async -> [Post] {
        guard let q = quoted.first, depth <= 3, let (code, j) = try? await net.json("https://api.fxtwitter.com/2/status/\(q.id)"), code == 200, var full = Self.post(j["status"]) else { return quoted }
        full.quoted = await fill(full.quoted, depth: depth + 1)
        return [full]
    }

    public static func parse(_ j: JSON) -> Read? {
        guard let p = post(j["status"]) else { return nil }
        return Read(post: p, thread: j["thread"].array.compactMap(post).filter { $0.id != p.id }, replies: j["replies"].array.compactMap(post))
    }

    static func post(_ s: JSON) -> Post? {
        guard let id = s["id"].string ?? s["id"].int.map(String.init), let handle = s["author"]["screen_name"].string else { return nil }
        let facets = s["raw_text"]["facets"].array
        var links = facets.filter { $0["type"].string == "url" }.compactMap { $0["replacement"].string ?? $0["original"].string }
        if let c = s["card"]["url"].string { links.append(c) }
        let m = s["media"], a = article(s["article"], &links)
        var seen = Set<String>()
        links = links.map(Links.clean).filter { !$0.contains("/status/\(id)") && !$0.contains("/i/article/") && seen.insert($0.lowercased()).inserted }
        return Post(
            id: id, url: "https://x.com/\(handle)/status/\(id)", handle: handle, name: s["author"]["name"].string ?? handle,
            date: Date(timeIntervalSince1970: Double(s["created_timestamp"].int ?? 0)), text: Hidden.show(s["text"].string ?? s["raw_text"]["text"].string ?? ""), language: s["lang"].string,
            links: links,
            photos: m["photos"].array.compactMap { p in p["url"].string.map { Photo(url: $0.components(separatedBy: "?name=")[0], about: p["altText"].string.flatMap { $0.isEmpty ? nil : Hidden.show($0) }) } },
            videos: m["videos"].array.map(video),
            article: a, quoted: post(s["quote"]).map { [$0] } ?? [],
            note: s["community_note"].string ?? s["community_note"]["text"].string, replyingTo: s["replying_to"]["status"].string ?? s["replying_to_status"].string)
    }
    private static func video(_ v: JSON) -> Video {
        let w = v["width"].int ?? 0, h = v["height"].int ?? 0
        var sizes = (v["formats"].array + v["variants"].array).compactMap { f -> Video.Size? in
            guard let u = f["url"].string, u.contains(".mp4") else { return nil }
            // The size is written in the link itself: …/avc1/1280x720/…
            let part = u.split(separator: "/").first { $0.range(of: #"^\d+x\d+$"#, options: .regularExpression) != nil }?.split(separator: "x").compactMap { Int($0) }
            return Video.Size(url: u, bitrate: f["bitrate"].int ?? 0, height: part.map { min($0[0], $0[1]) } ?? min(w, h))
        }.sorted { ($0.height, $0.bitrate) > ($1.height, $1.bitrate) }
        if sizes.isEmpty, let u = v["url"].string { sizes = [.init(url: u, bitrate: 2_000_000, height: min(w, h))] }
        if case .number(let d) = v["duration"] { return Video(still: v["thumbnail_url"].string, seconds: d, sizes: sizes) }
        return Video(still: v["thumbnail_url"].string, seconds: 0, sizes: sizes)
    }
    private static func article(_ a: JSON, _ links: inout [String]) -> Article? {
        guard let title = a["title"].string else { return nil }
        let blocks = a["content"]["blocks"].array.compactMap { b -> String? in
            guard let t = b["text"].string?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return switch b["type"].string { case "header-one": "# " + t; case "header-two": "## " + t; case "header-three": "### " + t; case "unordered-list-item": "- " + t; case "ordered-list-item": "1. " + t; case "blockquote": "> " + t; case "code-block": "```\n\(t)\n```"; default: t }
        }
        let map = a["content"]["entityMap"], entities: [JSON] = if case .object(let o) = map { Array(o.values) } else { map.array }
        for e in entities { let d = e["value"] == .null ? e : e["value"]; if let u = d["data"]["url"].string { links.append(u) }; if let c = d["data"]["markdown"].string { _ = c } }
        // Code in an Article hangs on the side of the text instead of standing in it.
        let code = entities.compactMap { ($0["value"] == .null ? $0 : $0["value"])["data"]["markdown"].string }
        let pictures = a["media_entities"].array.compactMap { $0["media_info"]["original_img_url"].string }
        let text = (blocks + (code.isEmpty ? [] : ["Code in the article:"] + code)).joined(separator: "\n\n")
        return Article(title: Hidden.show(title), text: Hidden.show(text.isEmpty ? a["preview_text"].string ?? "" : text), cover: a["cover_media"]["media_info"]["original_img_url"].string, pictures: pictures)
    }
}

/// The internet, or a pretend one in tests.
public struct Net: Sendable {
    public var send: @Sendable (URLRequest) async throws -> (Data, Int)
    public init(send: @escaping @Sendable (URLRequest) async throws -> (Data, Int)) { self.send = send }
    public static let live: Net = {
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 25; c.httpAdditionalHeaders = ["User-Agent": "XBridge/1.0"]; c.httpMaximumConnectionsPerHost = 4
        let s = URLSession(configuration: c)
        return Net { r in let (d, a) = try await s.data(for: r); return (d, (a as? HTTPURLResponse)?.statusCode ?? 0) }
    }()
    public func get(_ url: String, _ headers: [String: String] = [:]) async throws -> (Data, Int) {
        guard let u = URL(string: url), u.scheme == "https" else { throw Trouble("That isn't a link XBridge can open.") }
        var r = URLRequest(url: u); headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
        return try await send(r)
    }
    public func json(_ url: String, _ headers: [String: String] = [:]) async throws -> (Int, JSON) { let (d, c) = try await get(url, headers); return (c, JSON.parse(d) ?? .null) }
}
