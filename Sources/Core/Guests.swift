import Foundation
import Observation

/// Who made the app that an agent speaks through, taken from its digital signature.
public struct Maker: Codable, Sendable, Equatable {
    public var name: String      // "OpenAI"
    public var app: String       // "Codex"
    public var mark: String      // the maker's signing id, or a fingerprint of the file when it isn't signed
    public var signed: Bool
    public init(name: String, app: String, mark: String, signed: Bool) { self.name = name; self.app = app; self.mark = mark; self.signed = signed }
    static let web = "web:"
    public var isWeb: Bool { mark.hasPrefix(Maker.web) }
    public var words: String { isWeb ? "\(app), over the internet" : signed ? "\(app), made by \(name)" : app }
}

/// An agent the owner let in.
public struct Agent: Codable, Sendable, Identifiable, Equatable {
    public var name: String, makers: [Maker], since = Date.now, seen: Date? = nil, used = 0
    public var id: String { name.lowercased() }
}

/// An app in the cloud that the owner let in, such as ChatGPT. Every agent that speaks through it is still approved by name.
public struct Link: Codable, Sendable, Equatable, Identifiable {
    public var id: String, app: String, host: String, made: Date
    public init(id: String = UUID().uuidString, app: String, host: String, made: Date = .now) { self.id = id; self.app = app; self.host = host; self.made = made }
    var maker: Maker { Maker(name: host, app: app, mark: Maker.web + id, signed: true) }
}

/// Something that waits for the owner's finger, or his face on the iPhone.
@MainActor @Observable public final class Ask: Identifiable {
    public enum Answer: Sendable, Equatable { case yes, no, late }
    /// A fresh random word. A phone signs it, so a yes fits this one request and no other.
    public nonisolated let id = Ask.word()
    public let agent: String, title: String, quote: String, note: String, made = Date.now
    /// Only for the owner at this Mac, never from a phone.
    public let here: Bool
    /// True when the owner started this himself, in Setup.
    public let own: Bool
    nonisolated static func word() -> String { Data((0..<32).map { _ in UInt8.random(in: 0...255) }).web }
    /// No answer by then counts as a no. Nil while the owner is away: then it waits.
    public internal(set) var until: Date?
    public internal(set) var answer: Answer?
    @ObservationIgnored var waiting: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored var buzzed = false
    init(agent: String, title: String, quote: String, note: String, here: Bool, own: Bool, until: Date?) { self.agent = agent; self.title = title; self.quote = quote; self.note = note; self.here = here; self.own = own; self.until = until }
    public var sentence: String { own ? title.prefix(1).uppercased() + title.dropFirst() : "\(agent) wants to \(title)" }
}

/// Agents, web connections and phones. New ones need the owner's finger, taking one away doesn't.
@MainActor @Observable public final class Guests {
    struct Saved: Codable { var agents: [Agent], links: [Link], phones: [Phone] }
    public private(set) var agents: [Agent] = []
    public private(set) var links: [Link] = []
    public internal(set) var phones: [Phone] = []
    public private(set) var asks: [Ask] = []
    /// Set when the list can't be read. Then nobody new or old gets in, rather than everybody.
    public private(set) var trouble: String?
    /// Whether the address answers, whether it knows about agents and phones yet, and until when somebody new may ask.
    public enum Line: Sendable { case off, trying, on }
    public private(set) var line = Line.off
    public private(set) var upToDate = true
    public private(set) var expecting: Date?
    public internal(set) var pairing: Pairing?
    /// Set by the app from the keyboard, trackpad and screen lock.
    public var away = false { didSet { if away != oldValue, away { for a in asks where a.until != nil && !a.own { a.until = nil; buzz(a) } } } }

