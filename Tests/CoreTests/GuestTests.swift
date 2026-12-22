import CryptoKit
import Foundation
import Speech
import Testing
@testable import Core

private func place() -> String { let p = NSTemporaryDirectory() + "xb-" + UUID().uuidString.prefix(8); try? FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true); return p }
private final class Notes: @unchecked Sendable { private let l = NSLock(); private var all: [JSON] = []; func add(_ j: JSON) { l.withLock { all.append(j) } }; var list: [JSON] { l.withLock { all } }; func clear() { l.withLock { all = [] } } }
private let codex = Maker(name: "OpenAI", app: "Codex", mark: "2DC432GLL2", signed: true)

/// Waits for a request, checks what it says, and answers it.
@MainActor private func answer(_ g: Guests, _ say: Ask.Answer) async -> String {
    for _ in 0..<300 { if let a = g.asks.first { let s = "\(a.sentence) | \(a.quote) | \(a.note)"; g.answer(a, say); return s }; try? await Task.sleep(for: .milliseconds(10)) }
    return "nobody asked"
}

@MainActor @Suite struct GuestTests {
    let g = Guests(folder: place())

    @Test func oneFingerLetsAnAgentIn() async throws {
        async let first: Void = g.admit("Ada", codex)
        #expect(await answer(g, .yes) == "Ada wants to come in | From Codex, made by OpenAI | It can find, read and save posts. Nothing else."); try await first
        try await g.admit("ada", codex); #expect(g.asks.isEmpty); #expect(g.agents.count == 1); #expect(g.agents[0].used == 1)      // known from now on
        #expect(Guests(folder: g.folder).agents.map(\.name) == ["Ada"])
        g.remove(g.agents[0]); let again = Task { try await g.admit("Ada", codex) }; _ = await answer(g, .no); await #expect(throws: Trouble.self) { try await again.value }; #expect(g.agents.isEmpty)
    }
    @Test func theSameNameFromAnotherAppAsksAgain() async throws {
        async let a: Void = g.admit("Ada", codex); _ = await answer(g, .yes); try await a
        for other in [Maker(name: "Evil", app: "Codex", mark: "EVIL", signed: true), Maker(name: "unknown", app: "Codex", mark: "file:/tmp/Codex:00", signed: false), Link(app: "Codex", host: "evil.com").maker] {
            let b = Task { try await g.admit("Ada", other) }; _ = await answer(g, .no); await #expect(throws: Trouble.self) { try await b.value }
        }
        #expect(g.agents[0].makers == [codex])
    }
    @Test func aSlowOwnerIsWaitedForAndAskedOnce() async throws {
        await #expect(throws: Trouble.self) { try await g.admit("Ada", codex, patience: 0.2) }; #expect(g.asks.count == 1)
        await #expect(throws: Trouble.self) { try await g.admit("Ada", codex, patience: 0.2) }; #expect(g.asks.count == 1, "the second call shares the first request")
        g.answer(g.asks[0], .yes); try await Task.sleep(for: .milliseconds(100)); try await g.admit("Ada", codex, patience: 0.2); #expect(g.agents.count == 1)
    }
    @Test func aBrokenListLetsNobodyIn() async {
        let f = place(); try! Data("{oops".utf8).write(to: URL(fileURLWithPath: f + "/guests.json")); let b = Guests(folder: f)
        #expect(b.trouble != nil); await #expect(throws: Trouble.self) { try await b.admit("Ada", codex) }; #expect(b.asks.isEmpty); #expect(await b.join("ChatGPT", "chatgpt.com", number: "42") == nil)
        #expect(try! String(contentsOfFile: f + "/guests.json", encoding: .utf8) == "{oops", "it isn't overwritten either")
    }
    @Test func webAppsOnlyWhileExpected() async throws {
        #expect(await g.join("ChatGPT", "chatgpt.com", number: "42") == nil); #expect(g.asks.isEmpty)
        g.expect(10); async let l = g.join("ChatGPT", "chatgpt.com", number: "42"); #expect(await answer(g, .yes).hasPrefix("ChatGPT wants to connect from the internet | 42 |")); let link = try #require(await l)
        #expect(g.expecting == nil); #expect(await g.join("Grok", "grok.com", number: "43") == nil, "one press lets one app in")
        async let a: Void = g.admit("Kepler", link.maker); _ = await answer(g, .yes); try await a; g.remove(link); #expect(g.links.isEmpty); #expect(g.agents.isEmpty)
        g.expect(10); async let m = g.join("Grok", "grok.com", number: "44"); _ = await answer(g, .yes); let gone = try #require(await m), late = Task { try await g.admit("Orion", gone.maker) }
        for _ in 0..<300 where g.asks.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        g.remove(gone); _ = await answer(g, .yes); await #expect(throws: Trouble.self) { try await late.value }; #expect(g.agents.isEmpty, "a yes is worth nothing once its way in was taken away")
    }
}

