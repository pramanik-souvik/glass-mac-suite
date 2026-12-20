import AppKit
import SwiftUI

// MARK: - Result model

enum ResultIcon {
    case file(URL)                 // real app / file icon
    case symbol(String, Color)     // SF Symbol in a tinted tile
}

struct ResultItem: Identifiable {
    let id = UUID()
    var title: String
    var subtitle: String
    var icon: ResultIcon
    var hint: String = "Open"
    var score: Double
    var group: String
    var confirm: String? = nil            // set → first ↩ asks, second ↩ runs
    var action: () -> Void
    var altHint: String? = nil            // shown for ⌘↩
    var altAction: (() -> Void)? = nil
}

// MARK: - Fuzzy matching

func fuzzyScore(_ query: String, _ target: String) -> Double? {
    let q = query.lowercased(), t = target.lowercased()
    guard !q.isEmpty else { return nil }
    if t == q { return 1000 }
    if t.hasPrefix(q) { return 850 - Double(t.count - q.count) }
    let words = t.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "." || $0 == "_" })
    if words.contains(where: { $0.hasPrefix(q) }) { return 700 - Double(t.count - q.count) }
    let initials = String(words.compactMap(\.first))
    if initials.hasPrefix(q) { return 650 }
    if t.contains(q) { return 500 - Double(t.count - q.count) }
    // Subsequence ("vsc" → "Visual Studio Code"), penalising gaps.
    var gaps = 0, ti = t.startIndex, last: String.Index?
    for ch in q {
        guard let found = t[ti...].firstIndex(of: ch) else { return nil }
        if let l = last { gaps += t.distance(from: l, to: found) - 1 }
        last = found
        ti = t.index(after: found)
    }
    return max(50, 300 - Double(gaps) * 8)
}

// MARK: - Calculator (safe recursive-descent parser)

struct Calculator {
    private var chars: [Character] = []
    private var i = 0

    static func evaluate(_ input: String) -> Double? {
        var s = input.lowercased()
            .replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: #"(\d)\s*x\s*(\d)"#, with: "$1*$2", options: .regularExpression)
        // "15% of 2400" → 15/100*2400
        if let r = s.range(of: #"^\s*([\d.]+)\s*%\s*of\s*(.+)$"#, options: .regularExpression) {
            let parts = s[r].components(separatedBy: "of")
            if parts.count == 2 { s = "(\(parts[0].replacingOccurrences(of: "%", with: "")))/100*(\(parts[1]))" }
        }
        guard s.contains(where: \.isNumber) || s.contains("pi") else { return nil }
        var c = Calculator()
        c.chars = Array(s.filter { !$0.isWhitespace })
        guard !c.chars.isEmpty, let v = c.expr(), c.i == c.chars.count, v.isFinite else { return nil }
        // Only treat as maths if there was actually something to compute.
        let hasOp = s.contains(where: { "+-*/^%()".contains($0) }) || s.range(of: "[a-z]", options: .regularExpression) != nil
        return hasOp ? v : nil
    }

    private var peek: Character? { i < chars.count ? chars[i] : nil }

    private mutating func expr() -> Double? {
        guard var v = term() else { return nil }
        while let c = peek, c == "+" || c == "-" {
            i += 1
            guard let r = term() else { return nil }
            v = c == "+" ? v + r : v - r
        }
        return v
    }

    private mutating func term() -> Double? {
        guard var v = power() else { return nil }
        while let c = peek, c == "*" || c == "/" || c == "%" {
            i += 1
            guard let r = power() else { return nil }
            switch c {
            case "*": v *= r
            case "/": v /= r
            default: v = v.truncatingRemainder(dividingBy: r)
            }
        }
        return v
    }

    private mutating func power() -> Double? {
        guard let base = unary() else { return nil }
        if peek == "^" {
            i += 1
            guard let e = power() else { return nil }
            return pow(base, e)
        }
        return base
    }

    private mutating func unary() -> Double? {
        if peek == "-" { i += 1; return unary().map { -$0 } }
        if peek == "+" { i += 1; return unary() }
        return primary()
    }