    @ObservationIgnored public var address: () -> String? = { nil }
    @ObservationIgnored public var onAsk: (Ask) -> Void = { _ in }
    @ObservationIgnored public var onOutside: (_ again: Bool) -> Void = { _ in }
    @ObservationIgnored public var lastTouch: () -> Date = { .distantPast }
    /// What a phone may see: the newest posts, and one picture at a time.
    @ObservationIgnored public var collection: () async -> (mark: String, posts: JSON) = { ("", []) }
    @ObservationIgnored public var picture: (String) async -> Data? = { _ in nil }
    @ObservationIgnored var toBuzz: [Ask] = []
    @ObservationIgnored var lastBuzz = Date.distantPast
    /// Tests catch notifications here instead of sending them. False means the phone can't be reached there any more.
    @ObservationIgnored var onPush: ((JSON, Push.Place) async -> Bool)?
    @ObservationIgnored private var joining: [String: Task<Bool, Never>] = [:]
    public nonisolated let folder: String

    public init(folder: String = Settings.home) {
        self.folder = folder
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let d = FileManager.default.contents(atPath: folder + "/guests.json") else { return }
        if let s = try? JSONDecoder().decode(Saved.self, from: d) { agents = s.agents; links = s.links; phones = s.phones } else { trouble = "The list of agents can't be read, so nobody gets in. It's guests.json in XBridge's own folder." }
    }
    func save() {
        guard trouble == nil else { return }
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let d = try? e.encode(Saved(agents: agents, links: links, phones: phones)) else { return }
        FileManager.default.createFile(atPath: folder + "/guests.new", contents: d, attributes: [.posixPermissions: 0o600]); rename(folder + "/guests.new", folder + "/guests.json")
    }

    // MARK: Agents

