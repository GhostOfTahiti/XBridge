import Foundation

/// The line to the owner's own web address: saves from the iPhone, his phone app, and agents that don't live on this Mac.
/// The Mac calls out and waits on the line, so nothing here listens to the internet. The address (`relay/worker.js`) only
/// passes messages on, and XBridge checks everything itself.
public actor Outside {
    private let door: Door, guests: Guests, take: @Sendable (Note) async -> String, session: URLSession
    private var line: URLSessionWebSocketTask?, nap: Task<Void, Never>?, heard = Date.now, pause = 1.0, address: String?, word: String?
    public init(door: Door, take: @escaping @Sendable (Note) async -> String) {
        self.door = door; guests = door.guests; self.take = take
        let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 20; session = URLSession(configuration: c)
    }
    /// `word` is the secret word in the iPhone's shortcut. The address only ever learns its fingerprint.
    public func use(_ address: String?, word: String?) { self.address = address; self.word = word; again() }
    /// After the Mac wakes up, or when the address changes.
    public func again() { pause = 1; line?.cancel(); nap?.cancel() }
    public func run() async {
        while !Task.isCancelled {
            if let address { await guests.reach(.trying); await call(address) }
            await guests.reach(address == nil ? .off : .trying)
            let p = address == nil ? 3600 : pause; pause = min(pause * 2, 30)
            nap = Task { try? await Task.sleep(for: .seconds(p)) }; await nap?.value
        }
    }
    private func call(_ address: String) async {
        guard let url = URL(string: "\(address.hasPrefix("localhost:") ? "ws" : "wss")://\(address)/mac") else { return }
        let l = session.webSocketTask(with: url); l.maximumMessageSize = 4 << 20; line = l; heard = .now; l.resume()
        // A line can go dead without a word, so XBridge says something every 25 seconds and expects an answer.
        let pulse = Task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(25)); if heard.timeIntervalSinceNow < -60 { l.cancel() } else { try? await l.send(.string("ping")) } } }
        defer { pulse.cancel(); l.cancel(); line = nil }
        while let m = try? await l.receive() {
            heard = .now
            guard case .string(let s) = m, let j = JSON.parse(Data(s.utf8)) else { continue }
            switch j["t"].string {
            case "prove":
                guard let nonce = j["nonce"].string, let sign = Proof.sign("xbridge|\(address)|\(nonce)", guests.folder) else { return }
                await send(["t": "mac", "sign": .string(sign), "phone": .string(word.map(Phone.mark) ?? "")])
            case "welcome":
                pause = 1; await guests.reach(.on, upToDate: j["agents"].bool == true)
                await send(["t": "menu", "version": .string(door.version), "guide": .string(Agents.guide + " Put your own name in `agent` each time."), "tools": .array(Agents.outside)]); await sync()
            case "save": Task { await self.save(j) }
            case "join", "call", "phone": Task { await self.answer(j) }
            default: break
            }
        }
    }
    private func send(_ j: JSON) async { try? await line?.send(.string(String(decoding: j.line, as: UTF8.self))) }

    /// Tells the address who's still allowed, and until when somebody new or a new phone may ask.
    public func sync() async {
        await send(["t": "links", "links": .array(await guests.links.map { .string($0.id) })])
        await send(["t": "phones", "known": .array(await guests.phones.map { .string($0.id) }), "until": .number((await guests.pairing?.until.timeIntervalSince1970 ?? 0).rounded() * 1000)])
        await send(["t": "open", "until": .number((await guests.expecting?.timeIntervalSince1970 ?? 0).rounded() * 1000)])
    }
    private func save(_ j: JSON) async {
        let ids = Links.posts(in: j["link"].string ?? "")
        let said = ids.isEmpty ? "That wasn't a post from X, so nothing was saved." : await take(Note(ids: Array(ids.prefix(20)), words: String((j["words"].string ?? "").prefix(2000)), from: "iPhone", date: Date(timeIntervalSince1970: Double(j["at"].int ?? Int(Date.now.timeIntervalSince1970 * 1000)) / 1000)))
        await send(["t": "got", "id": j["id"], "say": .string(said)])      // only now does the address forget it
    }
    private func answer(_ j: JSON) async {
        var out: [String: JSON] = ["t": "answer", "id": j["id"]]
        switch j["t"].string {
        case "join": let l = await guests.join(Hidden.line(j["app"].string ?? "", 40), Hidden.line(j["host"].string ?? "", 60), number: Hidden.line(j["number"].string ?? "", 4)); out["yes"] = .bool(l != nil); out["link"] = l.map { .string($0.id) } ?? .null
        case "phone": out["result"] = await guests.hear(j["say"])
        default: out["result"] = await result(j)
        }
        await send(.object(out))
    }
    private func result(_ j: JSON) async -> JSON {
        guard let link = await guests.links.first(where: { $0.id == j["link"].string }) else { return Door.result("The owner removed this connection.", true) }
        let name = Hidden.line(j["args"]["agent"].string ?? "", 24); guard !name.isEmpty else { return Door.result("Say who you are: put your own name in `agent`.", true) }
        return await door.serve(j["tool"].string ?? "", j["args"], as: name, from: link.maker)
    }
}
