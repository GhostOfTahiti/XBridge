import AVFoundation
import CoreGraphics
import Speech

/// Videos become words, free and on this Mac: what's said, what's written on the screen, and a sheet of pictures from it.
public enum Ears {
    public struct Heard: Sendable { public var said: String?, shows: String?, sheet: Data? }
    /// Longer ones are talks. Their first part is plenty, and the link is there for the rest.
    static let longest = 1800.0

    public static func listen(to v: Video, language: String?, net: Net) async throws -> Heard {
        guard let sharp = v.link.flatMap(URL.init), let light = v.sizes.last.flatMap({ URL(string: $0.url) }) else { throw Trouble("The video has no file XBridge can open") }
        async let seen = watch(sharp, seconds: v.seconds)
        let said = try await hear(light, language, net)
        let (shows, sheet) = await seen
        return Heard(said: said, shows: shows, sheet: sheet)
    }

    // MARK: What's said

    private static func hear(_ url: URL, _ language: String?, _ net: Net) async throws -> String? {
        guard SpeechTranscriber.isAvailable else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("xbridge-" + UUID().uuidString); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: dir) }
        let (d, code) = try await net.get(url.absoluteString); guard code == 200, !d.isEmpty else { throw Trouble("The video couldn't be opened") }
        let film = dir.appendingPathComponent("v.mp4"), sound = dir.appendingPathComponent("s.m4a"); try d.write(to: film)
        let asset = AVURLAsset(url: film); guard try await !asset.loadTracks(withMediaType: .audio).isEmpty, let e = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return nil }
        e.timeRange = CMTimeRange(start: .zero, duration: CMTime(seconds: longest, preferredTimescale: 600)); try await e.export(to: sound, as: .m4a)

        let code2 = language.map { $0 == "en" || $0 == "und" || $0.count > 3 ? "en-US" : $0 } ?? "en-US", english = Locale(identifier: "en-US")
        let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: code2)) ?? english
        let writer = SpeechTranscriber(locale: locale, preset: .transcription)
        if let need = try await AssetInventory.assetInstallationRequest(supporting: [writer]) { try await need.downloadAndInstall() }      // once for each language
        let words = Task { var l: [(Double, String)] = []; for try await r in writer.results where r.isFinal { l.append((r.range.start.seconds, String(r.text.characters))) }; return l }
        let analyzer = SpeechAnalyzer(modules: [writer])
        if let last = try await analyzer.analyzeSequence(from: try AVAudioFile(forReading: sound)) { try await analyzer.finalizeAndFinish(through: last) } else { await analyzer.cancelAndFinishNow() }
        return lines(try await words.value)
    }
    /// Sentences with the time they start, a new line about every twenty seconds. Nil when it's only music and noises.
    static func lines(_ l: [(Double, String)]) -> String? {
        var out: [(Double, String)] = []
        for (t, s) in l { let s = s.trimmingCharacters(in: .whitespacesAndNewlines); guard !s.isEmpty else { continue }; if let o = out.last, t - o.0 < 20 { out[out.count - 1].1 += " " + s } else { out.append((t, s)) } }
        guard out.reduce(0, { $0 + $1.1.split(separator: " ").count }) > 3 || out.reduce(0, { $0 + $1.1.count }) > 24 else { return nil }
        return Hidden.show(String(out.map { "[\(clock($0.0))] \($0.1)" }.joined(separator: "\n").prefix(40_000)))
    }
    static func clock(_ s: Double) -> String { let n = max(0, Int(s.isFinite ? s : 0)); return "\(n / 60):\(String(format: "%02d", n % 60))" }

    // MARK: What's shown

    /// Looks at up to twelve moments. The video isn't downloaded for this, only the pieces around those moments.
    private static func watch(_ url: URL, seconds: Double) async -> (String?, Data?) {
        let asset = AVURLAsset(url: url), long = (try? await asset.load(.duration).seconds) ?? seconds; guard long > 0.5 else { return (nil, nil) }
        let n = min(12, max(3, Int(long / 5))), g = AVAssetImageGenerator(asset: asset); g.appliesPreferredTrackTransform = true; g.maximumSize = CGSize(width: 1280, height: 1280)
        g.requestedTimeToleranceBefore = CMTime(seconds: 1.5, preferredTimescale: 600); g.requestedTimeToleranceAfter = CMTime(seconds: 1.5, preferredTimescale: 600)
        var frames: [(Double, CGImage)] = []
        for await r in g.images(for: (0..<n).map { CMTime(seconds: (Double($0) + 0.5) / Double(n) * long, preferredTimescale: 600) }) { if let i = try? r.image { frames.append((r.requestedTime.seconds, i)) } }
        guard !frames.isEmpty else { return (nil, nil) }; frames.sort { $0.0 < $1.0 }
        var seen = Set<String>(), text: [String] = []
        for (t, i) in frames {
            let new = await Eyes.lines(in: i, sure: 0.5).filter { l in l.filter(\.isLetter).count > 2 && seen.insert(l.lowercased().filter { $0.isLetter || $0.isNumber }).inserted }
            if !new.isEmpty { text.append("[\(clock(t))] " + new.joined(separator: " / ")) }
        }
        let shows = text.joined(separator: "\n")
        return (shows.count > 8 ? Hidden.show(String(shows.prefix(6000))) : nil, sheet(frames.map(\.1)))
    }
    /// The moments side by side in one picture, for agents that can look at pictures but not at films.
    static func sheet(_ l: [CGImage]) -> Data? {
        guard let f = l.first else { return nil }
        let columns = f.width > f.height ? 3 : 4, w = f.width > f.height ? 480 : 300, h = w * f.height / f.width, rows = (l.count + columns - 1) / columns, gap = 6
        guard let c = CGContext(data: nil, width: columns * (w + gap) - gap, height: rows * (h + gap) - gap, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.interpolationQuality = .high
        for (k, i) in l.enumerated() { c.draw(i, in: CGRect(x: k % columns * (w + gap), y: (rows - 1 - k / columns) * (h + gap), width: w, height: h)) }
        return c.makeImage().flatMap { Eyes.jpeg($0) }
    }
}
