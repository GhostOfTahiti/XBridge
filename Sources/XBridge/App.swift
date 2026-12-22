import AppKit
import Core
import SwiftUI

/// Menu bar icon, library window, the card for a copied link, Touch ID requests, and the line to the owner's address.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let demo: Demo?
    private var library: Library!, guests: Guests!, touch: Touch!, room = Room(), outside: Outside?
    private var icon: NSStatusItem!, window: NSWindow?, slip: Slip?, popup: AskWindow?, clicks: Any?, clock: Timer?, presence: Timer?, inbox: DispatchSourceFileSystemObject?
    private var seen = NSPasteboard.general.changeCount, locked = false
    init(demo: Demo?) { self.demo = demo }

    func applicationDidFinishLaunching(_ n: Notification) {
        if demo == nil, !Settle.down() { NSApp.terminate(nil); return }
        Look.loadFonts()
        if demo == nil, NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").count > 1 { NSApp.terminate(nil); return }
        library = demo?.library() ?? Library(); guests = Guests(folder: demo?.folder ?? Settings.home); touch = Touch(guests, pretends: demo != nil)
        guests.address = { [weak self] in self?.library.settings.address }; guests.onAsk = { [weak self] in self?.show(ask: $0) }; guests.lastTouch = { .now.addingTimeInterval(-Self.quiet) }
        room.copy = { [weak self] s in let p = NSPasteboard.general; p.clearContents(); p.setString(s, forType: .string); self?.seen = p.changeCount }
        room.quit = { NSApp.terminate(nil) }; NSApp.mainMenu = Self.menuBar(); library.reload()
        if let demo { room.hasKey = true; demo.play(room, guests, library); Loom.poses = demo.file != nil; if !demo.isSmall { open() }; if demo.page == "card" { show(demo.first(library)) }; Task { await photograph(demo) }; return }

        library.key = { Vault().read("google") }; room.hasKey = Vault().read("google") != nil
        icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); icon.button?.target = self; icon.button?.action = #selector(pressIcon); icon.button?.setAccessibilityLabel("XBridge")
        if let l = Stitch.logo(12) { icon.button?.image = NSImage(cgImage: l, size: NSSize(width: 17, height: 17)) }
        clock = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.glance() } }; clock?.tolerance = 0.2      // lets the Mac do it together with other work
        presence = .scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }; presence?.tolerance = 2
        for (name, on) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] { DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.locked = on; self?.look() } } }
        watchInbox(); connect()
        if library.cards.isEmpty || !CommandLine.arguments.contains("quiet") && !atLogin { open() }      // an update, a helper or the login opens no window
    }
    private var atLogin: Bool { NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) }
    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows: Bool) -> Bool { if AskWindow.ownerActed(within: 2) { open() }; return false }      // a helper that opens the app again gets no window

    // MARK: Agents, the iPhone and the address

    private func connect() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let door = Door(guests: guests, version: version, cards: { [weak self] in await self?.library.index ?? .init([]) }, save: { [weak self] n in await self?.library.save(n.ids, words: n.words, from: n.from) ?? (0, 0) })
        do { try door.open() } catch { room.say("\(error)") }
        guests.collection = { [weak self] in self?.library.forPhone() ?? ("", []) }
        guests.picture = { [weak self] id in guard let self, let c = library.has(id) else { return nil }; let p = library.picture(c); return await Task.detached { Phone.small(p) }.value }
        let o = Outside(door: door, take: { [weak self] n in await self?.fromPhone(n) ?? "" }); outside = o
        guests.onOutside = { again in Task { if again { await o.again() } else { await o.sync() } } }
        room.addressChanged = { [weak self] in guard let s = self?.library.settings else { return }; Task { await o.use(s.address, word: s.phoneKey) } }
        room.addressChanged(); Task.detached { await o.run() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in Task { await o.again() } }
    }
    /// Terminal leaves notes in a folder. The Mac says when one arrives.
    private func watchInbox() {
        let p = Settings.home + "/Inbox"; try? FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let f = Darwin.open(p, O_EVTONLY); guard f >= 0 else { return }
        let s = DispatchSource.makeFileSystemObjectSource(fileDescriptor: f, eventMask: .write, queue: .main); s.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.library.takeNotes() } }; s.resume(); inbox = s
        library.takeNotes()
    }
    private func fromPhone(_ n: Note) -> String {
        let one = n.ids.count == 1 ? n.ids.first.flatMap(library.has) : nil, r = library.save(n.ids, words: n.words, from: n.from, date: n.date)
        if let one { return "You already have this one\(one.title.isEmpty ? "" : ": \(one.title)").\(n.words.isEmpty ? "" : " Your new words are added.")" }
        return r.new == 1 && r.old == 0 ? "Saved. Your Mac is reading it now." : "\(r.new) saved\(r.old > 0 ? ", \(r.old) you already had" : "")."
    }

    // MARK: Is the owner there?

    /// Seconds since anyone touched the keyboard, mouse or trackpad.
    private static var quiet: Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) }
    private func look() { guests.away = locked || Self.quiet > 300 || CGDisplayIsAsleep(CGMainDisplayID()) != 0; if !guests.away, popup == nil, let a = guests.asks.first { show(ask: a) } }

    // MARK: A request

    private func show(ask a: Ask) {
        guard popup == nil, demo.map({ $0.page == "ask" }) ?? !guests.away else { return }
        closeSlip(); if demo == nil { NSSound(named: "Glass")?.play() }
        let w = AskWindow(a, touch); w.onKey = { [weak self] in self?.touch.active = $0 }
        if let s = NSScreen.main?.visibleFrame { w.setFrameOrigin(NSPoint(x: s.midX - AskPanel.size.width / 2, y: s.maxY - AskPanel.size.height - 90)) }
        hide(w); w.orderFrontRegardless(); popup = w; if a.own, demo == nil { w.makeKey() }
        Task { [weak self, weak w] in
            while let self, let w, popup === w, a.answer == nil { if demo == nil { w.settle(asking: touch.asking) }; try? await Task.sleep(for: .milliseconds(250)) }
            try? await Task.sleep(for: .seconds(1.8))       // time to read the result
            guard let self, popup === w else { return }
            popup?.orderOut(nil); popup = nil; touch.active = false; if window?.isVisible == true, a.own { window?.makeKeyAndOrderFront(nil) }
            if let next = guests.asks.first { show(ask: next) }
        }
    }

    // MARK: A copied link

    /// Only asks the Mac whether something that looks like a link was copied. Passwords and other text are never looked at.
    private func glance() {
        let p = NSPasteboard.general; guard p.changeCount != seen else { return }; seen = p.changeCount
        guard library.settings.watch, !(p.types ?? []).contains(where: { ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"].contains($0.rawValue) }) else { return }
        Task { if let id = await copied() { show(id) } }
    }
    private func copied() async -> String? {
        let p = NSPasteboard.general, link = \NSPasteboard.DetectedValues.probableWebURL
        guard let found = try? await p.detectedPatterns(for: [link]), found.contains(link), let s = p.string(forType: .string), s.count < 600 else { return nil }
        let l = Links.posts(in: s); return l.count == 1 ? l[0] : nil
    }
    private func show(_ id: String?) {
        closeSlip(); let mouse = NSEvent.mouseLocation, screen = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let s = Slip(SaveCard(id: id, close: { [weak self] in self?.closeSlip() }, open: { [weak self] in self?.closeSlip(); self?.room.open = $0; self?.open() }).environment(library).environment(room))
        s.setFrameOrigin(NSPoint(x: id == nil ? min(max((icon?.button?.window?.frame.midX ?? screen.maxX) - s.frame.width / 2, screen.minX + 12), screen.maxX - s.frame.width - 12) : screen.minX + 18, y: screen.maxY - s.frame.height - 10))
        hide(s); s.orderFrontRegardless(); if id == nil { s.makeKey() }; slip = s
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in MainActor.assumeIsolated { self?.closeSlip() } }
    }
    private func closeSlip() { if demo?.page == "card" { return }; slip?.orderOut(nil); slip = nil; if let clicks { NSEvent.removeMonitor(clicks) }; clicks = nil }
    @objc private func pressIcon() {
        if slip != nil { return closeSlip() }
        Task { let id = await copied(); show(id.flatMap { library.has($0) == nil ? $0 : nil }) }
    }

    // MARK: The window

    func open() {
        closeSlip()
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1160, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "XBridge"; w.titlebarAppearsTransparent = true; w.titleVisibility = .hidden; w.isReleasedWhenClosed = false; w.backgroundColor = NSColor(Look.linen); w.minSize = NSSize(width: 1080, height: 720); w.delegate = self; w.collectionBehavior = .fullScreenPrimary
            w.toolbar = NSToolbar(); w.toolbarStyle = .unified; w.titlebarSeparatorStyle = .none; w.appearance = NSAppearance(named: .darkAqua)      // in full screen macOS slides its own bar in when the pointer is at the top. Dark, it belongs to the cloth
            let h = Host(rootView: Window().environment(library).environment(guests).environment(room).ignoresSafeArea()); h.sizingOptions = []; h.safeAreaRegions = []; h.appearance = NSAppearance(named: .aqua); w.contentView = h; w.center(); if demo == nil { w.setFrameAutosaveName("Library") }; window = w
        }
        if demo?.file != nil, let window { hide(window); return window.orderBack(nil) }
        NSApp.setActivationPolicy(.regular); NSApp.activate(); window?.makeKeyAndOrderFront(nil); window?.makeFirstResponder(nil)
    }
    func windowWillClose(_ n: Notification) { NSApp.setActivationPolicy(.accessory) }
    /// The empty toolbar only lines the three window buttons up with ours. In full screen macOS draws it as a white bar over the page.
    func windowWillEnterFullScreen(_ n: Notification) { window?.toolbar?.isVisible = false }
    func windowWillExitFullScreen(_ n: Notification) { window?.toolbar?.isVisible = true }

    private static func menuBar() -> NSMenu {
        let m = NSMenu(), a = NSMenuItem(), e = NSMenuItem(), w = NSMenuItem(); [a, e, w].forEach(m.addItem)
        a.submenu = NSMenu(); a.submenu?.addItem(withTitle: "Hide XBridge", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"); a.submenu?.addItem(withTitle: "Close the window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "q")      // saving goes on
        let stop = NSMenuItem(title: "Quit XBridge", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); stop.keyEquivalentModifierMask = [.command, .option]; a.submenu?.addItem(stop)
        e.submenu = NSMenu(title: "Edit"); for (t, s, k) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] { e.submenu?.addItem(withTitle: t, action: Selector(s), keyEquivalent: k) }
        w.submenu = NSMenu(title: "Window"); w.submenu?.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"); w.submenu?.addItem(withTitle: "Minimise", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        return m
    }

    /// Demo only: saves a picture of its own window, for the README and for checking the look.
    /// A window that's only there for its picture never shows up on the owner's screen.
    private func hide(_ w: NSWindow) { if demo?.file != nil { w.alphaValue = 0; w.ignoresMouseEvents = true } }
    /// The window draws itself into a file, so no permission to record the screen is needed.
    private func photograph(_ d: Demo) async {
        guard let file = d.file else { return }; try? await Task.sleep(for: .seconds(6))
        guard let v = (popup ?? slip ?? window)?.contentView else { NSApp.terminate(nil); return }
        func looms(_ v: NSView) -> [Loom] { (v as? Loom).map { [$0] } ?? v.subviews.flatMap(looms) }
        looms(v).forEach { $0.freeze() }
        // In the same colours as the drawings. Converting them for this screen left random streaks in the cloth.
        let k = v.window?.backingScaleFactor ?? 2, r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * k), pixelsHigh: Int(v.bounds.height * k), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB)
        r?.size = v.bounds.size; if let r { v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file)) }
        NSApp.terminate(nil)
    }
}

private final class Host<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true } }

