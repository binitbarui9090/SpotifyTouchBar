// SpotifyTouchBar (Simple) — Touch Bar pe Spotify:
//   tumhari photo · album photo · ⏮ ⏯ ⏭ · gaane ka naam -> 2 sec baad lyrics · white visualizer
//
// Control Strip (Touch Bar ka right side) mein tumhari photo + album photo aati hai.
// Album photo pe tap = Spotify bar khulta hai. Tumhari photo pe tap = Instagram.

import AppKit

/// Tumhari photo pe tap karne pe yeh link default browser mein khulega
let MY_LINK = URL(string: "https://www.instagram.com/galliyon_ka_safer/")!

/// icon.png — app bundle ke Resources se (build.sh copy karta hai)
let MY_ICON: NSImage? = {
    if let url = Bundle.main.url(forResource: "icon", withExtension: "png") { return NSImage(contentsOf: url) }
    return NSImage(contentsOfFile: "icon.png")
}()

// MARK: - Spotify (AppleScript)

enum Spotify {
    private static func script(_ source: String) -> String? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error { NSLog("SpotifyTouchBar AppleScript error: \(error)") }
        return result?.stringValue
    }
    @discardableResult
    static func command(_ cmd: String) -> String? { script("tell application \"Spotify\" to \(cmd)") }
    static func query(_ expr: String) -> String? {
        script("""
        if application "Spotify" is running then
            tell application "Spotify" to return (\(expr)) as string
        end if
        """)
    }

    static func playPause() { command("playpause") }
    static func next()      { command("next track") }
    static func previous()  { command("previous track") }
    static func activate()  { command("activate") }

    static var isPlaying: Bool    { query("player state") == "playing" }
    static var trackName: String  { query("name of current track") ?? "" }
    static var artistName: String { query("artist of current track") ?? "" }
    static var trackID: String    { query("id of current track") ?? "" }
    static var position: Double?  { query("player position").flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) } }
    static var duration: Double?  { query("duration of current track").flatMap(Double.init).map { $0 / 1000 } }
    static var artworkURL: URL? {
        guard var s = query("artwork url of current track"), s.hasPrefix("http") else { return nil }
        if s.hasPrefix("http://") { s = "https://" + s.dropFirst("http://".count) }
        return URL(string: s)
    }

    /// Album photo laao: pehle AppleScript wala URL, nahi chala to Spotify oEmbed (track ID se)
    static func fetchArtwork(scriptURL: URL?, trackID: String, completion: @escaping (NSImage?) -> Void) {
        func download(_ url: URL, orElse fallback: @escaping () -> Void) {
            URLSession.shared.dataTask(with: url) { data, _, _ in
                if let data, let img = NSImage(data: data) { completion(img) } else { fallback() }
            }.resume()
        }
        func viaOEmbed() {
            guard trackID.hasPrefix("spotify:track:"),
                  let u = URL(string: "https://open.spotify.com/oembed?url=" + trackID) else { return completion(nil) }
            URLSession.shared.dataTask(with: u) { data, _, _ in
                guard let data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let thumb = (json["thumbnail_url"] as? String).flatMap(URL.init(string:)) else { return completion(nil) }
                download(thumb) { completion(nil) }
            }.resume()
        }
        if let scriptURL { download(scriptURL, orElse: viaOEmbed) } else { viaOEmbed() }
    }
}

// MARK: - Private Touch Bar APIs (Control Strip mein item dalne ke liye)