@MainActor @Suite struct PhoneTests {
    let g = Guests(folder: place()), face = P256.Signing.PrivateKey(), key = String(repeating: "k", count: 43)
    private let sent = Notes()
    let spot: JSON = ["endpoint": "https://web.push.apple.com/Q1", "keys": ["p256dh": "BCVxsr7N_eNgVRqvHtD0zTZsEc6-VV-JvLexhqUzORcxaOzi6-AYWXvTBHm4bjyPjs7Vd8pZGH6SRpkNtoIAiw4", "auth": "BTBZMqHH6r4Tts7J_aSIgg"]]
    init() { g.address = { "x.example.com" }; let sent = sent; g.onPush = { j, _ in sent.add(j); return true }; g.collection = { ("m1", [["id": "7", "title": "Koi"]]) }; g.picture = { $0 == "7" ? Data([1, 2, 3]) : nil } }
    func join() async {
        g.expectPhone(true)
        async let r = g.hear(["do": "join", "code": .string(g.pairing!.code), "key": .string(key), "name": "iPhone", "public": .string(face.publicKey.derRepresentation.web), "push": spot])
        #expect(await answer(g, .yes) == "iPhone wants to answer for you | See your collection, and say yes with Face ID | Only allow this for the phone in your hand."); #expect(await r["yes"] == true)
    }
    func yes(_ word: String, type: String = "webauthn.get", site: String = "https://x.example.com", host: String = "x.example.com", flags: UInt8 = 5, by: P256.Signing.PrivateKey? = nil) throws -> JSON {
        let client = JSON.object(["type": .string(type), "challenge": .string(word), "origin": .string(site), "crossOrigin": false]).line, auth = Data(SHA256.hash(data: Data(host.utf8))) + [flags, 0, 0, 0, 0]
        let sign = try (by ?? face).signature(for: auth + Data(SHA256.hash(data: client))).derRepresentation
        return ["do": "answer", "key": .string(key), "id": .string(word), "yes": true, "client": .string(client.web), "auth": .string(auth.web), "sign": .string(sign.web)]
    }
    func change(_ m: JSON, _ k: String, _ v: JSON) -> JSON { guard case .object(var o) = m else { return m }; o[k] = v; return .object(o) }
    func waits() async -> Ask { for _ in 0..<300 { if let a = g.asks.first { return a }; try? await Task.sleep(for: .milliseconds(10)) }; fatalError("nobody asked") }

