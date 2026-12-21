import AppKit
import SwiftUI
import IOKit.ps
import Darwin

// MARK: - Now Playing (Apple Music / Spotify)

final class MediaModel: ObservableObject {
    enum Source: String {
        case music = "Music", spotify = "Spotify", web = "Spotify Web"
        var bundleID: String {
            switch self {
            case .music: return "com.apple.Music"
            case .spotify: return "com.spotify.client"
            case .web: return "com.google.Chrome"   // Spotify web player / Chrome web app
            }
        }
    }

    @Published var source: Source?
    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var playing = false
    @Published var artwork: NSImage?
    @Published var duration: Double = 0
    @Published var position: Double = 0
    @Published var positionStamp = Date()

    private let queue = DispatchQueue(label: "notchhub.media")
    private var artKey = ""
    private var poll: Timer?

    private struct Query {
        var state = "stopped", title = "", artist = "", album = "", artURL = ""
        var duration: Double = 0, position: Double = 0
    }

    init() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self, selector: #selector(onMusic(_:)), name: Notification.Name("com.apple.Music.playerInfo"), object: nil)
        dnc.addObserver(self, selector: #selector(onSpotify(_:)), name: Notification.Name("com.spotify.client.PlaybackStateChanged"), object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appQuit(_:)),
                                                          name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        poll = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in self?.sync() }
        sync()
    }

    func currentPosition(_ now: Date = Date()) -> Double {
        let p = playing ? position + now.timeIntervalSince(positionStamp) : position
        return duration > 0 ? min(max(0, p), duration) : max(0, p)
    }

    static func isRunning(_ s: Source) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: s.bundleID).isEmpty
    }

    static func isInstalled(_ s: Source) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: s.bundleID) != nil
    }

    func open(_ s: Source) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: s.bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc private func onMusic(_ n: Notification) { handle(.music, n.userInfo) }
    @objc private func onSpotify(_ n: Notification) { handle(.spotify, n.userInfo) }

    @objc private func appQuit(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == source?.bundleID else { return }
        clear()
    }

    // Instant updates broadcast by the player apps (no permission needed).
    private func handle(_ src: Source, _ info: [AnyHashable: Any]?) {
        guard let info else { return }
        let state = (info["Player State"] as? String) ?? ""
        if state == "Stopped" { if source == src { clear() }; return }
        let isPlaying = state == "Playing"
        if let cur = source, cur != src, playing, !isPlaying { return } // ignore a paused app while another plays
        source = src
        if let v = info["Name"] as? String { title = v }
        if let v = info["Artist"] as? String { artist = v }
        if let v = info["Album"] as? String { album = v }
        playing = isPlaying
        let durKey = src == .music ? "Total Time" : "Duration"
        if let ms = (info[durKey] as? NSNumber)?.doubleValue, ms > 0 { duration = ms / 1000 }
        if let p = (info["Playback Position"] as? NSNumber)?.doubleValue { position = p; positionStamp = Date() }
        sync()
    }

    // Full state, position and artwork via AppleScript — only for apps that are already running.
    func sync() {
        var order: [Source] = []
        if let s = source { order.append(s) }
        for s in [Source.spotify, .music, .web] where !order.contains(s) { order.append(s) }
        let running = order.filter { Self.isRunning($0) }
        guard !running.isEmpty else {
            if source != nil { clear() }
            return
        }
        let knownKey = artKey
        queue.async { [weak self] in
            // First running player that isn't stopped wins; otherwise report the first one as stopped.
            var picked: (Source, Query)?
            for s in running {
                guard let q = Self.query(s) else { continue }
                if q.state != "stopped" { picked = (s, q); break }
                if picked == nil { picked = (s, q) }
            }
            guard let (src, q) = picked else { return }
            let key = q.title + "|" + q.album
            let needArt = key != knownKey && q.state != "stopped"
            let art = needArt ? Self.artwork(src, url: q.artURL) : nil
            DispatchQueue.main.async {
                guard let self else { return }
                let isPlaying = q.state.lowercased().contains("playing")
                if q.state == "stopped" { if self.source == src || self.source == nil { self.clear() }; return }
                if let cur = self.source, cur != src, self.playing, !isPlaying { return }
                self.source = src
                self.title = q.title; self.artist = q.artist; self.album = q.album
                self.playing = isPlaying
                self.duration = q.duration
                self.position = q.position; self.positionStamp = Date()
                if needArt { self.artwork = art; self.artKey = key }
            }
        }
    }

    func playPause() {
        position = currentPosition(); positionStamp = Date()
        playing.toggle()
        command("playpause")
    }
    func next() { command("next track") }
    func previous() { command("previous track") }

    private func command(_ verb: String) {
        guard let s = source else { return }
        queue.async { [weak self] in
            if s == .web {
                let id = verb == "playpause" ? "control-button-playpause" : verb == "next track" ? "control-button-skip-forward" : "control-button-skip-back"
                if Self.webJS("(() => { const b = document.querySelector('[data-testid=\(id)]'); if (!b) return 'none'; b.click(); return 'ok'; })()") != "ok" {
                    // Chrome's "Allow JavaScript from Apple Events" is off: bring Spotify forward instead.
                    let app = URL(fileURLWithPath: NSHomeDirectory() + "/Applications/Chrome Apps.localized/Spotify.app")
                    DispatchQueue.main.async {
                        if FileManager.default.fileExists(atPath: app.path) { NSWorkspace.shared.openApplication(at: app, configuration: .init()) }
                        else { NSWorkspace.shared.open(URL(string: "https://open.spotify.com")!) }
                    }
                }
            } else {
                _ = Self.run("tell application \"\(s.rawValue)\" to \(verb)")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self?.sync() }
        }
    }

    private func clear() {
        source = nil; title = ""; artist = ""; album = ""
        playing = false; artwork = nil; artKey = ""; duration = 0; position = 0
    }

    private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var err: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&err)
        return err == nil ? result : nil
    }

    private static func query(_ s: Source) -> Query? {
        let script: String
        switch s {
        case .music:
            script = """
            tell application "Music"
              if player state is stopped then return {"stopped"}
              set t to current track
              set d to 0
              try
                set d to duration of t
              end try
              return {player state as text, name of t, artist of t, album of t, d, player position, ""}
            end tell
            """
        case .web:
            return webQuery()
        case .spotify:
            script = """
            tell application "Spotify"
              if player state is stopped then return {"stopped"}
              set t to current track
              return {player state as text, name of t, artist of t, album of t, (duration of t) / 1000, player position, artwork url of t}
            end tell
            """
        }
        guard let d = run(script) else { return nil }
        var q = Query()
        q.state = d.atIndex(1)?.stringValue ?? "stopped"
        guard d.numberOfItems >= 7 else { return q }
        q.title = d.atIndex(2)?.stringValue ?? ""
        q.artist = d.atIndex(3)?.stringValue ?? ""
        q.album = d.atIndex(4)?.stringValue ?? ""
        q.duration = d.atIndex(5)?.doubleValue ?? 0
        q.position = d.atIndex(6)?.doubleValue ?? 0
        q.artURL = d.atIndex(7)?.stringValue ?? ""
        return q
    }

    private static func artwork(_ s: Source, url: String) -> NSImage? {
        switch s {
        case .music:
            guard let d = run("tell application \"Music\" to get raw data of artwork 1 of current track") else { return nil }
            return NSImage(data: d.data)
        case .spotify, .web:
            guard let u = URL(string: url), u.scheme == "https", let data = try? Data(contentsOf: u) else { return nil }
            return NSImage(data: data)
        }
    }

    // MARK: Spotify web player (Chrome)

    /// Song and artist come from the Spotify tab's title ("Song • Artist"), play state from macOS Now Playing.
    private static func webQuery() -> Query? {
        if let q = webQueryJS() { return q }
        let script = """
        tell application "Google Chrome"
          repeat with w in windows
            repeat with t in tabs of w
              if URL of t contains "open.spotify.com" then return title of t
            end repeat
          end repeat
        end tell
        return ""
        """
        var q = Query()
        guard let title = run(script)?.stringValue else { return nil }
        let parts = title.components(separatedBy: " • ")
        guard parts.count >= 2, !parts[0].isEmpty else { return q } // no track loaded → stopped
        q.title = parts[0]
        q.artist = parts[1...].joined(separator: " • ")
        q.state = nowPlaying(["NP_MODE": "playing"]) == "1" ? "playing" : "paused"
        q.artURL = webArtworkURL(title: q.title, artist: q.artist)
        return q
    }

    /// Full state straight from the Spotify page. Needs Chrome's View → Developer → Allow JavaScript from Apple Events.
    private static func webQueryJS() -> Query? {
        let js = """
        (() => { const m = navigator.mediaSession && navigator.mediaSession.metadata;
          const q = s => { const e = document.querySelector('[data-testid=' + s + ']'); return e ? e.textContent : ''; };
          const b = document.querySelector('[data-testid=control-button-playpause]');
          const art = m && m.artwork && m.artwork.length ? m.artwork[m.artwork.length - 1].src : '';
          return JSON.stringify({ t: m ? m.title : '', a: m ? m.artist : '', al: m ? m.album : '', art: art,
            ps: navigator.mediaSession ? navigator.mediaSession.playbackState : '', label: b ? (b.getAttribute('aria-label') || '') : '',
            pos: q('playback-position'), dur: q('playback-duration') }); })()
        """
        guard let out = webJS(js), let d = out.data(using: .utf8),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: String] else { return nil }
        var q = Query()
        guard let t = j["t"], !t.isEmpty else { return q }
        q.title = t; q.artist = j["a"] ?? ""; q.album = j["al"] ?? ""; q.artURL = j["art"] ?? ""
        let playing = j["ps"] == "playing" || j["label"]?.lowercased() == "pause"
        q.state = playing ? "playing" : "paused"
        q.position = seconds(j["pos"] ?? "")
        let dur = j["dur"] ?? ""
        q.duration = dur.hasPrefix("-") ? q.position + seconds(String(dur.dropFirst())) : seconds(dur)
        return q
    }

    /// "3:07" or "1:02:03" → seconds.
    private static func seconds(_ s: String) -> Double {
        s.split(separator: ":").reduce(0) { $0 * 60 + (Double($1.trimmingCharacters(in: .whitespaces)) ?? 0) }
    }

    /// Runs JavaScript in the first open.spotify.com tab. nil if there's no tab or Chrome blocks it.
    private static func webJS(_ js: String) -> String? {
        let escaped = js.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Google Chrome"
          repeat with w in windows
            repeat with t in tabs of w
              if URL of t contains "open.spotify.com" then return execute t javascript "\(escaped)"
            end repeat
          end repeat
        end tell
        """
        return run(script)?.stringValue
    }

    private static var artCache: [String: String] = [:]

    /// Album art for the web player, found with Apple's public iTunes Search API (no account needed).
    private static func webArtworkURL(title: String, artist: String) -> String {
        let key = title + "|" + artist
        if let hit = artCache[key] { return hit }
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = [.init(name: "term", value: "\(title) \(artist)"), .init(name: "entity", value: "song"), .init(name: "limit", value: "1")]
        var found = ""
        if let u = c.url, let d = try? Data(contentsOf: u),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let r = (j["results"] as? [[String: Any]])?.first, let a = r["artworkUrl100"] as? String {
            found = a.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        }
        artCache[key] = found
        return found
    }

    /// Runs the bundled MediaRemote helper through the system Perl (see Helpers/nowplaying.m).
    private static func nowPlaying(_ env: [String: String]) -> String {
        guard let lib = Bundle.main.path(forResource: "nowplaying", ofType: "dylib") else { return "" }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", "use DynaLoader; DynaLoader::dl_load_file($ARGV[0], 0);", lib]
        p.environment = env
        let out = Pipe(); p.standardOutput = out; p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let deadline = Date().addingTimeInterval(3)
        while p.isRunning && Date() < deadline { usleep(20_000) }
        if p.isRunning { p.terminate(); return "" }
        return String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

// MARK: - File Shelf

final class ShelfModel: ObservableObject {
    @Published private(set) var items: [URL] = []
    private let key = "shelf.paths"

    init() {
        items = (UserDefaults.standard.stringArray(forKey: key) ?? []).map { URL(fileURLWithPath: $0) }
        prune()
    }

    func add(_ urls: [URL]) {
        for u in urls.map(\.standardizedFileURL) where u.isFileURL && !items.contains(u) { items.append(u) }
        save()
    }
    func remove(_ u: URL) { items.removeAll { $0 == u }; save() }
    func clear() { items.removeAll(); save() }
    func prune() {
        let kept = items.filter { FileManager.default.fileExists(atPath: $0.path) }
        if kept.count != items.count { items = kept; save() }
    }
    func airDrop(_ urls: [URL]) { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: urls) }
    func reveal(_ urls: [URL]) { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    func open(_ u: URL) { NSWorkspace.shared.open(u) }
    private func save() { UserDefaults.standard.set(items.map(\.path), forKey: key) }
}

// MARK: - Clipboard history (in memory only)

struct ClipItem: Identifiable {
    enum Kind { case text, link, image, files }
    let id = UUID()
    let kind: Kind
    var text = ""
    var image: NSImage?
    var files: [URL] = []
    let date = Date()

    var preview: String {
        switch kind {
        case .text, .link:
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines).joined(separator: " ")
        case .image:
            guard let s = image?.size else { return "Image" }
            return "Image · \(Int(s.width))×\(Int(s.height))"
        case .files:
            return files.count == 1 ? files[0].lastPathComponent : "\(files.count) files"
        }
    }
    var icon: String {
        switch kind {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .image: return "photo"
        case .files: return "doc"
        }
    }
    var dedupeKey: String? {
        switch kind {
        case .text, .link: return "t:" + text
        case .files: return "f:" + files.map(\.path).joined(separator: "|")
        case .image: return nil
        }
    }
}

final class ClipboardModel: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    @Published var justCopied: UUID?
    private var lastCount = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let limit = 20
    // Password managers and other apps mark sensitive data with these types; never record them.
    private let skipTypes: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                                          "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"]

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.poll() }
    }

    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastCount else { return }
        lastCount = pb.changeCount
        let types = pb.types ?? []
        if types.contains(where: { skipTypes.contains($0.rawValue) }) { return }

        var item: ClipItem?
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            item = ClipItem(kind: .files, files: urls)
        } else if let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            let isLink = !t.contains(" ") && !t.contains("\n") && (URL(string: t)?.scheme?.hasPrefix("http") ?? false)
            item = ClipItem(kind: isLink ? .link : .text, text: s)
        } else if let img = NSImage(pasteboard: pb) {
            item = ClipItem(kind: .image, image: img)
        }
        guard let item else { return }
        if let k = item.dedupeKey { items.removeAll { $0.dedupeKey == k } }
        items.insert(item, at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
    }

    func copy(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .text, .link: pb.setString(item.text, forType: .string)
        case .image: if let img = item.image { pb.writeObjects([img]) }
        case .files: pb.writeObjects(item.files as [NSURL])
        }
        lastCount = pb.changeCount
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            let moved = items.remove(at: i)
            items.insert(moved, at: 0)
        }
        justCopied = item.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.justCopied == item.id { self?.justCopied = nil }
        }
    }

    func clear() { items.removeAll() }
}

// MARK: - Focus timer

final class FocusTimerModel: ObservableObject {
    enum Mode: String { case focus = "Focus", rest = "Break" }

    @Published var mode: Mode = .focus
    @Published var duration: TimeInterval = 25 * 60
    @Published var endDate: Date?
    @Published var pausedRemaining: TimeInterval?
    @Published var finished = false
    @Published var completedToday = 0
    var onFinish: (() -> Void)?
    private var ticker: Timer?

    private var todayKey: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return "timer.done." + f.string(from: Date())
    }

    init() { completedToday = UserDefaults.standard.integer(forKey: todayKey) }

    var isRunning: Bool { endDate != nil }
    var isActive: Bool { endDate != nil || pausedRemaining != nil }

    func remaining(_ now: Date = Date()) -> TimeInterval {
        if let e = endDate { return max(0, e.timeIntervalSince(now)) }
        return pausedRemaining ?? (finished ? 0 : duration)
    }
    func progress(_ now: Date = Date()) -> Double { duration > 0 ? remaining(now) / duration : 0 }

    func start(minutes: Double, mode: Mode) {
        self.mode = mode
        duration = minutes * 60
        finished = false
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(duration)
        startTicker()
    }

    func toggle() {
        if isRunning { pause() }
        else if pausedRemaining != nil { resume() }
        else { start(minutes: duration / 60, mode: mode) }
    }

    func pause() {
        pausedRemaining = remaining(); endDate = nil
        ticker?.invalidate()
    }

    func resume() {
        guard let r = pausedRemaining else { return }
        endDate = Date().addingTimeInterval(r); pausedRemaining = nil
        startTicker()
    }

    func reset() {
        endDate = nil; pausedRemaining = nil; finished = false
        ticker?.invalidate()
    }

    func addFiveMinutes() {
        duration += 300
        if let e = endDate { endDate = e.addingTimeInterval(300) }
        else if let r = pausedRemaining { pausedRemaining = r + 300 }
    }

    private func startTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        objectWillChange.send()
        if let e = endDate, e <= Date() { finish() }
    }

    private func finish() {
        ticker?.invalidate()
        endDate = nil; pausedRemaining = nil; finished = true
        if mode == .focus {
            completedToday = UserDefaults.standard.integer(forKey: todayKey) + 1
            UserDefaults.standard.set(completedToday, forKey: todayKey)
        }
        NSSound(named: NSSound.Name("Glass"))?.play()
        onFinish?()
    }
}

// MARK: - System stats

final class SystemModel: ObservableObject {
    @Published var battery: Int?
    @Published var charging = false
    @Published var onAC = true
    @Published var batteryMinutes: Int?
    @Published var cpu: Double = 0
    @Published var cpuHistory: [Double] = []
    @Published var memUsed: Double = 0
    @Published var memTotal = Double(ProcessInfo.processInfo.physicalMemory)
    @Published var down: Double = 0
    @Published var up: Double = 0
    @Published var diskFree: Int64 = 0
    @Published var diskTotal: Int64 = 0

    var lowBattery: Bool { (battery ?? 100) <= 15 && !onAC }

    private let host = mach_host_self()
    private var prevTicks: (UInt32, UInt32, UInt32, UInt32)?
    private var netPrev: [String: (UInt32, UInt32)] = [:]
    private var netStamp: Date?
    private var timer: Timer?
    private var tickCount = 0

    init() {
        update()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.update() }
    }

    private func update() {
        readBattery(); readCPU(); readMemory(); readNetwork()
        if tickCount % 15 == 0 { readDisk() }
        tickCount += 1
    }

    private func readBattery() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any],
                  let cur = d["Current Capacity"] as? Int, let max = d["Max Capacity"] as? Int, max > 0 else { continue }
            battery = Int((Double(cur) / Double(max) * 100).rounded())
            charging = d["Is Charging"] as? Bool ?? false
            onAC = (d["Power Source State"] as? String) == "AC Power"
            let key = charging ? "Time to Full Charge" : "Time to Empty"
            let mins = d[key] as? Int ?? -1
            batteryMinutes = mins > 0 ? mins : nil
            return
        }
    }

    private func readCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return }
        let t = info.cpu_ticks // user, system, idle, nice
        if let p = prevTicks {
            let user = Double(t.0 &- p.0), sys = Double(t.1 &- p.1), idle = Double(t.2 &- p.2), nice = Double(t.3 &- p.3)
            let total = user + sys + idle + nice
            if total > 0 {
                cpu = (user + sys + nice) / total
                cpuHistory.append(cpu)
                if cpuHistory.count > 30 { cpuHistory.removeFirst(cpuHistory.count - 30) }
            }
        }
        prevTicks = (t.0, t.1, t.2, t.3)
    }

    private func readMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return }
        let page = Double(getpagesize())
        // Same formula as Activity Monitor's "Memory Used": app memory + wired + compressed.
        let app = Double(stats.internal_page_count) - Double(stats.purgeable_count)
        memUsed = (app + Double(stats.wire_count) + Double(stats.compressor_page_count)) * page
    }

    private func readNetwork() {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return }
        defer { freeifaddrs(ifap) }
        var cur: [String: (UInt32, UInt32)] = [:]
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = p {
            p = ifa.pointee.ifa_next
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.pointee.ifa_data else { continue }
            let name = String(cString: ifa.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue } // Wi-Fi / Ethernet only (avoids double-counting VPNs)
            let d = data.assumingMemoryBound(to: if_data.self).pointee
            cur[name] = (d.ifi_ibytes, d.ifi_obytes)
        }
        let now = Date()
        if let t = netStamp {
            let dt = max(0.5, now.timeIntervalSince(t))
            var din: UInt64 = 0, dout: UInt64 = 0
            for (k, v) in cur {
                if let o = netPrev[k] { din += UInt64(v.0 &- o.0); dout += UInt64(v.1 &- o.1) }
            }
            down = Double(din) / dt; up = Double(dout) / dt
        }
        netPrev = cur; netStamp = now
    }

    private func readDisk() {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return }
        diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
        diskTotal = Int64(v.volumeTotalCapacity ?? 0)
    }
}