enum PrivateTouchBar {
    private static let dfr = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY)

    static func setControlStripPresence(_ id: NSTouchBarItem.Identifier, _ on: Bool) {
        guard let dfr, let sym = dlsym(dfr, "DFRElementSetControlStripPresenceForIdentifier") else { return }
        typealias F = @convention(c) (CFString, Bool) -> Void
        unsafeBitCast(sym, to: F.self)(id.rawValue as CFString, on)
    }

    static func showCloseBox(_ on: Bool) {
        guard let dfr, let sym = dlsym(dfr, "DFRSystemModalShowsCloseBoxWhenFrontMost") else { return }
        typealias F = @convention(c) (Bool) -> Void
        unsafeBitCast(sym, to: F.self)(on)
    }

    static func addSystemTrayItem(_ item: NSTouchBarItem) {
        let sel = NSSelectorFromString("addSystemTrayItem:")
        guard let m = class_getClassMethod(NSTouchBarItem.self, sel) else { return }
        typealias F = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
        unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBarItem.self, sel, item)
    }

    static func present(_ bar: NSTouchBar, trayID: NSTouchBarItem.Identifier) {
        for name in ["presentSystemModalTouchBar:systemTrayItemIdentifier:",
                     "presentSystemModalFunctionBar:systemTrayItemIdentifier:"] {
            let sel = NSSelectorFromString(name)
            if let m = class_getClassMethod(NSTouchBar.self, sel) {
                typealias F = @convention(c) (AnyClass, Selector, NSTouchBar, NSString) -> Void
                unsafeBitCast(method_getImplementation(m), to: F.self)(NSTouchBar.self, sel, bar, trayID.rawValue as NSString)
                return
            }
        }
    }
}

// MARK: - Helpers

extension NSImage {
    func rounded(size: CGFloat, radius: CGFloat = 5) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
            self.draw(in: rect)
            return true
        }
    }
}

func imageButton(_ image: NSImage, size: CGFloat, target: AnyObject, action: Selector) -> NSButton {
    let b = NSButton(image: image, target: target, action: action)
    b.imagePosition = .imageOnly
    b.isBordered = false
    b.widthAnchor.constraint(equalToConstant: size).isActive = true
    b.heightAnchor.constraint(equalToConstant: min(size, 30)).isActive = true
    return b
}

func symbolButton(_ name: String, target: AnyObject, action: Selector) -> NSButton {
    let b = NSButton(image: NSImage(systemSymbolName: name, accessibilityDescription: name) ?? NSImage(),
                     target: target, action: action)
    b.widthAnchor.constraint(equalToConstant: 48).isActive = true
    return b
}

// MARK: - Visualizer (white pill bars — animation, asli audio nahi sunta)

final class VisualizerView: NSView {
    private let barCount: Int
    private var levels: [CGFloat]
    private var targets: [CGFloat]
    private var phase: CGFloat = 0
    private var timer: Timer?
    var isPlaying = false

    // Bina height ke Touch Bar view ko 0 height de deta tha — isi liye visualizer dikh nahi raha tha
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 30) }

    init(bars: Int) {
        barCount = bars
        levels = Array(repeating: 0.05, count: bars)
        targets = levels
        super.init(frame: .zero)
        wantsLayer = true
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }
    required init?(coder: NSCoder) { fatalError() }

    private func tick() {
        phase += 0.18
        let beat = max(0, sin(phase * 1.05)) // "kick" jaisa pulse
        for i in 0..<barCount {
            if isPlaying {
                if Int.random(in: 0..<4) == 0 {
                    let x = CGFloat(i) / CGFloat(max(barCount - 1, 1))
                    let bassBoost = (1 - x) * 0.45 * beat       // left side = bass
                    let wave = 0.25 * (1 + sin(phase * 0.7 + x * 6)) / 2
                    let env = 0.3 + 0.7 * exp(-pow((x - 0.5) / 0.22, 2))   // beech mein lambe, side pe chhote
                    targets[i] = min(1, (0.15 + bassBoost * 0.5 + wave + CGFloat.random(in: 0...0.45)) * env)
                }
            } else {
                targets[i] = 0.05
            }
            let speed: CGFloat = levels[i] < targets[i] ? 0.45 : 0.12 // fast up, slow down
            levels[i] += (targets[i] - levels[i]) * speed
        }
        needsDisplay = true
    }

    /// Saaf white "pill" bars, beech se upar-neeche dono taraf badhte hain (centered).
    override func draw(_ dirtyRect: NSRect) {
        let n = CGFloat(barCount)
        let w = max(1.5, bounds.width / (n * 2.8))                // patle bars, beech mein khula gap
        let gap = (bounds.width - w * n) / max(1, n - 1)
        let minH = w * 2.2                                       // ruke hue = chhoti pill
        let gradient = NSGradient(colors: [NSColor(white: 0.78, alpha: 1), .white, NSColor(white: 0.78, alpha: 1)])
        for i in 0..<barCount {
            let h = max(minH, levels[i] * bounds.height)
            let r = NSRect(x: CGFloat(i) * (w + gap), y: (bounds.height - h) / 2, width: w, height: h)
            gradient?.draw(in: NSBezierPath(roundedRect: r, xRadius: w / 2, yRadius: w / 2), angle: 90)
        }
    }
}