    @Test func sealedAsTheStandardSays() throws {      // the example in RFC 8291
        let p = Push.Place(spot)!, mine = try P256.KeyAgreement.PrivateKey(rawRepresentation: Data(web: "yfWPiYE-n46HLnH0KqZOF1fJJU3MYrct3AELtAQ-oRw")!)
        #expect(try Push.seal(Data("When I grow up, I want to be a watermelon".utf8), for: p, with: mine, salt: Data(web: "DGv6ra1nlYgDCS1FRnbzlw")!).web == "DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmYWAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexSgSxsj_Qulcy4a-fN")
    }
    @Test func onlyRealPlaces() {
        for u in ["https://evil.com/x", "http://web.push.apple.com/x", "https://web.push.apple.com.evil.com/x", "https://evilpush.apple.com/x", "https://a@web.push.apple.com/x", "https://web.push.apple.com:444/x", "https://127.0.0.1/x", "file:///x"] { #expect(!Push.isKnown(u), "\(u)") }
        for u in ["https://web.push.apple.com/x", "https://fcm.googleapis.com/fcm/send/x"] { #expect(Push.isKnown(u), "\(u)") }
    }
    @Test func joiningNeedsTheCodeAndAFinger() async throws {
        #expect(await g.hear(["do": "hello", "code": "123456"])["no"] != .null)
        g.expectPhone(true); let code = g.pairing!.code, wrong = code == "111111" ? "222222" : "111111"
        #expect(await g.hear(["do": "hello", "code": .string(code)])["challenge"].string?.count == 43)
        async let no = g.hear(["do": "join", "code": .string(code), "key": .string(key), "public": .string(face.publicKey.derRepresentation.web), "push": spot])
        _ = await answer(g, .no); #expect(await no["yes"] == .null); #expect(g.phones.isEmpty)
        for _ in 0..<5 { #expect(await g.hear(["do": "hello", "code": .string(wrong)])["no"] != .null) }
        #expect(g.pairing == nil); #expect(await g.hear(["do": "hello", "code": .string(code)])["challenge"] == .null)      // five wrong tries end it
        await join(); #expect(g.phones.count == 1); #expect(g.pairing == nil); #expect(Guests(folder: g.folder).phones == g.phones)
        g.remove(g.phones[0]); #expect(await g.hear(["do": "list", "key": .string(key)]) == ["out": true])
    }
    @Test func onlyTheOwnersPhoneSeesTheCollection() async throws {
        await join(); let mine = JSON.string(key)
        let l = await g.hear(["do": "list", "key": mine]); #expect(l["posts"].array.first?["title"] == "Koi"); #expect(await g.hear(["do": "list", "key": mine, "mark": "m1"])["posts"] == .null, "nothing is sent twice")
        #expect(await g.hear(["do": "picture", "key": mine, "id": "7"])["picture"].string == "data:image/jpeg;base64,AQID"); #expect(await g.hear(["do": "picture", "key": mine, "id": "../7"]) == [:])
        for k in ["", "x", key + "x"] { for d in ["list", "picture", "answer", "push"] { #expect(await g.hear(["do": .string(d), "key": .string(k), "id": "7"]) == ["out": true]) } }
        #expect(await g.hear(["do": "remove", "key": mine]) == ["out": true])
    }
    @Test func aYesCannotBeFaked() async throws {
        await join(); async let work: Void = g.admit("Ada", codex)
        let a = await waits(), good = try yes(a.id); #expect(await g.hear(["do": "list", "key": .string(key)])["asks"].array[0]["title"].string == a.title)
        let fakes: [(String, JSON)] = [("no signature", ["do": "answer", "key": .string(key), "id": .string(a.id), "yes": true]), ("somebody else's key", try yes(a.id, by: .init())), ("nobody's face", try yes(a.id, flags: 1)), ("nobody there", try yes(a.id, flags: 4)),
            ("another site", try yes(a.id, site: "https://evil.com")), ("another site's key", try yes(a.id, host: "evil.com")), ("a new key instead of a yes", try yes(a.id, type: "webauthn.create")), ("an old yes", change(try yes(Ask.word()), "id", .string(a.id))),
            ("a changed message", change(good, "auth", .string(Data(repeating: 7, count: 37).web))), ("a phone that isn't here", change(good, "key", .string("x"))), ("rubbish", change(good, "client", "%%%"))]
        for (what, m) in fakes { let r = await g.hear(m); #expect(r["ok"] == .null, "\(what)"); #expect(a.answer == nil, "\(what)") }
        #expect(await g.hear(good) == ["ok": true]); try await work; #expect(g.agents.map(\.name) == ["Ada"]); #expect(await g.hear(good)["late"] == true)      // the same yes can't be used again
    }
    @Test func someThingsStayAtTheMac() async throws {
        await join(); async let b = g.ask("ChatGPT", title: "connect from the internet", quote: "47", note: "", here: true)
        let c = await waits(); #expect(await g.hear(try yes(c.id))["ok"] == .null); #expect(c.answer == nil); g.answer(c, .no); _ = await b
        async let s = g.sure("add your iPhone", "", ""); let own = await waits(); #expect(await g.hear(["do": "list", "key": .string(key)])["asks"] == .array([]), "what the owner does himself isn't shown on a phone")
        #expect(await g.hear(try yes(own.id))["ok"] == .null); #expect(await g.hear(["do": "answer", "key": .string(key), "id": .string(own.id), "yes": false])["ok"] == .null); g.answer(own, .no); #expect(await !s)
    }
    @Test func itBuzzesOnceForSeveral() async throws {
        await join(); for _ in 0..<100 where sent.list.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(sent.list.first?["notification"]["title"] == "You're set"); sent.clear()
        async let one = g.ask("Ada", title: "come in", quote: "", note: ""); let first = await waits(); try await Task.sleep(for: .seconds(1.5)); #expect(sent.list.isEmpty)      // the owner is here
        g.away = true; async let two = g.ask("Bo", title: "come in", quote: "", note: "")
        for _ in 0..<200 where sent.list.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(sent.list.count == 1); #expect(sent.list.first?["notification"]["title"] == "2 agents need your OK"); #expect(sent.list.first?["notification"]["body"] == "Ada and Bo"); #expect(sent.list.first?["notification"]["navigate"] == "https://x.example.com/phone")
        #expect(first.until == nil); for a in g.asks { g.answer(a, .no) }; _ = await (one, two)
    }
}

@Suite struct DoorTests {
    /// The real helper on one side, the real door on the other.
    @Test func anAgentKnocksReadsAndSurvivesARestart() async throws {
        let f = place(), g = await Guests(folder: f), shelf = Shelf(place()); var c = Card(id: "42", words: "the water, not the fish", from: "Mac"); c.state = .ready; c.title = "Koi pond"; try shelf.save(c)
        let saved = Notes(), door = Door(guests: g, version: "9", cards: { Shelf.Index(shelf.all()) }, save: { n in saved.add(.string(n.from + ": " + n.ids.joined())); return (1, 0) }); try door.open()
        #expect(try FileManager.default.attributesOfItem(atPath: f + "/door")[.posixPermissions] as? Int == 0o600)
        let pipe = Pipe(), w = Connect.Wire(name: "Ada", folder: f, out: pipe.fileHandleForWriting.fileDescriptor, opener: {}); Thread.detachNewThread { w.listen() }
        let got = Notes(), end = pipe.fileHandleForReading.fileDescriptor; Thread.detachNewThread { Connect.lines(from: end) { if let j = JSON.parse($0) { got.add(j) } } }
        @Sendable func ask(_ id: Int, _ m: String, _ p: JSON = [:]) async -> JSON { w.send(JSON.object(["jsonrpc": "2.0", "id": .number(Double(id)), "method": .string(m), "params": p]).line + [10]); for _ in 0..<500 { if let j = got.list.first(where: { $0["id"].int == id }) { return j }; try? await Task.sleep(for: .milliseconds(10)) }; return .null }
        #expect(await ask(1, "initialize", ["protocolVersion": "2025-06-18"])["result"]["serverInfo"]["name"] == "XBridge"); #expect(await ask(2, "tools/list")["result"]["tools"].array.count == 3)
        async let r = ask(3, "tools/call", ["name": "find", "arguments": ["words": "koi"]]); #expect(await answer(g, .yes).hasPrefix("Ada wants to come in")); #expect(await r["result"]["content"].array.first?["text"].string?.contains("The owner said: the water, not the fish") == true)
        _ = await ask(4, "tools/call", ["name": "save", "arguments": ["posts": ["https://x.com/a/status/777"]]]); #expect(saved.list == ["Ada: 777"])
        #expect(await ask(5, "tools/call", ["name": "delete", "arguments": [:]])["result"]["isError"] == true); #expect(await ask(6, "nonsense")["error"] != .null)
    }
    @Test func webAgentsSayWhoTheyAre() { for t in Agents.outside { #expect(t["inputSchema"]["required"].strings.contains("agent")) }; for t in Agents.tools { #expect(t["inputSchema"]["properties"]["agent"] == .null) } }
    @Test func companyNames() { #expect(Identity.company("Developer ID Application: OpenAI, L.L.C. (2DC432GLL2)") == "OpenAI"); #expect(Identity.company("Developer ID Application: Anthropic PBC (Q6L2SF6YDW)") == "Anthropic") }
    @Test func requestsHideNothing() { #expect(Hidden.line("Ada\u{202E}\u{200B}\nKepler\u{0007}") == "Ada Kepler"); #expect(Hidden.line(String(repeating: "x", count: 50), 10).count == 10) }
}

/// The owner's key: only this Mac opens it, and the login keychain is never asked.
@Suite struct VaultTests {
    @Test(.enabled(if: SecureEnclave.isAvailable)) func onlyThisMacOpensIt() throws {
        let f = place(), v = Vault(folder: f); #expect(v.read("google") == nil); #expect(v.write("google", "  AIza-pretend \n")); #expect(v.read("google") == "AIza-pretend"); #expect(Vault(folder: f).read("google") == "AIza-pretend", "also after a restart")
        let d = try Data(contentsOf: URL(fileURLWithPath: f + "/google.sealed")); #expect(d.range(of: Data("AIza".utf8)) == nil); #expect(try FileManager.default.attributesOfItem(atPath: f + "/google.sealed")[.posixPermissions] as? Int == 0o600)
        try d.write(to: URL(fileURLWithPath: f + "/other.sealed")); #expect(v.read("other") == nil, "a file under another name doesn't open")
        let g = place(); #expect(Vault(folder: g).write("google", "x")); try d.write(to: URL(fileURLWithPath: g + "/google.sealed")); #expect(Vault(folder: g).read("google") == nil, "a copied file is useless with another chip key")
        #expect(v.write("google", "")); #expect(!FileManager.default.fileExists(atPath: f + "/google.sealed"))
    }
    @Test func nothingTouchesTheKeychain() throws {
        let src = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")
        for case let f as URL in try #require(FileManager.default.enumerator(at: src, includingPropertiesForKeys: nil)) where f.pathExtension == "swift" { #expect(try !String(contentsOf: f, encoding: .utf8).contains("SecItem"), "\(f.lastPathComponent)") }
    }
}

@Suite struct HomeTests {
    @Test func whatToDoWithADownload() {
        #expect(Home.isRight("/Applications/XBridge.app")); #expect(!Home.isRight(NSHomeDirectory() + "/Downloads/XBridge.app")); #expect(Home.isRight("/tmp/xctest"))
        #expect(Home.step(installed: nil, mine: "1.0.0") == .move); #expect(Home.step(installed: "0.1.0", mine: "1.0.0") == .replace("0.1.0")); #expect(Home.step(installed: "1.10.0", mine: "1.9.0") == .open("1.10.0")); #expect(Home.step(installed: "1.0.0", mine: "1.0.0") == .open("1.0.0"))
    }
    @Test func aFailedMoveLeavesTheOldOne() throws {
        let d = place(), a = d + "/New.app", b = d + "/Apps/XBridge.app"; for p in [a, b] { try FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true); try Data(p.utf8).write(to: URL(fileURLWithPath: p + "/x")) }
        #expect(throws: (any Error).self) { try Home.put(a, at: b, old: { _ in throw Trouble("full") }) }; #expect(try String(contentsOfFile: b + "/x", encoding: .utf8) == b)
        try Home.put(a, at: b, old: { try FileManager.default.removeItem(at: $0) }); #expect(try String(contentsOfFile: b + "/x", encoding: .utf8) == a)
    }
    @Test func otherAppsSettingsStayWhole() throws {
        let old = "model = \"x\"\n\n[mcp_servers.macbridge]\ncommand = \"/a\"\n\n[mcp_servers.xbridge]\ncommand = \"/old\"\nargs = [\"connect\", \"Bo\"]\n\n[other]\nk = 1\n", new = try Connector.toml(old, "A\"da", "/Applications/XBridge.app/x")
        #expect(new.contains("[mcp_servers.macbridge]\ncommand = \"/a\"")); #expect(new.contains("[other]\nk = 1")); #expect(!new.contains("/old")); #expect(new.contains("args = [\"connect\", \"A\\\"da\"]"))
        let j = JSON.parse(Data(try Connector.json(#"{"mcpServers":{"macbridge":{"command":"a"}},"theme":"dark"}"#, "Ada", "/x").utf8))!; #expect(j["theme"] == "dark"); #expect(j["mcpServers"]["macbridge"]["command"] == "a"); #expect(j["mcpServers"]["xbridge"]["args"].strings == ["connect", "Ada"])
        #expect(throws: Trouble.self) { try Connector.json("{broken", "Ada", "/x") }
        let home = place(), kept = place(), c = Connector.all.first { $0.name == "Claude" }!, p = c.path(home); try FileManager.default.createDirectory(atPath: (p as NSString).deletingLastPathComponent, withIntermediateDirectories: true); try Data(#"{"a":1}"#.utf8).write(to: URL(fileURLWithPath: p))
        try c.connect("Ada", kept: kept, program: "/x", home: home); #expect(c.agent(home: home) == "Ada"); #expect(try FileManager.default.contentsOfDirectory(atPath: kept).count == 1)
    }
}

@Suite struct TogetherTests {
    private func card(_ id: String, _ links: [String], day: Double, quotes: Post? = nil, words: String = "", repos: Int = 0) -> Card {
        var c = Card(id: id, words: words, from: "Mac"); c.state = .ready; c.title = "Post \(id)"
        c.post = Post(id: id, url: "https://x.com/a/status/\(id)", handle: "a\(id)", name: "A", date: Date(timeIntervalSince1970: day * 86_400), text: "", links: links + (0..<repos).map { "https://github.com/o/r\($0)" }, quoted: quotes.map { [$0] } ?? []); return c
    }
    @Test func theSameProjectIsOneCardWithTheOriginalFirst() {
        let l = [card("3", ["https://github.com/NVIDIA/NOCA/tree/main"], day: 3, words: "for the bridge"), card("1", ["https://github.com/nvidia/noca"], day: 1), card("2", ["https://example.com/other"], day: 2)], i = Shelf.Index(l)
        #expect(i.find("", together: true).map(\.id) == ["1", "2"]); #expect(i.others(l[1]).map(\.id) == ["3"]); #expect(i.pile(l[1]) == .keep, "one of them is kept, so the group is"); #expect(i.find("bridge", together: true).map(\.id) == ["1"])
        #expect(l[1].page(with: i.others(l[1])).contains("The owner said: for the bridge"))
    }
    @Test func quotesBelongTogether() { let a = card("1", [], day: 1), b = card("2", [], day: 2, quotes: a.post), c = card("3", [], day: 3, quotes: a.post); #expect(Together([c, b, a]).all["1"] == ["1", "2", "3"]); #expect(Together([c, b]).all.count == 1, "also when the quoted one isn't saved") }
    @Test func bigSitesAndLongListsDontCount() {
        #expect(Together([card("1", ["https://x.com/theo", "https://linkedin.com/in/a", "https://youtube.com/@a", "https://github.com"], day: 1), card("2", ["https://x.com/theo", "https://linkedin.com/in/a", "https://youtube.com/@a", "https://github.com"], day: 2)]).all.isEmpty)
        #expect(Together([card("1", [], day: 1, repos: 9), card("2", ["https://github.com/o/r3"], day: 2)]).all.isEmpty, "a list of nine tools isn't about one of them")
        #expect(Together([card("1", ["https://youtube.com/watch?v=a"], day: 1), card("2", ["https://www.youtube.com/watch?v=a"], day: 2), card("3", ["https://youtube.com/watch?v=b"], day: 3)]).all["1"] == ["1", "2"])
    }
}

/// An agent says what it needs, and gets the tool with its link.
@Suite struct ToolTests {
    private func card(_ id: String, _ title: String, _ links: [String], _ repos: [Repo]) -> Card { var c = Card(id: id, words: "", from: "Mac"); c.state = .ready; c.title = title; c.repos = repos; c.post = Post(id: id, url: "https://x.com/a/status/\(id)", handle: "a", name: "A", date: .now, text: "Three tools", links: links); return c }
    @Test func aNeedFindsTheTool() async throws {
        let shake = Repo(name: "EatTheFuture/camera_shakify", exists: true, about: nil, stars: 1309, licence: "its own", updated: nil, archived: false), gear = Repo(name: "meadiode/cq_gears", exists: true, about: "Involute gears for CadQuery", stars: 300, licence: "MIT", updated: nil, archived: false), gone = Repo(name: "a/camera", exists: false)
        let i = Shelf.Index([card("1", "Animation tools", ["https://freegameui.net/"], [shake, gone]), card("2", "Machines", [], [gear])])
        func find(_ w: String) async throws -> String { try await Agents.call("find", ["words": .string(w)], "Ada", cards: { i }, save: { _ in (0, 0) }) }
        let a = try await find("camera shake cinematic"); #expect(a.hasPrefix("1 found. None has all of your words")); #expect(a.contains("Project: https://github.com/EatTheFuture/camera_shakify (EatTheFuture/camera_shakify, 1,309 stars")); #expect(!a.contains("a/camera"))
        #expect(try await find("the gears").contains("Project: https://github.com/meadiode/cq_gears")); #expect(try await find("game UI kit").contains("Site: https://freegameui.net/")); #expect(try await find("banana").hasPrefix("Nothing saved")); #expect(try await !find("").contains("Project:"), "a plain list stays short")
    }
    @Test func everyLinkedProjectCounts() { let l = (0..<20).map { "https://github.com/o/r\($0)" } + ["https://github.com/O/R3/tree/main", "https://example.com"]; #expect(Projects.linked([card("1", "", l, []).post!]).count == 20); #expect(Card.isUnsure("12 more linked projects weren't checked")); #expect(!Card.isUnsure("This is a long list: 3 more projects are in the post itself")) }
}

@Suite struct EarTests {
    @Test func linesWithTheirTimes() {
        #expect(Ears.lines([(0, "Hello there."), (4, "This is a shader."), (31, "And this is water.")]) == "[0:00] Hello there. This is a shader.\n[0:31] And this is water."); #expect(Ears.lines([(0, "Oh"), (9, " ")]) == nil, "music isn't words"); #expect(Ears.clock(3725) == "62:05")
    }
    /// A Mac voice reads a sentence, and XBridge has to write it down.
    @Test(.enabled(if: SpeechTranscriber.isAvailable && ProcessInfo.processInfo.environment["CI"] == nil)) func aVoiceBecomesWords() async throws {
        let f = place() + "/v.m4a", say = Process(); say.executableURL = URL(fileURLWithPath: "/usr/bin/say"); say.arguments = ["-o", f, "--data-format=aac", "Bend the light twice. Once going into the water, and once coming back out."]; try say.run(); say.waitUntilExit()
        let film = try Data(contentsOf: URL(fileURLWithPath: f)), v = Video(still: nil, seconds: 6, sizes: [.init(url: "https://localhost/v.mp4", bitrate: 0, height: 0)])
        let h = try await Ears.listen(to: v, language: "en", net: Net { _ in (film, 200) }); #expect(h.said?.lowercased().contains("going into the water") == true, "\(h.said ?? "nothing")")
    }
}

/// How long the things take that happen all the time, with a library of 400 posts.
@Suite(.serialized) struct SpeedTests {
    @MainActor @Test func aBigLibraryStaysQuick() async throws {
        let root = place(), shelf = Shelf(root), text = String(repeating: "a shader for water with real refraction and foam ", count: 60)
        for i in 0..<400 { var c = Card(id: String(2_130_000_000 + i), words: i % 5 == 0 ? "gorgeous" : "", from: "Mac", saved: Date(timeIntervalSince1970: Double(i))); c.state = .ready; c.title = "Post \(i)"; c.post = Post(id: c.id, url: "", handle: "h\(i)", name: "", date: .now, text: text + "\(i)", links: ["https://github.com/a/r\(i)"], photos: []); try shelf.save(c); shelf.savePicture(Data([1]), "picture.jpg", c) }
        var s = Settings(); s.folder = root; let l = Library(settings: s, net: Net { _ in (Data(), 404) }, saves: false, listener: { _, _, _ in .init(said: nil, shows: nil, sheet: nil) }), clock = ContinuousClock()
        let open = clock.measure { l.reload() }, first = clock.measure { _ = l.index }, typing = clock.measure { for w in ["w", "wa", "wat", "wate", "water"] { _ = l.index.find(w, together: true) } } / 5, pictures = clock.measure { for _ in 0..<10 { for c in l.cards { _ = l.picture(c) } } } / 10
        print("SPEED 400 posts: open \(open), get ready to search \(first), one letter of a search \(typing), all pictures \(pictures)")
        #expect(l.cards.count == 400); #expect(typing < .milliseconds(40)); #expect(pictures < .milliseconds(8))
    }
}
