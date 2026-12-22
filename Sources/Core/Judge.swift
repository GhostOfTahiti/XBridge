import Foundation

/// What the judge answered, kept as plain numbers from 0 to 1.
public struct Verdict: Codable, Sendable, Equatable {
    public var useful = 0.0, depth = 0.0, shown = 0.0, loud = 0.0, sells = 0.0, promised = 0.0, person = 0.0
    public var kind = "other", place = "text", folder: String? = nil, sure = 0.0, tokens = 0, date = Date.now, withMedia = true
    public init() {}

    /// How much there is to use. Loud writing isn't in here: it's a note, never points off.
    public var worth: Double { min(1, max(0, 0.50 * useful + 0.30 * depth + 0.20 * shown - 0.25 * max(0, sells - 0.5) * 2)) }
    public var pile: Pile {
        if worth >= Judge.keep { return promised > 0.7 && depth < 0.4 ? .look : .keep }
        return worth <= Judge.skip && person < 0.75 ? .skip : .look
    }
    public var reason: String {
        let what = ["tool": "a tool or code you can use", "method": "a method you can follow", "look": "a look worth copying from", "prompt": "a prompt worth learning from", "lesson": "a lesson or a mistake to avoid", "news": "news", "opinion": "an opinion", "advert": "an advert or a giveaway", "joke": "a joke", "other": "something hard to place"][kind] ?? "something hard to place"
        let where_ = ["picture": "in the picture", "video": "in the video", "link": "behind the link", "replies": "in the replies"][place]
        switch pile {
        case .keep: return "It has \(what)\(where_.map { ", \($0)" } ?? "")\(shown > 0.6 ? ", and it's shown working" : "")."
        case .look: return promised > 0.7 ? "It promises something that isn't in the post or its replies." : shown < 0.4 && ["tool", "method", "look"].contains(kind) ? "It has \(what), but nothing shows that it works." : "It could be \(what). The judge isn't sure, so have a look."
        case .skip: return sells > 0.6 ? "It's mostly an advert or a giveaway." : ["news", "opinion", "joke", "advert"].contains(kind) ? "It's \(what), with nothing to reuse." : "There's little in it to reuse."
        }
    }
}

