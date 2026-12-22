import AppKit
import Core
import CoreImage
import ServiceManagement
import SwiftUI

/// Everything personal is filled in here. XBridge ships empty.
struct Setup: View {
    @Environment(Library.self) private var library
    @Environment(Guests.self) private var guests
    @Environment(Room.self) private var room
    @State private var key = ""
    @State private var address = ""
    @State private var agent = ""
    @State private var making = false
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    var body: some View {
        @Bindable var library = library
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Setup").title(30, Look.thread); Spacer(); Button("Done") { room.page = .library }.buttonStyle(Patch(height: 42)) }.padding(.top, 14).padding(.bottom, 6)
            ScrollViewReader { to in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        part("Google's judge", room.hasKey ? "Your key is locked with this Mac's security chip. Paste a new one to replace it." : "Sorts posts into Keep, Look and Skip. It needs your own free key. Google may learn from what it reads, so it only ever gets public posts, never your words.") {
                            Line(hint: room.hasKey ? "Key saved" : "Paste your key", text: $key, secret: true) { saveKey() }
                            HStack(spacing: 10) {
                                Button("Save key") { saveKey() }.buttonStyle(Patch(height: 42)).disabled(key.isEmpty)
                                Button("Get a free key") { open("https://aistudio.google.com/apikey") }.buttonStyle(Patch(kind: .linen, height: 42))
                            }
                        }
                        part("Your address", line) {
                            Line(hint: "xbridge.example.com", text: $address) { saveAddress() }
                            if clean(address) != library.settings.address ?? "" { Button("Use it") { saveAddress() }.buttonStyle(Patch(height: 42)).disabled(!clean(address).contains(".")) }
                        }
                        if library.settings.address != nil { iPhone.id("iPhone"); web }
                        onThisMac
                        part("Where posts are kept", short(library.settings.library)) { Button("Choose a folder") { choose { p in Task { if await guests.sure("move your library", short(p), "Your posts move along.") { library.settings.folder = p } } } }.buttonStyle(Patch(kind: .linen, height: 42)) }
                        part("Your own library", library.settings.filing.map { "\(short($0)). The judge suggests one of its folders: \(library.settings.folders.map(Judge.plain).joined(separator: ", "))." } ?? "Point at the folder where you sort references, and the judge says where each post belongs.") { Button("Choose a folder") { choose { library.settings.filing = $0 } }.buttonStyle(Patch(kind: .linen, height: 42)) }
                        part("Habits", nil) {
                            toggle("Show the card when I copy a post's link", $library.settings.watch)
                            toggle("Open XBridge when I log in", Binding { atLogin } set: { on in try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister(); atLogin = SMAppService.mainApp.status == .enabled })
                            Button("Quit XBridge") { room.quit() }.buttonStyle(Patch(kind: .linen, height: 42)).padding(.top, 4)
                        }
                    }.padding(.top, 14).padding(.bottom, 40).frame(maxWidth: 520, alignment: .leading)
                }.scrollIndicators(.never).mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.016)], startPoint: .top, endPoint: .bottom) }.onAppear { if guests.pairing != nil { to.scrollTo("iPhone", anchor: UnitPoint(x: 0, y: 0.05)) } }
            }
        }.onAppear { address = library.settings.address ?? "" }.onDisappear { if guests.pairing != nil { guests.expectPhone(false) } }
    }

    // MARK: The iPhone

    private var iPhone: some View {
        part("iPhone", guests.phones.isEmpty ? "Your collection in your pocket. It buzzes when an agent needs a yes while you're out, and you answer with Face ID." : nil) {
            ForEach(guests.phones) { p in row(p.name, "since \(p.made.formatted(.dateTime.day().month(.abbreviated)))") { guests.remove(p) } }
            if let p = guests.pairing { TimelineView(.periodic(from: .now, by: 5)) { _ in if p.until > .now { pair(p) } else { Color.clear.frame(height: 1).onAppear { guests.expectPhone(false) } } } }
            else {
                HStack(spacing: 10) {
                    Button(guests.phones.isEmpty ? "Add your iPhone" : "Add another") { Task { if await guests.sure("add your iPhone", "For the next ten minutes", "One phone may ask to join.") { guests.expectPhone(true) } } }.buttonStyle(Patch(kind: guests.phones.isEmpty ? .main : .linen, height: 42)).disabled(guests.line != .on || !guests.upToDate)
                    Button(making ? "Making it" : "Add the shortcut") { shortcut() }.buttonStyle(Patch(kind: .linen, height: 42)).disabled(making)
                }
                Text("The shortcut puts XBridge in the X app's Share button.").type(14, .regular, Look.inkSoft)
            }
        }
    }
    private func pair(_ p: Pairing) -> some View {
        HStack(alignment: .top, spacing: 24) {
            Image(nsImage: Self.square("https://\(library.settings.address ?? "")/phone?c=\(p.code)")).resizable().interpolation(.none).frame(width: 178, height: 178).padding(15).background(Color(rgb: 0xF7EFE0)).overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Look.crimson, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, dash: [6, 5])).padding(4) }.accessibilityLabel("A code for your phone's camera")
            VStack(alignment: .leading, spacing: 11) {
                ForEach(Array(["Point your iPhone's camera here and open the page.", "Press Share, then Add to Home Screen.", "Open XBridge from there."].enumerated()), id: \.offset) { i, t in HStack(alignment: .firstTextBaseline, spacing: 10) { Text("\(i + 1)").title(20, Look.thread).frame(width: 14); Text(t).type(15.5).fixedSize(horizontal: false, vertical: true) } }
                Text("If it asks for a code: \(p.code)").type(14, .regular, Look.inkSoft).monospacedDigit().textSelection(.enabled)
                Button("Cancel") { guests.expectPhone(false) }.buttonStyle(Patch(kind: .linen, height: 38))
            }
        }.padding(.vertical, 4)
    }
    private static func square(_ words: String) -> NSImage {
        let f = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(words.utf8), "inputCorrectionLevel": "M"])?.outputImage
        let c = f.flatMap { CIFilter(name: "CIFalseColor", parameters: ["inputImage": $0, "inputColor0": CIColor(red: 0.36, green: 0.04, blue: 0.11), "inputColor1": CIColor(red: 0.969, green: 0.937, blue: 0.878)])?.outputImage }
        guard let c = c?.samplingNearest().transformed(by: CGAffineTransform(scaleX: 12, y: 12)), let g = CIContext().createCGImage(c, from: c.extent) else { return NSImage() }; return NSImage(cgImage: g, size: .zero)
    }

    // MARK: Agents

    private var web: some View {
        part("Agents on the web", "ChatGPT, Claude, Grok and any AI that takes its own MCP server.") {
            ForEach(guests.links) { l in row(l.app, "since \(l.made.formatted(.dateTime.day().month(.abbreviated)))") { guests.remove(l) } }
            TimelineView(.periodic(from: .now, by: 5)) { _ in
                if let until = guests.expecting, until > .now {
                    let link = "https://\(library.settings.address ?? "")/mcp"
                    VStack(alignment: .leading, spacing: 8) {
                        Text(link).title(18).textSelection(.enabled); Text("Paste it in the AI's connector settings. \(Int(until.timeIntervalSinceNow / 60) + 1) minutes left.").type(14.5, .regular, Look.inkSoft)
                        HStack(spacing: 10) { Button("Copy the link") { room.copy(link); room.say("Copied. Paste it in the AI's connector settings.") }.buttonStyle(Patch(height: 42)); Button("Stop") { guests.expect(0) }.buttonStyle(Patch(kind: .linen, height: 42)) }
                    }
                } else { Button("Connect a web agent") { Task { if await guests.sure("let a web agent ask", "For the next ten minutes", "One new app may ask to connect. You still say yes to it.") { guests.expect(10) } } }.buttonStyle(Patch(kind: .linen, height: 42)).disabled(guests.line != .on || !guests.upToDate) }
            }
        }
    }
    private var onThisMac: some View {
        part("Agents on this Mac", "Give the agent a name and press the app it lives in. The first time it knocks, you touch the sensor.") {
            Line(hint: "Its name, such as Ada", text: $agent)
            HStack(spacing: 8) { ForEach(Connector.all) { c in Button(c.name) { connect(c) }.buttonStyle(Patch(kind: .linen, height: 40)).disabled(!c.isHere || Hidden.line(agent, 24).isEmpty) } }
            Button("Copy for another app") { room.copy(config); room.say("Copied. Paste it in the app's MCP settings.") }.buttonStyle(Plain()).type(14.5, .medium, Look.thread)
            if let t = guests.trouble { Text(t).type(15, .bold, Look.thread).fixedSize(horizontal: false, vertical: true) }
            if !guests.agents.isEmpty {
                Text("Let in").type(15, .bold).padding(.top, 6)
                ForEach(guests.agents) { a in row(a.name, "\(a.makers.map(\.app).joined(separator: " and "))\(a.seen.map { ", here \(When.soon($0))" } ?? "")") { guests.remove(a) } }
            }
        }
    }
    private func row(_ name: String, _ about: String, _ remove: @escaping () -> Void) -> some View {
        HStack(spacing: 10) { Text(name).type(15.5, .bold); Text(about).type(14.5, .regular, Look.inkSoft).lineLimit(1); Spacer(minLength: 8); Button("Remove", action: remove).buttonStyle(Plain()).type(14.5, .medium, Look.thread) }.frame(minHeight: 30)
            .overlay(alignment: .bottom) { Dashes().stroke(Color(rgb: 0xB3786F).opacity(0.5), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [4, 4])).frame(height: 1) }
    }
    private func connect(_ c: Connector) {
        let name = Hidden.line(agent, 24)
        do { try c.connect(name); agent = ""; room.say("Done. Quit \(c.name), open it again and tell \(name) to use XBridge.") } catch { room.say((error as? Trouble)?.description ?? error.localizedDescription) }
    }

    // MARK: Small parts

    private func part<V: View>(_ name: String, _ words: String?, @ViewBuilder _ inside: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 11) { Text(name).title(21); if let words { Text(words).type(15, .regular, Look.inkSoft).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }; inside() }
    }
    private func toggle(_ t: String, _ on: Binding<Bool>) -> some View {
        Button { on.wrappedValue.toggle() } label: {
            HStack(spacing: 12) {
                ZStack { RoundedRectangle(cornerRadius: 2).strokeBorder(Look.thread, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [4.4, 4])); if on.wrappedValue { Sewn("tick", 20, 20) { Stitch.canvas(20, 20) { Stitch.one($0, 0, 0, 20, Stitch.red) } } } }.frame(width: 30, height: 30)
                Text(t).type(15.5, .medium)
            }.frame(minHeight: 40)
        }.buttonStyle(Plain()).accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
    }
    private var line: String {
        guard library.settings.address != nil else { return "For your iPhone, and for agents on the web. It's a small address of your own, free on Cloudflare. The guide on GitHub shows how to make one." }
        switch guests.line {
        case .on: return guests.upToDate ? "Online. Saves from your iPhone arrive here, also the ones from while the Mac was asleep." : "Online, but it needs its update before your iPhone and web agents can use it: run scripts/address.sh again. Saves from the Share button still work."
        case .trying: return "Calling the address."
        case .off: return "Not connected."
        }
    }
    private func saveKey() { guard !key.isEmpty else { return }; room.hasKey = Vault().write("google", key); key = ""; room.say(room.hasKey ? "Key saved." : "The key couldn't be saved. Try once more."); if room.hasKey { library.judgeWaiting() } }
    private func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: #"^https?://|/.*$"#, with: "", options: .regularExpression).lowercased() }
    private func saveAddress() {
        let a = clean(address); guard a.contains("."), a != library.settings.address else { return }; address = a
        Task { if await guests.sure("use this address", a, "Your iPhone and web agents reach XBridge through it.") { library.settings.address = a; if library.settings.phoneKey == nil { library.settings.phoneKey = Shortcut.newKey() }; room.addressChanged() } }
    }
    private func shortcut() {
        // A new secret word each time, so an older shortcut stops working. It only counts once the new one is made.
        guard let a = library.settings.address else { return }; making = true; let k = Shortcut.newKey()
        Task.detached { let r = Result { try Shortcut.make(address: a, key: k) }; await MainActor.run { making = false; switch r { case .success(let u): library.settings.phoneKey = k; room.addressChanged(); NSWorkspace.shared.open(u); room.say("Press Add Shortcut. If you had one already, replace it."); case .failure(let e): room.say((e as? Trouble)?.description ?? "\(e)") } } }
    }
    private var config: String { let p = (Bundle.main.executablePath ?? "").replacingOccurrences(of: "\"", with: "\\\""), n = Hidden.line(agent, 24).replacingOccurrences(of: "\"", with: ""); return "{\n  \"mcpServers\": {\n    \"xbridge\": { \"command\": \"\(p)\", \"args\": [\"connect\", \"\(n.isEmpty ? "Your agent's name" : n)\"] }\n  }\n}" }
    private func choose(_ done: (String) -> Void) { let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true; p.prompt = "Use this folder"; if p.runModal() == .OK, let u = p.url { done(u.path) } }
    private func short(_ p: String) -> String { p.replacingOccurrences(of: NSHomeDirectory(), with: "~") }
    private func open(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }
}