    private mutating func primary() -> Double? {
        guard let c = peek else { return nil }
        if c == "(" {
            i += 1
            let v = expr()
            guard peek == ")" else { return nil }
            i += 1
            return v
        }
        if c.isNumber || c == "." {
            var s = ""
            while let d = peek, d.isNumber || d == "." { s.append(d); i += 1 }
            return Double(s)
        }
        if c.isLetter {
            var name = ""
            while let d = peek, d.isLetter { name.append(d); i += 1 }
            switch name {
            case "pi": return .pi
            case "e": return M_E
            default: break
            }
            guard peek == "(" else { return nil }
            i += 1
            guard let a = expr(), peek == ")" else { return nil }
            i += 1
            switch name {
            case "sqrt": return sqrt(a)
            case "sin": return sin(a)
            case "cos": return cos(a)
            case "tan": return tan(a)
            case "log": return log10(a)
            case "ln": return log(a)
            case "abs": return abs(a)
            case "round": return a.rounded()
            default: return nil
            }
        }
        return nil
    }
}

func formatNumber(_ v: Double) -> String {
    if v == v.rounded(), abs(v) < 1e15 { return String(format: "%.0f", v) }
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.usesGroupingSeparator = false
    f.maximumSignificantDigits = 10
    return f.string(from: NSNumber(value: v)) ?? "\(v)"
}

func formatPretty(_ v: Double, maxFraction: Int = 4) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.maximumFractionDigits = abs(v) >= 100 ? 2 : maxFraction
    return f.string(from: NSNumber(value: v)) ?? "\(v)"
}

// MARK: - Units & currency

enum Converter {
    static let units: [String: Dimension] = {
        var m: [String: Dimension] = [:]
        func add(_ u: Dimension, _ names: String...) { for n in names { m[n] = u } }
        add(UnitLength.millimeters, "mm", "millimeter", "millimeters")
        add(UnitLength.centimeters, "cm", "centimeter", "centimeters")
        add(UnitLength.meters, "m", "meter", "meters", "metre", "metres")
        add(UnitLength.kilometers, "km", "kilometer", "kilometers", "kms")
        add(UnitLength.inches, "in", "inch", "inches", "\"")
        add(UnitLength.feet, "ft", "foot", "feet", "'")
        add(UnitLength.yards, "yd", "yard", "yards")
        add(UnitLength.miles, "mi", "mile", "miles")
        add(UnitMass.milligrams, "mg")
        add(UnitMass.grams, "g", "gram", "grams")
        add(UnitMass.kilograms, "kg", "kilo", "kilos", "kilogram", "kilograms")
        add(UnitMass.pounds, "lb", "lbs", "pound", "pounds")
        add(UnitMass.ounces, "oz", "ounce", "ounces")
        add(UnitMass.metricTons, "t", "ton", "tons", "tonne", "tonnes")
        add(UnitTemperature.celsius, "c", "°c", "celsius")
        add(UnitTemperature.fahrenheit, "f", "°f", "fahrenheit")
        add(UnitTemperature.kelvin, "k", "kelvin")
        add(UnitVolume.milliliters, "ml", "milliliter", "milliliters")
        add(UnitVolume.liters, "l", "liter", "liters", "litre", "litres")
        add(UnitVolume.gallons, "gal", "gallon", "gallons")
        add(UnitVolume.cups, "cup", "cups")
        add(UnitVolume.fluidOunces, "floz", "fl oz")
        add(UnitVolume.tablespoons, "tbsp")
        add(UnitVolume.teaspoons, "tsp")
        add(UnitSpeed.kilometersPerHour, "kmh", "km/h", "kph")
        add(UnitSpeed.milesPerHour, "mph")
        add(UnitSpeed.metersPerSecond, "m/s", "mps")
        add(UnitSpeed.knots, "kn", "knot", "knots")
        add(UnitDuration.seconds, "s", "sec", "secs", "second", "seconds")
        add(UnitDuration.minutes, "min", "mins", "minute", "minutes")
        add(UnitDuration.hours, "h", "hr", "hrs", "hour", "hours")
        add(UnitInformationStorage.bytes, "b", "byte", "bytes")
        add(UnitInformationStorage.kilobytes, "kb")
        add(UnitInformationStorage.megabytes, "mb")
        add(UnitInformationStorage.gigabytes, "gb")
        add(UnitInformationStorage.terabytes, "tb")
        add(UnitArea.squareMeters, "m2", "sqm")
        add(UnitArea.squareKilometers, "km2")
        add(UnitArea.squareFeet, "ft2", "sqft")
        add(UnitArea.acres, "acre", "acres")
        add(UnitArea.hectares, "ha", "hectare", "hectares")
        return m
    }()