// MARK: - Lyrics (LRCLIB.net se — free, bina login ke)

struct LyricLine { let time: Double; let text: String }

enum Lyrics {
    /// "[01:23.45] text" wali LRC lines ko parse karo
    static func parseLRC(_ lrc: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:[.:]\d+)?)\]"#)
        var lines: [LyricLine] = []
        for raw in lrc.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.location + last.range.length)
                .trimmingCharacters(in: .whitespaces)
            for m in matches {
                let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Double(ns.substring(with: m.range(at: 2)).replacingOccurrences(of: ":", with: ".")) ?? 0
                lines.append(LyricLine(time: min * 60 + sec, text: text.isEmpty ? "♪" : text))
            }
        }
        return lines.sorted { $0.time < $1.time }
    }

    /// "Song (feat. X) - Remastered 2011" -> "Song"
    static func clean(_ name: String) -> String {
        var n = name
        for sep in [" - ", " (", " ["] {
            if let r = n.range(of: sep) { n = String(n[..<r.lowerBound]) }
        }
        return n.trimmingCharacters(in: .whitespaces)
    }

    static func fetch(track: String, artist: String, duration: Double?,
                      completion: @escaping ([LyricLine]?) -> Void) {
        search(track: track, artist: artist, duration: duration) { lines in
            if let lines { return completion(lines) }
            let cleaned = clean(track)
            guard cleaned != track else { return completion(nil) }
            search(track: cleaned, artist: artist, duration: duration, completion: completion)
        }
    }

    private static func search(track: String, artist: String, duration: Double?,
                               completion: @escaping ([LyricLine]?) -> Void) {
        var c = URLComponents(string: "https://lrclib.net/api/search")!
        c.queryItems = [URLQueryItem(name: "track_name", value: track),
                        URLQueryItem(name: "artist_name", value: artist)]
        var req = URLRequest(url: c.url!, timeoutInterval: 10)
        req.setValue("SpotifyTouchBar/1.0", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return completion(nil)
            }
            // Synced lyrics wale results, duration sabse close wala pehle
            let synced = results.filter { ($0["syncedLyrics"] as? String)?.isEmpty == false }
            let best = synced.min { a, b in
                let da = abs((a["duration"] as? Double ?? 0) - (duration ?? 0))
                let db = abs((b["duration"] as? Double ?? 0) - (duration ?? 0))
                return da < db
            }
            guard let lrc = best?["syncedLyrics"] as? String else { return completion(nil) }
            let lines = parseLRC(lrc)
            completion(lines.isEmpty ? nil : lines)
        }.resume()
    }
}

/// Touch Bar ka lyrics display:
///  • nayi line neeche se slide + fade + zoom hoke aati hai, purani upar ud jaati hai
///  • karaoke jaisa green glow left se right bharta hai jaise jaise line gaayi jaati hai
///  • lambi line apne aap scroll hoti hai
final class LyricsView: NSView {
    enum Style { case title, lyric }

