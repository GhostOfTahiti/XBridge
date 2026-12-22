import Foundation
import Testing
@testable import Core

private func sample(_ n: String) -> JSON { JSON.parse(FileManager.default.contents(atPath: URL(fileURLWithPath: #filePath).deletingLastPathComponent().path + "/Posts/\(n).json")!)! }
/// A pretend internet that knows a few addresses.
private func net(_ pages: [String: JSON], judge: JSON? = nil, seen: Box = Box()) -> Net {
    Net { r in
        let u = r.url!.absoluteString
        if u.contains("/decisions") { seen.add(r.httpBody ?? Data()); return judge.map { ($0.line, 200) } ?? (Data("{}".utf8), 400) }
        for (k, v) in pages where u.contains(k) { return (v.line, v["code"].int == 404 ? 404 : 200) }
        return (Data(), 404)
    }
}
private final class Box: @unchecked Sendable { private let l = NSLock(); private var all: [Data] = []; func add(_ d: Data) { l.withLock { all.append(d) } }; var text: String { l.withLock { all.map { String(decoding: $0, as: UTF8.self) }.joined() } } }
private func answers(_ n: [String: Double], kind: String = "tool", folder: String = "folder_1") -> JSON {
    var a: [String: JSON] = [:]; for (k, v) in n { a[k] = k == "depth" ? ["score": .number(v)] : ["noul": .number(v), "confidence": .number(0.9)] }
    a["kind"] = ["choice": .string(kind)]; a["place"] = ["choice": "link"]; a["folder"] = ["choice": .string(folder), "confidence": .number(0.9)]
    return ["answers": .object(a), "usage": ["total_input_tokens": 1200]]
}
private func place() -> String { let p = NSTemporaryDirectory() + "xbridge-" + UUID().uuidString; try? FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true); return p }

@Suite struct Reading {
    @Test func linksInAnyShape() {
        #expect(Links.posts(in: "https://x.com/theo/status/2132704091541508545?a=q&s=46 twitter.com/a/status/55555/video/1 [X](https://x.com/i/status/777777) https://x.com/theo/status/2132704091541508545") == ["2132704091541508545", "55555", "777777"])
        #expect(Links.posts(in: "https://x.com/theo https://example.com/a/status/12345").isEmpty)
        #expect(Links.clean("https://www.youtube.com/watch?v=ljZ6d3Hjk4w&utm_source=x") == "https://www.youtube.com/watch?v=ljZ6d3Hjk4w")
        #expect(Links.clean("https://x.com/a/status/1?s=46&t=x") == "https://x.com/a/status/1")
        #expect(Links.repo("https://github.com/NVIDIA/NOCA/tree/main") == "NVIDIA/NOCA"); #expect(Links.repo("https://github.com/topics/rust") == nil); #expect(Links.repo("https://gist.github.com/a/b") == nil)
    }
    @Test func pictureLinksStayWhole() {
        #expect(Photo(url: "https://pbs.twimg.com/media/A_b.jpg").size("orig") == "https://pbs.twimg.com/media/A_b?format=jpg&name=orig"); #expect(Photo(url: "https://pbs.twimg.com/media/A_b?format=png").size("large").hasPrefix("https://pbs.twimg.com/media/A_b?"))
    }
    @Test func theLinkInTheReplyIsFound() throws {
        let r = try #require(PublicReader.parse(sample("reply-link")))
        #expect(r.post.handle == "3DAIStudio"); #expect(r.replies.count == 14)
        #expect(r.replies.first { $0.handle == r.post.handle }?.links == ["https://www.youtube.com/watch?v=ljZ6d3Hjk4w"])
        let v = try #require(r.post.videos.first); #expect(v.link?.contains("1280x720") == true); #expect(v.sizes.first?.height == 1080); #expect(v.under(14)?.contains("480x270") == true || v.under(14)?.contains("640x360") == true)
    }
    @Test func quotesAndProjects() throws {
        let r = try #require(PublicReader.parse(sample("loud-quote")))
        #expect(r.post.quoted.first?.handle == "NVIDIAAI"); #expect(r.post.quoted.first?.videos.count == 1); #expect(r.post.links == ["https://github.com/NVIDIA/NOCA"]); #expect(r.post.text.contains("英伟达"))
    }
    @Test func goneIsGone() async { await #expect(throws: Trouble("This post is gone from X, or it's from a private account.", gone: true)) { try await PublicReader(net: net(["conversation": sample("gone")])).read("1") } }
    @Test func hiddenLettersShow() {
        #expect(Hidden.show("a\u{200B}b") == "ab"); #expect(Hidden.show("hi\u{E0072}\u{E006D}!") == "hi[hidden: rm]!"); #expect(Hidden.show("👨‍👩‍👧 ok") == "👨‍👩‍👧 ok"); let flag = "🏴\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}"; #expect(Hidden.show(flag) == flag)
    }
}

@Suite struct Judging {
    @Test func loudIsNeverPointsOff() {
        var quiet = Verdict(); quiet.useful = 0.9; quiet.depth = 0.75; quiet.shown = 0.8; var loud = quiet; loud.loud = 1
        #expect(quiet.worth == loud.worth); #expect(loud.pile == .keep)
    }
    @Test func hisWordsWinAndStayHere() async throws {
        let seen = Box(), n = net([:], judge: answers(["useful": 0.05, "depth": 0.1, "shown": 0.1, "loud": 0.9, "sells": 0.9, "promised": 0.1, "person": 0.1]), seen: seen), r = try #require(PublicReader.parse(sample("loud-quote")))
        var c = Card(id: "2134453829488017882", words: "absolute gorgeous, for my secret project", from: "Mac"); c.post = r.post
        (c.verdict, _) = try await Judge(net: n).judge(r, repos: [], folders: ["01 Web & Apps", "02 Games & 3D"], key: "k")
        #expect(c.verdict?.pile == .skip); #expect(c.pile == .keep); #expect(c.verdict?.folder == "Games & 3D")
        #expect(!seen.text.contains("gorgeous")); #expect(!seen.text.contains("secret")); #expect(seen.text.contains("END OF DOCUMENT")); #expect(!seen.text.contains("ultra_high"))
        c.moved = .look; #expect(c.pile == .look)
    }
    @Test func plainWords() {
        #expect(Taste.pile("") == nil); #expect(Taste.pile("!!") == nil); #expect(Taste.pile("Especially this one") == .keep); #expect(Taste.pile("use its mistake, not his solution") == .keep); #expect(Taste.pile("Is this real") == .look); #expect(Taste.pile("no need to add these") == .skip)
    }
}

@Suite struct Keeping {
    @MainActor private func library(_ root: String, judge: JSON? = nil, key: String? = "k") -> Library {
        var s = Settings(); s.folder = root; let n = net(["conversation/2134329581247103081": sample("reply-link"), "conversation/2134453829488017882": sample("loud-quote"), "status/2134419454968971293": ["code": 404], "repos/NVIDIA/NOCA": ["full_name": "NVIDIA/NOCA", "stargazers_count": 6461, "license": ["spdx_id": "Apache-2.0"], "pushed_at": "2026-12-21T21:16:34Z", "description": "A computer-use agent"], "conversation/9": ["code": 404]], judge: judge)
        let l = Library(settings: s, net: n, saves: false, listener: { v, _, _ in .init(said: "[0:00] Said in the film.", shows: nil, sheet: Data([9])) }); l.key = { key }; return l
    }
    private func settle(_ l: Library) async throws { for _ in 0..<400 { if await l.waiting == 0, await l.working == nil, await l.hearing == nil, await !l.cards.contains(where: { $0.state == .ready && $0.unheard }) { return }; try await Task.sleep(for: .milliseconds(50)) } }

    @Test func aSaveIsReadJudgedAndFound() async throws {
        let root = place(); defer { try? FileManager.default.removeItem(atPath: root) }
        let l = await library(root, judge: answers(["useful": 0.95, "depth": 3, "shown": 0.8, "loud": 0.9, "sells": 0.1, "promised": 0.1, "person": 0.2, "reply_0": 0.9]))
        #expect(await l.save(["2134453829488017882"], words: "", from: "Mac") == (1, 0)); try await settle(l)
        let c = try #require(await l.has("2134453829488017882")); #expect(c.state == .ready); #expect(c.pile == .keep); #expect(c.repos.first?.stars == 6461); #expect(c.facts.contains("Loud writing, real content")); #expect(c.facts.contains { $0.contains("6,461 stars") })
        #expect(await l.save(["2134453829488017882"], words: "for the bridge", from: "iPhone") == (0, 1))
        let page = try String(contentsOfFile: root + "/Posts/szw666888 2134453829488017882/post.md", encoding: .utf8)
        #expect(page.range(of: "for the bridge")!.lowerBound < page.range(of: "英伟达")!.lowerBound)
        let i = Shelf.Index(Shelf(root).all()); #expect(i.find("nvidia agent").count == 1); #expect(i.find("banana").isEmpty); #expect(i.find("said film").count == 1, "words from the video are found too")
        let said = try await Agents.call("find", ["words": "bridge"], "Ada", cards: { i }, save: { _ in (0, 0) }); #expect(said.contains("for the bridge"))
        #expect(page.contains("Said in the video")); #expect(FileManager.default.fileExists(atPath: root + "/Posts/szw666888 2134453829488017882/quoted video moments.jpg")); #expect(await l.has("2134453829488017882")?.facts.contains { $0.contains("its words are written down") } == true)
        try await Task.sleep(for: .seconds(2)); #expect(try String(contentsOfFile: root + "/INDEX.md", encoding: .utf8).contains("## Keep (1)"))
    }
    @Test func withoutAKeyEverythingElseWorks() async throws {
        let root = place(); defer { try? FileManager.default.removeItem(atPath: root) }; let l = await library(root, key: nil)
        await l.save(["2134329581247103081", "9"], words: "", from: "Mac"); try await settle(l)
        let c = try #require(await l.has("2134329581247103081")); #expect(c.state == .ready); #expect(c.verdict == nil); #expect(c.pile == .look); #expect(c.links.contains("https://www.youtube.com/watch?v=ljZ6d3Hjk4w")); #expect(c.facts.first?.contains("youtube.com") == true)
        #expect(await l.has("9")?.state == .gone)
    }
    @Test func theShortcutHoldsWhatItNeeds() throws {
        let p = Shortcut.plist(address: "x.example.com", key: "KEY"), d = try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0), s = String(decoding: d, as: UTF8.self)
        #expect(s.contains("https://x.example.com/save")); #expect(s.contains("Bearer KEY")); #expect(s.contains("ActionExtension")); #expect(!s.contains("WFTextTokenAttachment"))
        // Every placeholder has something behind it, and the shared post is in both the first step and the message.
        #expect(s.components(separatedBy: "ExtensionInput").count == 3); #expect(s.components(separatedBy: "\u{FFFC}").count - 1 == 5)
    }
    @Test func postsMoveAlongWithTheFolder() async throws {
        let a = place(), b = place(); defer { for p in [a, b] { try? FileManager.default.removeItem(atPath: p) } }
        var read = Card(id: "11", words: "", from: "Mac"); read.state = .ready; read.title = "Read"; try Shelf(a).save(read)
        try Shelf(a).save(Card(id: "22", words: "mine", from: "Mac")); try Shelf(b).save(Card(id: "11", words: "gorgeous", from: "Mac"))
        let l = await library(a, key: nil); await MainActor.run { l.settings.folder = b }
        let c = try #require(await l.has("11")); #expect(c.title == "Read"); #expect(c.words == "gorgeous"); #expect(await l.has("22")?.words == "mine"); #expect(Shelf(a).all().isEmpty)
    }
}
