import Foundation

/// Where agents on this Mac knock. Each AI app starts a small helper (`XBridge connect Ada`), and the helper talks to this
/// private socket. Nothing listens on the network, so web pages and other computers can't reach it.
public final class Door: Sendable {
    static let versions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    let guests: Guests, version: String
    let cards: @Sendable () async -> Shelf.Index, save: @Sendable (Note) async -> (new: Int, old: Int)
    public init(guests: Guests, version: String, cards: @escaping @Sendable () async -> Shelf.Index, save: @escaping @Sendable (Note) async -> (new: Int, old: Int)) { self.guests = guests; self.version = version; self.cards = cards; self.save = save }

    static func socketAddress<T>(_ path: String, _ use: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &a.sun_path) { b in b.copyBytes(from: path.utf8.prefix(b.count - 1)) }
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { use($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }
    public func open() throws {
        let path = guests.folder + "/door"; unlink(path); let s = socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0, Door.socketAddress(path, { bind(s, $0, $1) }) == 0, chmod(path, 0o600) == 0, listen(s, 64) == 0 else { throw Trouble("XBridge couldn't open its door for agents: \(String(cString: strerror(errno))).") }
        Thread.detachNewThread {
            while true {
                let c = accept(s, nil, nil)
                if c < 0 { if errno == EINTR || errno == ECONNABORTED { continue }; break }
                var on: Int32 = 1; setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
                let maker = Identity.maker(of: c); Thread.detachNewThread { Visit(socket: c, maker: maker, door: self).listen() }
            }
        }
    }
    /// One call, from this Mac or from the internet.
    func serve(_ tool: String, _ a: JSON, as name: String, from maker: Maker) async -> JSON {
        do { try await guests.admit(name, maker); return Door.result(try await Agents.call(tool, a, name, cards: cards, save: save), false) }
        catch { return Door.result((error as? Trouble)?.description ?? error.localizedDescription, true) }
    }
    static func result(_ text: String, _ failed: Bool) -> JSON { ["content": [["type": "text", "text": .string(text)]], "isError": .bool(failed)] }
}

/// One connected AI app, speaking MCP: one JSON message a line.
private final class Visit: @unchecked Sendable {
    let socket: Int32, maker: Maker?, door: Door
    private let lock = NSLock(); private var name = ""
    init(socket: Int32, maker: Maker?, door: Door) { self.socket = socket; self.maker = maker; self.door = door }

    func listen() {
        defer { close(socket) }
        Connect.lines(from: socket) { l in
            guard let m = JSON.parse(l) else { return }
            if let hello = m["hello"].string { name = Hidden.line(hello, 24); return }
            Task { await self.answer(m) }
        }
    }
    private func send(_ j: JSON) { lock.withLock { _ = Connect.write(j.line + [10], to: socket) } }
    private func answer(_ m: JSON) async {
        let id = m["id"]; guard id != .null, let method = m["method"].string else { return }
        func reply(_ r: JSON) { send(["jsonrpc": "2.0", "id": id, "result": r]) }
        switch method {
        case "initialize": let v = m["params"]["protocolVersion"].string ?? ""; reply(["protocolVersion": .string(Door.versions.contains(v) ? v : Door.versions[0]), "capabilities": ["tools": [:]], "serverInfo": ["name": "XBridge", "version": .string(door.version)], "instructions": .string(Agents.guide)])
        case "ping": reply([:])
        case "tools/list": reply(["tools": .array(Agents.tools)])
        case "tools/call":
            guard let maker, !name.isEmpty else { return reply(Door.result("XBridge couldn't tell which app you are. Connect with: XBridge connect <your name>", true)) }
            reply(await door.serve(m["params"]["name"].string ?? "", m["params"]["arguments"], as: name, from: maker))
        default: send(["jsonrpc": "2.0", "id": id, "error": ["code": -32601, "message": "XBridge doesn't know that request."]])
        }
    }
}

/// The helper that an AI app starts. It passes lines between the AI app and XBridge, and when XBridge closes or updates,
/// it waits and connects again, so the AI app never notices.
public enum Connect {
    public static func run(as name: String, folder: String = Settings.home) -> Never {
        signal(SIGPIPE, SIG_IGN); let w = Wire(name: name, folder: folder)
        Thread.detachNewThread { w.listen() }
        lines(from: 0) { w.send($0) }
        exit(0)     // the AI app closed
    }
    /// Reads `file` until it ends and hands over one line at a time.
    static func lines(from file: Int32, _ each: (Data) -> Void) {
        var rest = Data(), b = [UInt8](repeating: 0, count: 65_536)
        while true {
            let n = read(file, &b, b.count); if n < 0, errno == EINTR { continue }
            guard n > 0, rest.count < 8_000_000 else { return }
            rest += b[0..<n]; while let end = rest.firstIndex(of: 10) { each(Data(rest[rest.startIndex...end])); rest = Data(rest[(end + 1)...]) }
        }
    }
    static func write(_ d: Data, to file: Int32) -> Bool { d.withUnsafeBytes { p in var at = 0; while at < d.count { let n = Darwin.write(file, p.baseAddress! + at, d.count - at); if n <= 0 { if errno == EINTR { continue }; return false }; at += n }; return true } }