    private struct Shown { var text: String; var style: Style }
    private var current = Shown(text: "Spotify", style: .title)
    private var previous: Shown?
    private var transition: CGFloat = 1      // 0 -> 1 animation progress
    private var targetProgress: CGFloat = 0  // karaoke fill (controller se)
    private var progress: CGFloat = 0
    private var lastFrame = CACurrentMediaTime()
    private var timer: Timer?

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 30) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.frameTick() }
        RunLoop.main.add(timer!, forMode: .common)
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Controller har tick pe yeh call karta hai.
    func show(_ text: String, style: Style, progress p: CGFloat) {
        if text != current.text || style != current.style {
            previous = current
            current = Shown(text: text, style: style)
            transition = 0
            progress = 0
        }
        targetProgress = max(0, min(1, p))
    }

    private func frameTick() {
        let now = CACurrentMediaTime()
        let dt = CGFloat(now - lastFrame)
        lastFrame = now
        if transition < 1 { transition = min(1, transition + dt / 0.45) }
        progress += (targetProgress - progress) * min(1, dt * 12)
        needsDisplay = true
    }

    private func attrs(_ style: Style, color: NSColor) -> [NSAttributedString.Key: Any] {
        let font: NSFont = style == .title ? .systemFont(ofSize: 13, weight: .semibold)
                                           : .systemFont(ofSize: 15, weight: .bold)
        return [.font: font, .foregroundColor: color]
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clip(to: bounds)
        let e = 1 - pow(1 - transition, 3)          // ease-out cubic
        let h = bounds.height

        if let prev = previous, transition < 1 {     // purani line: upar jao + fade out
            drawLine(prev, offsetY: e * h * 0.7, alpha: 1 - e, scale: 1 - 0.1 * e, fill: 1, ctx: ctx)
        }
        // nayi line: neeche se aao + fade in + halka zoom (overshoot ke saath)
        let pop = 1 + 0.06 * sin(.pi * e)
        drawLine(current, offsetY: -(1 - e) * h * 0.7, alpha: e,
                 scale: (0.85 + 0.15 * e) * pop, fill: progress, ctx: ctx)
    }

    private func drawLine(_ line: Shown, offsetY: CGFloat, alpha: CGFloat, scale: CGFloat,
                          fill: CGFloat, ctx: CGContext) {
        let dim = NSAttributedString(string: line.text,
                                     attributes: attrs(line.style, color: .white.withAlphaComponent(line.style == .title ? 0.95 : 0.45)))
        let size = dim.size()
        let overflow = max(0, size.width - bounds.width + 12)
        var x = (bounds.width - min(size.width, bounds.width)) / 2
        if overflow > 0 {
            x = 6
            if line.style == .lyric {
                x -= overflow * max(0, min(1, (fill - 0.1) / 0.75))   // gaate gaate scroll
            } else {
                let t = CACurrentMediaTime()                          // title: dheere aage-peeche
                x -= overflow * CGFloat((sin(t * 0.6) + 1) / 2)
            }
        }
        let y = (bounds.height - size.height) / 2 + offsetY

        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.translateBy(x: bounds.midX, y: bounds.midY)
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -bounds.midX, y: -bounds.midY)

        dim.draw(at: NSPoint(x: x, y: y))

        if line.style == .lyric && fill > 0 {
            // Karaoke fill: gaaya hua hissa green glow ke saath
            ctx.saveGState()
            ctx.clip(to: CGRect(x: x, y: 0, width: size.width * fill, height: bounds.height))
            let glow = NSShadow()
            glow.shadowColor = NSColor.systemGreen.withAlphaComponent(0.9)
            glow.shadowBlurRadius = 6
            var a = attrs(.lyric, color: NSColor(calibratedRed: 0.35, green: 1, blue: 0.55, alpha: 1))
            a[.shadow] = glow
            NSAttributedString(string: line.text, attributes: a).draw(at: NSPoint(x: x, y: y))
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }
}

// MARK: - Touch Bar

final class Controller: NSObject, NSTouchBarDelegate {
    static let trayID = NSTouchBarItem.Identifier("local.spotifytouchbar.tray")
    private enum ID {
        static let me     = NSTouchBarItem.Identifier("local.stb.me")
        static let art    = NSTouchBarItem.Identifier("local.stb.art")
        static let prev   = NSTouchBarItem.Identifier("local.stb.prev")
        static let play   = NSTouchBarItem.Identifier("local.stb.play")
        static let next   = NSTouchBarItem.Identifier("local.stb.next")
        static let title  = NSTouchBarItem.Identifier("local.stb.title")
        static let viz    = NSTouchBarItem.Identifier("local.stb.viz")
    }

    private let touchBar = NSTouchBar()
    private var trayArt: NSButton!
    private var artButton: NSButton?
    private var playButton: NSButton?
    private var lyricsView: LyricsView?
    private var visualizer: VisualizerView?