    static let currencyAliases: [String: String] = [
        "$": "USD", "dollar": "USD", "dollars": "USD", "€": "EUR", "euro": "EUR", "euros": "EUR",
        "₹": "INR", "rs": "INR", "rupee": "INR", "rupees": "INR", "£": "GBP", "pound sterling": "GBP",
        "¥": "JPY", "yen": "JPY", "yuan": "CNY", "dirham": "AED",
    ]

    /// Parses "10 km to mi", "50 usd in inr", "100f to c".
    static func parse(_ q: String) -> (Double, String, String)? {
        let pattern = #"^\s*(-?[\d.,]+)\s*(.+?)\s+(?:to|in|into|as|=)\s+(.+?)\s*$"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = re.firstMatch(in: q, range: NSRange(q.startIndex..., in: q)), m.numberOfRanges == 4,
              let r1 = Range(m.range(at: 1), in: q), let r2 = Range(m.range(at: 2), in: q), let r3 = Range(m.range(at: 3), in: q),
              let v = Double(q[r1].replacingOccurrences(of: ",", with: "")) else { return nil }
        return (v, q[r2].lowercased(), q[r3].lowercased())
    }

    static func convertUnits(_ q: String) -> (String, String)? {
        guard let (v, a, b) = parse(q), let ua = units[a], let ub = units[b], type(of: ua) == type(of: ub) else { return nil }
        let out = Measurement(value: v, unit: ua).converted(to: ub).value
        return (formatPretty(out), "\(formatPretty(v)) \(a) = \(formatPretty(out)) \(b)")
    }

    static func currencyCode(_ s: String) -> String? {
        if let c = currencyAliases[s] { return c }
        let up = s.uppercased()
        return up.count == 3 && up.allSatisfy(\.isLetter) ? up : nil
    }
}

final class CurrencyRates {
    private(set) var rates: [String: Double] = [:]
    private(set) var updated: Date?
    private var loading = false

    init() {
        if let d = UserDefaults.standard.dictionary(forKey: "fx.rates") as? [String: Double] { rates = d }
        updated = UserDefaults.standard.object(forKey: "fx.updated") as? Date
        refreshIfStale()
    }

    func refreshIfStale() {
        if let u = updated, -u.timeIntervalSinceNow < 12 * 3600, !rates.isEmpty { return }
        guard !loading, let url = URL(string: "https://open.er-api.com/v6/latest/USD") else { return }
        loading = true
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            defer { self?.loading = false }
            guard let data, let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let r = j["rates"] as? [String: Double], !r.isEmpty else { return }
            DispatchQueue.main.async {
                self?.rates = r
                self?.updated = Date()
                UserDefaults.standard.set(r, forKey: "fx.rates")
                UserDefaults.standard.set(Date(), forKey: "fx.updated")
            }
        }.resume()
    }

    func convert(_ q: String) -> (String, String)? {
        guard let (v, a, b) = Converter.parse(q), let ca = Converter.currencyCode(a), let cb = Converter.currencyCode(b),
              let ra = rates[ca], let rb = rates[cb] else { return nil }
        let out = v / ra * rb
        return (formatPretty(out, maxFraction: 2), "\(formatPretty(v)) \(ca) = \(formatPretty(out, maxFraction: 2)) \(cb)")
    }
}

// MARK: - App index

struct AppEntry { let name: String; let url: URL }

final class AppIndex {
    private(set) var apps: [AppEntry] = []
    private let queue = DispatchQueue(label: "glassbar.apps", qos: .utility)