    final class Wire: @unchecked Sendable {
        private let name: String, folder: String, out: Int32, opener: @Sendable () -> Void, lock = NSCondition()
        private var socket: Int32 = -1, hello: Data?, open: [JSON] = []      // requests still waiting for an answer
        init(name: String, folder: String, out: Int32 = 1, opener: @escaping @Sendable () -> Void = Wire.openApp) { self.name = name; self.folder = folder; self.out = out; self.opener = opener }

        /// From the AI app. If XBridge isn't open, opens it quietly and waits up to ten seconds.
        func send(_ line: Data) {
            let m = JSON.parse(line), id = m?["id"] ?? .null, asks = id != .null && m?["method"].string != nil
            lock.lock(); defer { lock.unlock() }
            if m?["method"].string == "initialize" { hello = line }
            if socket < 0 {
                let soon = Date.now.addingTimeInterval(1.5), limit = Date.now.addingTimeInterval(11)
                while socket < 0, lock.wait(until: soon) {}
                if socket < 0 { opener(); while socket < 0, lock.wait(until: limit) {} }
            }
            if socket >= 0 { if asks { open.append(id) }; if Connect.write(line, to: socket) { return }; open.removeAll { $0 == id } }
            if asks { fail(id, "XBridge isn't open.") }
        }
        /// From XBridge. Runs for as long as the AI app does.
        func listen() {
            var first = true
            while true {
                guard let s = knock() else { usleep(200_000); continue }
                _ = Connect.write(JSON.object(["hello": .string(name)]).line + [10], to: s); lock.lock()
                // After a restart XBridge has to be greeted again. The AI app was already answered, so this answer stays here.
                if !first, let hello, case .object(var o)? = JSON.parse(hello) { o["id"] = "again"; _ = Connect.write(JSON.object(o).line + [10], to: s) }
                first = false; socket = s; lock.broadcast(); lock.unlock()
                Connect.lines(from: s) { l in let id = JSON.parse(l)?["id"] ?? .null; lock.lock(); open.removeAll { $0 == id }; if id != "again" { _ = Connect.write(l, to: out) }; lock.unlock() }
                lock.lock(); socket = -1; close(s); open.forEach { fail($0, "XBridge restarted before this finished. Try again.") }; open = []; lock.unlock(); usleep(400_000)
            }
        }
        private func fail(_ id: JSON, _ why: String) { _ = Connect.write(JSON.object(["jsonrpc": "2.0", "id": id, "result": Door.result(why, true)]).line + [10], to: out) }
        private func knock() -> Int32? { let s = Darwin.socket(AF_UNIX, SOCK_STREAM, 0); if s >= 0, Door.socketAddress(folder + "/door", { connect(s, $0, $1) }) == 0 { return s }; close(s); return nil }
        private static let openApp: @Sendable () -> Void = { let app = Bundle.main.bundlePath; if app.hasSuffix(".app") { let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/open"); p.arguments = ["-g", app, "--args", "quiet"]; try? p.run() } }
    }
}