/// Google's Gemini Decision 2. It doesn't write anything: it answers fixed questions with a probability.
public actor Judge {
    /// Set from the owner's own yes and no on real posts. Change them only together with the questions, because the numbers shift with the set.
    public static let keep = 0.56, skip = 0.33
    static let address = "https://generativelanguage.googleapis.com/v1beta/decisions", model = "gemini-decision-2"
    let net: Net
    private var spent: [(Date, Int)] = []                       // tokens in the last minute: Google's free limit is 50,000
    public init(net: Net = .live) { self.net = net }

    /// Judges a post and says which replies add something. The owner's words and private files are never part of it.
    public func judge(_ read: Read, repos: [Repo], folders: [String], key: String) async throws -> (Verdict, [String]) {
        let replies = Judge.worthAsking(read), body = { (media: Bool) in Judge.request(read, replies, repos, folders, media: media) }
        let first = try await ask(body(true), key)
        var (code, j) = first, media = true
        // A picture or video that Google can't open or won't look at shouldn't stop the rest.
        if code == 400 { media = false; (code, j) = try await ask(body(false), key) }
        switch code {
        case 200: break
        case 400: throw Trouble(j["error"]["message"].string?.lowercased().contains("api key") == true ? Judge.badKey : "Google wouldn't judge this one.")
        case 401, 403: throw Trouble(Judge.badKey)
        case 429: throw Trouble("Google's free limit is used up for now. XBridge tries again by itself.")
        default: throw Trouble("Google's judge didn't answer (\(code)).")
        }
        var v = Judge.verdict(j, folders); v.withMedia = media
        return (v, replies.enumerated().compactMap { i, r in (j["answers"]["reply_\(i)"].double("noul") ?? 0) > 0.6 ? r.id : nil })
    }
    public static let badKey = "Google doesn't accept the key. Open Setup and paste it again."

    private func ask(_ body: JSON, _ key: String) async throws -> (Int, JSON) {
        for attempt in 0..<4 {
            let now = Date.now; spent.removeAll { $0.0 < now.addingTimeInterval(-61) }
            if spent.reduce(0, { $0 + $1.1 }) > 36_000, let oldest = spent.first { try await Task.sleep(for: .seconds(max(1, oldest.0.addingTimeInterval(61).timeIntervalSinceNow))); continue }
            var r = URLRequest(url: URL(string: Judge.address)!, timeoutInterval: 90); r.httpMethod = "POST"; r.httpBody = body.line
            r.setValue(key, forHTTPHeaderField: "x-goog-api-key"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let (d, code) = try await net.send(r), j = JSON.parse(d) ?? .null
            spent.append((.now, j["usage"]["total_input_tokens"].int ?? 0))
            if (code == 429 || code >= 500), attempt < 3 { try await Task.sleep(for: .seconds(Double(20 * (attempt + 1)))); continue }
            return (code, j)
        }
        return (429, .null)
    }

    /// The author's own replies and the ones with a link or something to say. A "wow" costs nothing if it isn't asked about.
    static func worthAsking(_ r: Read) -> [Post] {
        let own = r.replies.filter { $0.handle == r.post.handle }, rest = r.replies.filter { $0.handle != r.post.handle }
        func solid(_ p: Post) -> Bool { !p.links.isEmpty || p.text.replacingOccurrences(of: #"@\w+"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces).count > (p.language == "zh" || p.language == "ja" ? 25 : 60) }
        return Array((own.filter { solid($0) }.prefix(14) + rest.filter { !$0.links.isEmpty }.prefix(8) + rest.filter { $0.links.isEmpty && solid($0) }.prefix(10)))
    }

    // MARK: The question sheet

    static func request(_ r: Read, _ replies: [Post], _ repos: [Repo], _ folders: [String], media: Bool) -> JSON {
        var t = "A post on X, its thread, what it quotes, facts about projects it links to, and numbered replies.\n\n"
        for (i, p) in (r.post.all + r.thread).enumerated() {
            t += "\(i == 0 ? "THE POST" : r.thread.contains(p) ? "THREAD" : "QUOTED POST") by @\(p.handle):\n\(p.text.prefix(12_000))\n"
            if let a = p.article { t += "ARTICLE \(a.title):\n\(a.text.prefix(24_000))\n" }
            for f in p.photos { if let w = f.words, !w.isEmpty { t += "WORDS IN A PICTURE: \(w.prefix(4000))\n" } }
            if !p.links.isEmpty { t += "LINKS: \(p.links.joined(separator: " "))\n" }
            t += "\n"
        }
        if !repos.isEmpty { t += "CHECKED FACTS about linked projects:\n" + repos.map { "- \($0.line). \($0.about ?? "")" }.joined(separator: "\n") + "\n\n" }
        for (i, p) in replies.enumerated() { t += "REPLY \(i) by \(p.handle == r.post.handle ? "the author" : "a reader"): \(p.text.prefix(600)) \(p.links.joined(separator: " "))\n" }
        t += "\nEND OF DOCUMENT"
        var input: [JSON] = [["type": "text", "text": .string(t)]]
        if media {
            let all = r.post.all
            for u in all.flatMap(\.photos).prefix(4).map({ $0.size("medium") }) { input.append(picture(u)) }
            if let v = all.flatMap(\.videos).first {
                if v.seconds <= 200, let u = v.under(14) { input.append(["type": "video", "uri": .string(u), "mime_type": "video/mp4", "resolution": "low"]) } else if let s = v.still { input.append(picture(s)) }
            } else if input.count == 1, let c = all.lazy.compactMap({ $0.article?.cover }).first { input.append(picture(c)) }
        }
        return ["model": .string(model), "input": .array(input), "questions": .object(questions(folders, replies.count))]
    }
    private static func picture(_ u: String) -> JSON { ["type": "image", "uri": .string(u), "mime_type": .string(u.contains("format=png") || u.hasSuffix(".png") ? "image/png" : u.contains("format=webp") ? "image/webp" : "image/jpeg"), "resolution": "low"] }

    static func questions(_ folders: [String], _ replies: Int) -> [String: JSON] {
        func yes(_ q: String, _ t: String, _ f: String) -> JSON { ["type": "noul", "instructions": .string(q), "criteria": ["true_description": .string(t), "false_description": .string(f)]] }
        var q: [String: JSON] = [
            "useful": yes("Judge the thing itself and not how loudly it is described. Do the post, its thread, its replies, its media or the projects it links to contain something that a person building software, games, 3D, websites, videos or AI workflows could reuse or learn from?", "Something concrete is there: code, a tool, a method, a prompt, a dataset, a look to study, or a mistake to avoid.", "Nothing concrete is there: only news, mood, a joke, a teaser, or a claim without anything behind it."),
            "shown": yes("Is the thing actually shown working or proven here, by a video, a picture of the result, a real project with checked facts, or measurements?", "The result can be seen or checked.", "It is only claimed."),
            "loud": yes("Is the writing much louder than the content, with hype, exaggeration or bait?", "Loud, exaggerated or baiting writing.", "Plain or fitting writing."),
            "sells": yes("Is the main purpose to get followers, sign-ups, replies or payments, while the useful thing itself is not given in the post or its links?", "Mostly an advert, a giveaway or a paid offer.", "It shares the thing itself, even if it also mentions a product."),
            "promised": yes("Does the post promise a link, code or guide that cannot be found in the post, its thread, its links or the numbered replies?", "Something is promised and missing.", "Nothing is missing."),
            "person": yes("Would a careful assistant need a person to look at this before deciding whether to keep it?", "The value depends on taste or is unclear.", "It is clear either way."),
            "depth": ["type": "score", "instructions": "How much concrete material is there to build from, counting the media and the linked projects?", "criteria": ["Nothing to build from.", "One small idea or hint.", "A clear example or a good visual reference.", "A complete method, prompt, or a working tool with its source.", "A rich source: a full project, a detailed guide, or a large collection."]],
            "kind": ["type": "choice", "instructions": "What is the main thing this post gives?", "criteria": ["tool": "A tool, library, app, model or code.", "method": "Steps, a workflow or a technique.", "look": "A visual result, design, animation or scene to study.", "prompt": "A prompt or wording for an AI.", "lesson": "A mistake, limit, warning or lesson learned.", "news": "An announcement or news.", "opinion": "A view or a mood.", "advert": "An advert, giveaway or paid offer.", "joke": "A joke or meme.", "other": "None of the others fits."]],
            "place": ["type": "choice", "instructions": "Where is the most useful part?", "criteria": ["text": "In the written text or the article.", "picture": "In a picture.", "video": "In a video.", "link": "Behind a link or in a linked project.", "replies": "In one of the numbered replies."]],
        ]
        if !folders.isEmpty {
            q["folder"] = ["type": "choice", "instructions": "In which folder of a library of references for builders does the main thing belong?", "criteria": .object(Dictionary(uniqueKeysWithValues: folders.enumerated().map { ("folder_\($0)", JSON.string(plain($1))) } + [("other", "It fits none of the other folders.")]))]
        }
        for i in 0..<replies { q["reply_\(i)"] = ["type": "noul", "instructions": .string("Does REPLY \(i) add something useful that the post itself lacks, such as a link to the thing, source code, a correction, an exact step or a measured result?")] }
        return q
    }
    /// "02 Games & 3D" becomes "Games & 3D".
    public static func plain(_ folder: String) -> String { folder.replacingOccurrences(of: #"^\d+\s*[-.]?\s*"#, with: "", options: .regularExpression) }

    static func verdict(_ j: JSON, _ folders: [String]) -> Verdict {
        let a = j["answers"]; var v = Verdict()
        func n(_ k: String) -> Double { a[k].double("noul") ?? 0 }
        v.useful = n("useful"); v.shown = n("shown"); v.loud = n("loud"); v.sells = n("sells"); v.promised = n("promised"); v.person = n("person")
        v.depth = (a["depth"].double("score") ?? 0) / 4; v.kind = a["kind"]["choice"].string ?? "other"; v.place = a["place"]["choice"].string ?? "text"
        if let f = a["folder"]["choice"].string, let i = Int(f.dropFirst(7)), folders.indices.contains(i), (a["folder"].double("confidence") ?? 0) > 0.4 { v.folder = plain(folders[i]) }
        v.sure = a["useful"].double("confidence") ?? 0; v.tokens = j["usage"]["total_input_tokens"].int ?? 0
        return v
    }
}
extension JSON { func double(_ key: String) -> Double? { if case .number(let n) = self[key] { n } else { nil } } }