    init() {
        rebuild()
        Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in self?.rebuild() }
    }

    func rebuild() {
        queue.async { [weak self] in
            let fm = FileManager.default
            let roots = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                         NSHomeDirectory() + "/Applications", "/System/Library/CoreServices/Applications"]
            var seen = Set<String>(), out: [AppEntry] = []
            for root in roots {
                guard let items = try? fm.contentsOfDirectory(atPath: root) else { continue }
                for item in items where item.hasSuffix(".app") {
                    let path = root + "/" + item
                    guard seen.insert(path).inserted else { continue }
                    let name = fm.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
                    out.append(AppEntry(name: name, url: URL(fileURLWithPath: path)))
                }
            }
            out.append(AppEntry(name: "Finder", url: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")))
            DispatchQueue.main.async { self?.apps = out }
        }
    }
}

// MARK: - Clipboard history (in memory only)

final class ClipHistory {
    private(set) var items: [(text: String, date: Date)] = []
    private var last = NSPasteboard.general.changeCount
    private let skip: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
                                     "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"]
    init() {
        Timer.scheduledTimer(withTimeInterval: 0.7, repeats: true) { [weak self] _ in self?.poll() }
    }
    private func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != last else { return }
        last = pb.changeCount
        if (pb.types ?? []).contains(where: { skip.contains($0.rawValue) }) { return }
        guard let s = pb.string(forType: .string), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        items.removeAll { $0.text == s }
        items.insert((s, Date()), at: 0)
        if items.count > 50 { items.removeLast() }
    }
    func copy(_ s: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(s, forType: .string)
    }
}

// MARK: - Quick actions

enum Shell {
    @discardableResult
    static func run(_ path: String, _ args: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        do { try p.run(); return true } catch { return false }
    }
    static func appleScript(_ src: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: src)?.executeAndReturnError(&err)
        }
    }
    static func lockScreen() {
        // Same private call the system lock menu item uses; falls back to sleeping the display.
        if let h = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let sym = dlsym(h, "SACLockScreenImmediate") {
            typealias Fn = @convention(c) () -> Int32
            _ = unsafeBitCast(sym, to: Fn.self)()
        } else {
            run("/usr/bin/pmset", ["displaysleepnow"])
        }
    }
}

struct QuickAction {
    let title: String
    let keywords: String
    let symbol: String
    let color: Color
    var confirm: String? = nil
    let run: () -> Void
}

/// Asks Core (the desktop launcher) to switch Mac modes.
func setMode(_ mode: String) {
    DistributedNotificationCenter.default().postNotificationName(Notification.Name("local.core.setMode"), object: mode,
                                                                 userInfo: nil, deliverImmediately: true)
}