    /// Runs before every call. Throws unless this agent, from this app, was let in. It waits for the owner, but not longer than AI apps do.
    func admit(_ name: String, _ maker: Maker, patience: Double = 45) async throws {
        if let trouble { throw Trouble(trouble) }
        if let i = known(name, maker) { agents[i].used += 1; if agents[i].seen.map({ $0.timeIntervalSinceNow < -60 }) ?? true { agents[i].seen = .now; save() }; return }
        let key = "\(name.lowercased())|\(maker.mark)"
        let t = joining[key] ?? Task { await self.join(name, maker) }; joining[key] = t
        guard let yes = await within(patience, t) else { throw Trouble("\(away ? "The owner is away from the Mac and has been asked on the phone, if there is one" : "The owner hasn't answered yet"). Try the same thing again in a minute.") }
        joining[key] = nil
        if !yes { throw Trouble("The owner didn't let you in. Nothing was read or saved. Don't try another way round.") }
    }
    private func known(_ name: String, _ maker: Maker) -> Int? { agents.firstIndex { $0.id == name.lowercased() && $0.makers.contains { $0.mark == maker.mark } } }
    private func join(_ name: String, _ maker: Maker) async -> Bool {
        let from = maker.isWeb ? "From \(maker.app), over the internet" : maker.mark.hasPrefix("apple:") ? "From a script on this Mac, not an app" : maker.signed ? "From \(maker.app), made by \(maker.name)" : "From \(maker.app), which isn't signed, so its maker is unknown"
        guard await ask(name, title: "come in", quote: from, note: "It can find, read and save posts. Nothing else.") == .yes, trouble == nil else { return false }
        if maker.isWeb, !links.contains(where: { $0.maker.mark == maker.mark }) { return false }      // taken away while it waited
        if let i = agents.firstIndex(where: { $0.id == name.lowercased() }) { if known(name, maker) == nil { agents[i].makers.append(maker) } } else { agents.append(Agent(name: name, makers: [maker])) }
        save(); return true
    }
    public func remove(_ a: Agent) { agents.removeAll { $0.id == a.id }; save() }

    // MARK: The internet

    func reach(_ l: Line, upToDate new: Bool? = nil) { if line != l { line = l }; if let new, upToDate != new { upToDate = new } }
    /// Lets apps in the cloud ask to connect for a while. Outside that time nobody's request gets through.
    public func expect(_ minutes: Double) { expecting = minutes > 0 ? .now.addingTimeInterval(minutes * 60) : nil; onOutside(false) }
    func join(_ app: String, _ host: String, number: String) async -> Link? {
        guard trouble == nil, let until = expecting, until > .now, !app.isEmpty else { return nil }
        guard await ask(app, title: "connect from the internet", quote: number, note: "The page you have open must show the same number. It goes to \(host).", here: true) == .yes else { return nil }
        let l = Link(app: app, host: host); links.append(l); expecting = nil; save(); onOutside(false); return l
    }
    public func remove(_ l: Link) {
        links.removeAll { $0.id == l.id }; let mark = l.maker.mark
        for i in agents.indices { agents[i].makers.removeAll { $0.mark == mark } }
        agents.removeAll { $0.makers.isEmpty }; save(); onOutside(false)
    }

    // MARK: Asking

    /// Puts a request in front of the owner and waits for the answer.
    public func ask(_ agent: String, title: String, quote: String, note: String, here: Bool = false, own: Bool = false) async -> Ask.Answer {
        let a = Ask(agent: agent, title: title, quote: quote, note: note, here: here, own: own, until: away && !own ? nil : .now.addingTimeInterval(120))
        asks.append(a); onAsk(a); if away { buzz(a) }
        Task { await self.watch(a) }
        if a.answer == nil { await withCheckedContinuation { a.waiting.append($0) } }
        return a.answer ?? .late
    }
    /// For things the owner does in Setup that open XBridge wider.
    public func sure(_ title: String, _ quote: String, _ note: String) async -> Bool { await ask("XBridge", title: title, quote: quote, note: note, here: true, own: true) == .yes }
    private func watch(_ a: Ask) async {
        while a.answer == nil {
            try? await Task.sleep(for: .seconds(1))
            // Nobody at the Mac answered, so the phone gets a try, and more time. Sooner when nobody has touched the Mac since.
            if a.until != nil, !a.buzzed, a.made < .now.addingTimeInterval(lastTouch() > a.made.addingTimeInterval(1) ? -30 : -8) { buzz(a); if a.buzzed { a.until = a.made.addingTimeInterval(300) } }
            if let u = a.until, u < .now { answer(a, .late) }
        }
    }
    /// A yes comes from the app after Touch ID, or from a phone whose signature was checked.
    public func answer(_ a: Ask, _ say: Ask.Answer) { guard a.answer == nil else { return }; a.answer = say; asks.removeAll { $0.id == a.id }; a.waiting.forEach { $0.resume() }; a.waiting = [] }
}

private final class Once: @unchecked Sendable { private let l = NSLock(); private var used = false; func first() -> Bool { l.withLock { defer { used = true }; return !used } } }
/// The task's result, or nil if it takes longer than `seconds`. The task carries on either way.
func within<T: Sendable>(_ seconds: Double, _ task: Task<T, Never>) async -> T? {
    let once = Once()
    return await withCheckedContinuation { c in
        Task { let v = await task.value; if once.first() { c.resume(returning: v) } }
        Task { try? await Task.sleep(for: .seconds(seconds)); if once.first() { c.resume(returning: nil) } }
    }
}

// MARK: Made-up agents for `XBridge demo`. They only work in a throwaway folder.
extension Guests {
    private var isDemo: Bool { folder.contains("/XBridge-demo-") }
    public func pretend() {
        guard isDemo else { return }
        let l = [Link(app: "ChatGPT", host: "chatgpt.com", made: .now.addingTimeInterval(-86_400 * 6)), Link(app: "Grok", host: "grok.com", made: .now.addingTimeInterval(-86_400 * 2))]
        links = l; line = .on; phones = [Phone(id: "demo", name: "iPhone", made: .now.addingTimeInterval(-86_400 * 3), passkey: Data(), place: nil)]
        agents = [Agent(name: "Kepler", makers: [l[0].maker], seen: .now.addingTimeInterval(-240), used: 41), Agent(name: "Juno", makers: [Maker(name: "Anthropic", app: "Claude", mark: "a", signed: true)], seen: .now.addingTimeInterval(-3700), used: 18), Agent(name: "Otto", makers: [l[1].maker], seen: .now.addingTimeInterval(-90_000), used: 7)]
    }
    public func pretendAsk() { if isDemo { Task { _ = await ask("Ada", title: "come in", quote: "From ChatGPT, over the internet", note: "It can find, read and save posts. Nothing else.") } } }
    public func pretendPairing() { if isDemo { pairing = Pairing(code: "204816", until: .now.addingTimeInterval(600)) } }
}