    private var playing = false
    private var albumArt: NSImage?
    private var artTrackID = ""
    private var text = "Spotify"

    // Lyrics timing
    static let lyricsDelay: Double = 2      // gaana shuru hone ke kitne sec baad lyrics
    private var trackKey = ""
    private var trackStartedAt = CACurrentMediaTime()
    private var lyrics: [LyricLine]?
    private var basePosition: Double = 0
    private var baseTime = CACurrentMediaTime()
    private var lastSync: CFTimeInterval = 0
    private var lyricsTimer: Timer?

    func start() {
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [ID.me, ID.art, ID.prev, ID.play, ID.next, ID.title, ID.viz]

        // Control Strip: [tumhari photo][album photo]
        let tray = NSCustomTouchBarItem(identifier: Self.trayID)
        trayArt = imageButton(placeholder(22), size: 26, target: self, action: #selector(showBar))
        var views: [NSView] = [trayArt]
        if let icon = MY_ICON {
            views.insert(imageButton(icon.rounded(size: 22, radius: 11), size: 26, target: self, action: #selector(openMyLink)), at: 0)
        }
        let stack = NSStackView(views: views)
        stack.spacing = 2
        tray.view = stack
        PrivateTouchBar.showCloseBox(true)
        PrivateTouchBar.addSystemTrayItem(tray)
        PrivateTouchBar.setControlStripPresence(Self.trayID, true)

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(spotifyChanged(_:)),
            name: NSNotification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appQuit(_:)),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        lyricsTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in self?.lyricsTick() }
        RunLoop.main.add(lyricsTimer!, forMode: .common)
        refresh()
    }

    @objc func showBar() { PrivateTouchBar.present(touchBar, trayID: Self.trayID) }
    @objc private func openMyLink() { NSWorkspace.shared.open(MY_LINK) }
    @objc private func openSpotify() { Spotify.activate() }
    @objc private func prev() { Spotify.previous() }
    @objc private func next() { Spotify.next() }
    @objc private func playPause() {
        Spotify.playPause()
        playing.toggle()
        syncPosition()
        updateUI()
    }

    @objc private func spotifyChanged(_ note: Notification) {
        if let state = note.userInfo?["Player State"] as? String { playing = (state == "Playing") }
        let name = note.userInfo?["Name"] as? String ?? ""
        let artist = note.userInfo?["Artist"] as? String ?? ""
        setText(name: name, artist: artist)
        updateUI()
        loadArtwork(trackID: note.userInfo?["Track ID"] as? String ?? "")
        syncPosition()
        newTrackCheck(name: name, artist: artist)
    }

    @objc private func appQuit(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        guard app?.bundleIdentifier == "com.spotify.client" else { return }
        playing = false
        albumArt = nil
        artTrackID = ""
        setText(name: "", artist: "")
        trackKey = ""
        lyrics = nil
        updateUI()
    }

    func refresh() {
        playing = Spotify.isPlaying
        let name = Spotify.trackName, artist = Spotify.artistName
        setText(name: name, artist: artist)
        updateUI()
        loadArtwork(trackID: Spotify.trackID)
        syncPosition()
        newTrackCheck(name: name, artist: artist)
    }

    private func setText(name: String, artist: String) {
        text = name.isEmpty ? "Spotify" : (artist.isEmpty ? name : "\(name) — \(artist)")
    }

    private func updateUI() {
        playButton?.image = NSImage(systemSymbolName: playing ? "pause.fill" : "play.fill", accessibilityDescription: nil)
        visualizer?.isPlaying = playing
        artButton?.image = albumArt?.rounded(size: 30) ?? placeholder(30)
        trayArt.image = albumArt?.rounded(size: 22, radius: 4) ?? placeholder(22)
    }

    // MARK: Lyrics

    /// Naya gaana? -> pehle naam dikhao, lyrics laao
    private func newTrackCheck(name: String, artist: String) {
        let key = "\(name)|\(artist)"
        guard !name.isEmpty, key != trackKey else { return }
        trackKey = key
        trackStartedAt = CACurrentMediaTime()
        lyrics = nil
        Lyrics.fetch(track: name, artist: artist, duration: Spotify.duration) { [weak self] lines in
            DispatchQueue.main.async {
                guard let self, self.trackKey == key else { return }
                self.lyrics = lines
            }
        }
    }

    private func syncPosition() {
        if let p = Spotify.position {
            basePosition = p
            baseTime = CACurrentMediaTime()
        }
        lastSync = CACurrentMediaTime()
    }

    private var currentPosition: Double {
        playing ? basePosition + (CACurrentMediaTime() - baseTime) : basePosition
    }

    private func lyricsTick() {
        guard let view = lyricsView else { return }
        let now = CACurrentMediaTime()
        if playing && now - lastSync > 2 { syncPosition() }   // seek / drift theek karo
        let pos = currentPosition
        guard now - trackStartedAt >= Self.lyricsDelay,
              let lines = lyrics, let first = lines.first, pos >= first.time - 0.15 else {
            view.show(text, style: .title, progress: 0)
            return
        }
        let i = (lines.lastIndex { $0.time <= pos + 0.15 }) ?? 0
        let start = lines[i].time
        let end = i + 1 < lines.count ? lines[i + 1].time : start + 4
        view.show(lines[i].text, style: .lyric, progress: CGFloat((pos - start) / max(0.1, end - start)))
    }

    private func loadArtwork(trackID: String, retry: Int = 0) {
        let id = trackID.isEmpty ? Spotify.trackID : trackID
        guard !id.isEmpty, id != artTrackID || albumArt == nil else { return }
        // Gaana badalte hi kabhi purana URL aata hai — thodi der baad dobara pucho
        if retry == 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.loadArtwork(trackID: id, retry: 1) }
            return
        }
        Spotify.fetchArtwork(scriptURL: Spotify.artworkURL, trackID: id) { [weak self] img in
            DispatchQueue.main.async {
                guard let self, let img else { return }
                self.artTrackID = id
                self.albumArt = img
                self.updateUI()
            }
        }
    }

    private func placeholder(_ size: CGFloat) -> NSImage {
        NSImage(systemSymbolName: "music.note", accessibilityDescription: "Spotify") ?? NSImage()
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: id)
        switch id {
        case ID.me:
            item.view = imageButton(MY_ICON?.rounded(size: 30, radius: 15) ?? placeholder(30), size: 34,
                                    target: self, action: #selector(openMyLink))
        case ID.art:
            let b = imageButton(albumArt?.rounded(size: 30) ?? placeholder(30), size: 34,
                                target: self, action: #selector(openSpotify))
            artButton = b
            item.view = b
        case ID.prev:
            item.view = symbolButton("backward.fill", target: self, action: #selector(prev))
        case ID.play:
            let b = symbolButton(playing ? "pause.fill" : "play.fill", target: self, action: #selector(playPause))
            b.bezelColor = .systemGreen
            playButton = b
            item.view = b
        case ID.next:
            item.view = symbolButton("forward.fill", target: self, action: #selector(next))
        case ID.title:
            let v = LyricsView()
            v.widthAnchor.constraint(equalToConstant: 280).isActive = true
            v.heightAnchor.constraint(equalToConstant: 30).isActive = true
            lyricsView = v
            item.view = v
            item.visibilityPriority = .high
        case ID.viz:
            let v = VisualizerView(bars: 15)
            v.isPlaying = playing
            v.widthAnchor.constraint(equalToConstant: 110).isActive = true
            v.heightAnchor.constraint(equalToConstant: 30).isActive = true
            visualizer = v
            item.view = v
            item.visibilityPriority = .high
        default:
            return nil
        }
        return item
    }
}

// MARK: - App (menu bar icon + startup)

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = Controller()
    var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ n: Notification) {
        controller.start()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "Spotify Touch Bar")
        let menu = NSMenu()
        menu.addItem(withTitle: "Show Touch Bar controls", action: #selector(show), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Refresh", action: #selector(refresh), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
    }
    @objc func show() { controller.showBar() }
    @objc func refresh() { controller.refresh() }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