func makeQuickActions() -> [QuickAction] {
    func settings(_ title: String, _ pane: String, _ symbol: String, _ kw: String) -> QuickAction {
        QuickAction(title: "\(title) Settings", keywords: "settings preferences \(kw)", symbol: symbol, color: .gray) {
            if let u = URL(string: "x-apple.systempreferences:\(pane)") { NSWorkspace.shared.open(u) }
        }
    }
    return [
        QuickAction(title: "Toggle Dark Mode", keywords: "dark light mode appearance theme", symbol: "circle.lefthalf.filled", color: .indigo) {
            Shell.appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
        },
        QuickAction(title: "Lock Screen", keywords: "lock screen away", symbol: "lock.fill", color: .blue) { Shell.lockScreen() },
        QuickAction(title: "Sleep", keywords: "sleep suspend", symbol: "moon.fill", color: .purple) {
            Shell.run("/usr/bin/pmset", ["sleepnow"])
        },
        QuickAction(title: "Sleep Display", keywords: "display screen off sleep", symbol: "display", color: .purple) {
            Shell.run("/usr/bin/pmset", ["displaysleepnow"])
        },
        QuickAction(title: "Screen Saver", keywords: "screensaver screen saver", symbol: "sparkles.tv", color: .teal) {
            Shell.run("/usr/bin/open", ["-a", "ScreenSaverEngine"])
        },
        QuickAction(title: "Empty Trash", keywords: "empty trash bin delete", symbol: "trash.fill", color: .red,
                    confirm: "Press ↩ again to permanently empty the Trash") {
            Shell.appleScript("tell application \"Finder\" to empty trash")
        },
        QuickAction(title: "Wi-Fi On", keywords: "wifi wi-fi wireless on enable", symbol: "wifi", color: .blue) {
            Shell.run("/usr/sbin/networksetup", ["-setairportpower", "en0", "on"])
        },
        QuickAction(title: "Wi-Fi Off", keywords: "wifi wi-fi wireless off disable", symbol: "wifi.slash", color: .gray) {
            Shell.run("/usr/sbin/networksetup", ["-setairportpower", "en0", "off"])
        },
        QuickAction(title: "Show Hidden Files", keywords: "hidden files dotfiles show finder", symbol: "eye", color: .orange) {
            Shell.run("/usr/bin/defaults", ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", "true"])
            Shell.run("/usr/bin/killall", ["Finder"])
        },
        QuickAction(title: "Hide Hidden Files", keywords: "hidden files dotfiles hide finder", symbol: "eye.slash", color: .orange) {
            Shell.run("/usr/bin/defaults", ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", "false"])
            Shell.run("/usr/bin/killall", ["Finder"])
        },
        QuickAction(title: "Restart", keywords: "restart reboot", symbol: "arrow.clockwise", color: .orange,
                    confirm: "Press ↩ again to restart your Mac") {
            Shell.appleScript("tell application \"System Events\" to restart")
        },
        QuickAction(title: "Shut Down", keywords: "shut down shutdown power off", symbol: "power", color: .red,
                    confirm: "Press ↩ again to shut down your Mac") {
            Shell.appleScript("tell application \"System Events\" to shut down")
        },
        settings("Wi-Fi", "com.apple.wifi-settings-extension", "wifi.circle", "wifi network"),
        settings("Bluetooth", "com.apple.BluetoothSettings", "dot.radiowaves.left.and.right", "bluetooth"),
        settings("Displays", "com.apple.Displays-Settings.extension", "display", "display monitor resolution"),
        settings("Sound", "com.apple.Sound-Settings.extension", "speaker.wave.2.fill", "sound audio volume"),
        settings("Battery", "com.apple.Battery-Settings.extension", "battery.75percent", "battery power"),
        settings("Appearance", "com.apple.Appearance-Settings.extension", "paintpalette", "appearance theme glass"),
        settings("Desktop & Dock", "com.apple.Desktop-Settings.extension", "dock.rectangle", "desktop dock"),
        settings("Keyboard", "com.apple.Keyboard-Settings.extension", "keyboard", "keyboard shortcuts"),
        QuickAction(title: "Study Mode", keywords: "study focus learn mode", symbol: "book.fill", color: .blue) { setMode("study") },
        QuickAction(title: "Chill Mode", keywords: "chill relax fun mode", symbol: "moon.stars.fill", color: .purple) { setMode("chill") },
        QuickAction(title: "Code & Write Mode", keywords: "code coding write writing paper work mode", symbol: "chevron.left.forwardslash.chevron.right", color: .orange) { setMode("code") },
        QuickAction(title: "Quit Glass Bar", keywords: "quit glass bar exit", symbol: "xmark.circle", color: .gray) {
            NSApp.terminate(nil)
        },
    ]
}

// MARK: - Search engine

final class SearchEngine: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { update() } } }
    @Published private(set) var results: [ResultItem] = []
    @Published var selected = 0
    @Published var confirming: UUID?
    var onClose: (() -> Void)?

    private let apps = AppIndex()
    private let clips = ClipHistory()
    private let fx = CurrencyRates()
    private let actions = makeQuickActions()
    private var fileQuery: NSMetadataQuery?
    private var fileResults: [ResultItem] = []
    private var fileDebounce: DispatchWorkItem?
    private var usage: [String: Int] = UserDefaults.standard.dictionary(forKey: "usage") as? [String: Int] ?? [:]

    init() {
        NotificationCenter.default.addObserver(self, selector: #selector(filesUpdated),
                                               name: .NSMetadataQueryDidFinishGathering, object: nil)
    }

    func reset() {
        query = ""
        results = []
        selected = 0
        confirming = nil
        fx.refreshIfStale()
    }

    private func bump(_ key: String) {
        usage[key, default: 0] += 1
        UserDefaults.standard.set(usage, forKey: "usage")
    }

    private func update() {
        confirming = nil
        let q = query.trimmingCharacters(in: .whitespaces)
        fileResults = []
        guard !q.isEmpty else { results = []; selected = 0; stopFiles(); return }
        results = compute(q)
        selected = 0
        scheduleFileSearch(q)
    }

    private func compute(_ q: String) -> [ResultItem] {
        var out: [ResultItem] = []
        let lower = q.lowercased()

        // Maths, units, currency → shown first.
        if let v = Calculator.evaluate(q) {
            let s = formatNumber(v)
            out.append(ResultItem(title: s, subtitle: "\(q) =", icon: .symbol("equal", .orange), hint: "Copy",
                                  score: 5000, group: "Calculator", action: { [weak self] in self?.clips.copy(s) }))
        }
        if let (value, line) = Converter.convertUnits(q) {
            out.append(ResultItem(title: line, subtitle: "Unit conversion", icon: .symbol("ruler", .teal), hint: "Copy",
                                  score: 5000, group: "Convert", action: { [weak self] in self?.clips.copy(value) }))
        }
        if let (value, line) = fx.convert(q) {
            let age = fx.updated.map { "rates from " + RelativeDateTimeFormatter().localizedString(for: $0, relativeTo: Date()) } ?? ""
            out.append(ResultItem(title: line, subtitle: "Currency · \(age)", icon: .symbol("dollarsign.arrow.circlepath", .green),
                                  hint: "Copy", score: 5000, group: "Convert", action: { [weak self] in self?.clips.copy(value) }))
        }

        // "quit <app>"
        if lower.hasPrefix("quit ") {
            let name = String(lower.dropFirst(5))
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                guard let n = app.localizedName, let sc = fuzzyScore(name, n), let url = app.bundleURL else { continue }
                out.append(ResultItem(title: "Quit \(n)", subtitle: "Running app", icon: .file(url), hint: "Quit",
                                      score: 3000 + sc, group: "Actions", action: { app.terminate() }))
            }
        }

        // Apps
        for a in apps.apps {
            guard let sc = fuzzyScore(q, a.name) else { continue }
            let boost = Double(min(usage["app:" + a.url.path] ?? 0, 20)) * 15
            out.append(ResultItem(title: a.name, subtitle: "Application", icon: .file(a.url), score: 2000 + sc + boost, group: "Apps",
                                  action: { [weak self] in
                                      self?.bump("app:" + a.url.path)
                                      NSWorkspace.shared.openApplication(at: a.url, configuration: NSWorkspace.OpenConfiguration())
                                  },
                                  altHint: "Show in Finder", altAction: { NSWorkspace.shared.activateFileViewerSelecting([a.url]) }))
        }

        // Quick actions
        for qa in actions {
            let sc = max(fuzzyScore(q, qa.title) ?? 0, (fuzzyScore(q, qa.keywords) ?? 0) * 0.9)
            guard sc >= 300 else { continue }
            let boost = Double(min(usage["act:" + qa.title] ?? 0, 20)) * 15
            out.append(ResultItem(title: qa.title, subtitle: "Quick action", icon: .symbol(qa.symbol, qa.color), hint: "Run",
                                  score: 1500 + sc + boost, group: "Actions", confirm: qa.confirm,
                                  action: { [weak self] in self?.bump("act:" + qa.title); qa.run() }))
        }

        // Clipboard ("clip foo" searches only the clipboard)
        let clipQuery = lower.hasPrefix("clip ") ? String(q.dropFirst(5)) : q
        let clipOnly = lower.hasPrefix("clip ") || lower == "clip"
        var clipCount = 0
        for c in clips.items where clipCount < (clipOnly ? 12 : 3) {
            let matches = clipOnly && clipQuery.isEmpty || c.text.localizedCaseInsensitiveContains(clipQuery)
            guard matches else { continue }
            clipCount += 1
            let preview = c.text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines).joined(separator: " ")
            out.append(ResultItem(title: String(preview.prefix(120)), subtitle: "Copied " + RelativeDateTimeFormatter().localizedString(for: c.date, relativeTo: Date()),
                                  icon: .symbol("doc.on.clipboard", .pink), hint: "Copy",
                                  score: clipOnly ? 4000 - Double(clipCount) : 900 - Double(clipCount), group: "Clipboard",
                                  action: { [weak self] in self?.clips.copy(c.text) }))
        }

        // Web: URL or search (always last).
        if let url = Self.urlFrom(q) {
            out.append(ResultItem(title: "Open \(url.host ?? q)", subtitle: url.absoluteString, icon: .symbol("safari", .blue),
                                  score: 4500, group: "Web", action: { NSWorkspace.shared.open(url) }))
        }
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        if let g = URL(string: "https://www.google.com/search?q=\(enc)") {
            out.append(ResultItem(title: "Search Google for “\(q)”", subtitle: "Web search", icon: .symbol("magnifyingglass", .blue),
                                  score: 10, group: "Web", action: { NSWorkspace.shared.open(g) },
                                  altHint: "Search YouTube", altAction: {
                                      if let y = URL(string: "https://www.youtube.com/results?search_query=\(enc)") { NSWorkspace.shared.open(y) }
                                  }))
        }
        return Array(out.sorted { $0.score > $1.score }.prefix(40))
    }

    static func urlFrom(_ q: String) -> URL? {
        guard !q.contains(" ") else { return nil }
        if q.hasPrefix("http://") || q.hasPrefix("https://") { return URL(string: q) }
        let tlds = [".com", ".org", ".net", ".io", ".dev", ".app", ".ai", ".in", ".co", ".edu", ".gov", ".me"]
        if tlds.contains(where: { q.lowercased().hasSuffix($0) || q.lowercased().contains($0 + "/") }) { return URL(string: "https://" + q) }
        return nil
    }

    // MARK: Files via Spotlight

    private func scheduleFileSearch(_ q: String) {
        fileDebounce?.cancel()
        guard q.count >= 2, Calculator.evaluate(q) == nil else { stopFiles(); return }
        let work = DispatchWorkItem { [weak self] in self?.startFiles(q) }
        fileDebounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func startFiles(_ q: String) {
        stopFiles()
        let mq = NSMetadataQuery()
        let escaped = q.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "'", with: "")
        mq.predicate = NSPredicate(format: "kMDItemFSName LIKE[cd] %@ AND NOT (kMDItemContentType == 'com.apple.application-bundle')", "*\(escaped)*")
        mq.searchScopes = [NSMetadataQueryUserHomeScope]
        mq.sortDescriptors = [NSSortDescriptor(key: "kMDItemLastUsedDate", ascending: false)]
        fileQuery = mq
        mq.start()
    }

    private func stopFiles() {
        fileQuery?.stop()
        fileQuery = nil
    }

    @objc private func filesUpdated(_ n: Notification) {
        guard let mq = n.object as? NSMetadataQuery, mq === fileQuery else { return }
        mq.disableUpdates()
        let q = query.trimmingCharacters(in: .whitespaces)
        var items: [ResultItem] = []
        let home = NSHomeDirectory()
        for i in 0..<min(mq.resultCount, 200) {
            guard items.count < 6, let item = mq.result(at: i) as? NSMetadataItem,
                  let path = item.value(forAttribute: NSMetadataItemPathKey) as? String,
                  !path.contains("/Library/"), !path.contains("/."), !path.contains("/node_modules/") else { continue }
            let url = URL(fileURLWithPath: path)
            let sc = fuzzyScore(q, url.lastPathComponent) ?? 100
            let dir = (url.deletingLastPathComponent().path).replacingOccurrences(of: home, with: "~")
            items.append(ResultItem(title: url.lastPathComponent, subtitle: dir, icon: .file(url), score: 1000 + sc * 0.5 - Double(i),
                                    group: "Files", action: { NSWorkspace.shared.open(url) },
                                    altHint: "Show in Finder", altAction: { NSWorkspace.shared.activateFileViewerSelecting([url]) }))
        }
        mq.stop()
        fileResults = items
        let current = results.filter { $0.group != "Files" }
        let selectedID = results.indices.contains(selected) ? results[selected].id : nil
        results = Array((current + items).sorted { $0.score > $1.score }.prefix(40))
        if let id = selectedID, let idx = results.firstIndex(where: { $0.id == id }) { selected = idx }
    }

    // MARK: Keyboard

    func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        selected = (selected + delta + results.count) % results.count
        confirming = nil
    }

    func activate(alt: Bool = false) {
        guard results.indices.contains(selected) else { return }
        let r = results[selected]
        if alt, let a = r.altAction { a(); onClose?(); return }
        if r.confirm != nil && confirming != r.id { confirming = r.id; return }
        r.action()
        onClose?()
    }
}
