// Claude tab — Claude Code usage (ported from ~/ClaudeNotch).

import AppKit
import SwiftUI
import Darwin

// MARK: - Formatting helpers

let claudeOrange = Color(red: 0.85, green: 0.47, blue: 0.34)

func fmtTokens(_ n: Int) -> String {
    let d = Double(n)
    if d >= 1e9 { return String(format: "%.1fB", d / 1e9) }
    if d >= 1e6 { return String(format: "%.1fM", d / 1e6) }
    if d >= 1e3 { return String(format: "%.1fK", d / 1e3) }
    return "\(n)"
}

func fmtDuration(_ s: TimeInterval) -> String {
    let m = max(0, Int(s / 60))
    let d = m / 1440, h = (m % 1440) / 60, mm = m % 60
    if d > 0 { return "\(d)d \(h)h" }
    if h > 0 { return "\(h)h \(mm)m" }
    return "\(mm)m"
}

func fmtSince(_ date: Date?) -> String {
    guard let date else { return "never" }
    let s = -date.timeIntervalSinceNow
    return s < 60 ? "just now" : fmtDuration(s) + " ago"
}

func prettyModel(_ id: String) -> String {
    var parts = id.replacingOccurrences(of: "claude-", with: "").split(separator: "-").map(String.init)
    if let last = parts.last, last.count == 8, Int(last) != nil { parts.removeLast() } // date suffix
    guard let family = parts.first else { return id }
    let version = parts.dropFirst().joined(separator: ".")
    return family.capitalized + (version.isEmpty ? "" : " " + version)
}

func limitColor(_ left: Double) -> Color {
    if left > 50 { return Color(red: 0.36, green: 0.86, blue: 0.56) }
    if left >= 20 { return Color(red: 1.0, green: 0.78, blue: 0.30) }
    return Color(red: 1.0, green: 0.38, blue: 0.38)
}

// MARK: - Data

struct Rec {
    let ts: Date; let model: String
    let inp: Int; let cw: Int; let cr: Int; let out: Int
    let session: String
}

struct LimitWindow {
    let usedPct: Double; let resetsAt: Date?
    var leftPct: Double { max(0, min(100, 100 - usedPct)) }
}

struct DayBucket: Identifiable { let id: Date; let tokens: Int; let isToday: Bool }
struct LiveSession: Identifiable { let id: Int32; let project: String }

struct Snapshot {
    var five: LimitWindow?; var seven: LimitWindow?; var limitsUpdated: Date?
    var model = "Claude"
    var responses = 0; var output = 0; var total = 0
    var cacheHit: Double?; var sessions = 0; var topModel = "—"
    var week: [DayBucket] = []; var weekTotal = 0
    var live: [LiveSession] = []; var last: Date?
    var tips: [String] = []
}

final class UsageStore: ObservableObject {
    @Published var snap = Snapshot()

    private let home = FileManager.default.homeDirectoryForCurrentUser
    private let queue = DispatchQueue(label: "claude-notch.usage", qos: .utility)
    private var fileCache: [String: (mtime: Date, size: Int, recs: [String: Rec])] = [:]
    private var busy = false
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoPlain = ISO8601DateFormatter()

    var isActive: Bool { snap.last.map { -$0.timeIntervalSinceNow < 90 } ?? false }

    func refresh() {
        guard !busy else { return }
        busy = true
        queue.async { [weak self] in
            guard let self else { return }
            let s = self.compute()
            DispatchQueue.main.async { self.snap = s; self.busy = false }
        }
    }

    func dump() {
        let s = queue.sync { compute() }
        print("model:", s.model, "| 5h left:", s.five.map { Int($0.leftPct) } as Any, "| 7d left:", s.seven.map { Int($0.leftPct) } as Any)
        print("today: responses", s.responses, "output", fmtTokens(s.output), "total", fmtTokens(s.total), "cacheHit", s.cacheHit.map { Int($0 * 100) } as Any, "sessions", s.sessions, "top", s.topModel)
        print("week:", s.week.map { fmtTokens($0.tokens) }.joined(separator: " "), "=", fmtTokens(s.weekTotal))
        print("live:", s.live.map { "\($0.id):\($0.project)" }, "last activity:", fmtSince(s.last))
        print("tip[0]:", s.tips.first ?? "")
    }

    // Runs on `queue` only.
    private func compute() -> Snapshot {
        var s = Snapshot()
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)
        let cutoff = cal.date(byAdding: .day, value: -6, to: todayStart)!

        // Plan limits written by the status line script.
        if let data = try? Data(contentsOf: home.appendingPathComponent(".claude/notch-limits.json")),
           let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let rl = j["rate_limits"] as? [String: Any]
            s.five = Self.limit(rl?["five_hour"], now: now)
            s.seven = Self.limit(rl?["seven_day"], now: now)
            if let u = (j["updated"] as? NSNumber)?.doubleValue { s.limitsUpdated = Date(timeIntervalSince1970: u) }
            if let m = j["model"] as? String { s.model = m }
        }

        // Transcripts (incl. subagents), parsed incrementally per file.
        var all: [String: Rec] = [:]
        var seen = Set<String>()
        let root = home.appendingPathComponent(".claude/projects")
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        if let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) {
            for case let url as URL in en where url.pathExtension == "jsonl" {
                let rv = try? url.resourceValues(forKeys: Set(keys))
                guard let mtime = rv?.contentModificationDate, mtime >= cutoff else { continue }
                let size = rv?.fileSize ?? 0
                seen.insert(url.path)
                let recs: [String: Rec]
                if let c = fileCache[url.path], c.mtime == mtime, c.size == size {
                    recs = c.recs
                } else {
                    recs = parse(url)
                    fileCache[url.path] = (mtime, size, recs)
                }
                all.merge(recs) { a, _ in a }
            }
        }
        fileCache = fileCache.filter { seen.contains($0.key) }

        var perDay: [Date: Int] = [:]
        var sessionsToday = Set<String>()
        var modelTok: [String: Int] = [:]
        var inputTotal = 0, cacheReadTotal = 0
        var latestModel: (Date, String)?
        for r in all.values where r.ts >= cutoff {
            let t = r.inp + r.cw + r.cr + r.out
            perDay[cal.startOfDay(for: r.ts), default: 0] += t
            if s.last == nil || r.ts > s.last! { s.last = r.ts; latestModel = (r.ts, r.model) }
            if r.ts >= todayStart {
                s.responses += 1; s.output += r.out; s.total += t
                inputTotal += r.inp + r.cw + r.cr; cacheReadTotal += r.cr
                sessionsToday.insert(r.session)
                modelTok[r.model, default: 0] += t
            }
        }
        s.sessions = sessionsToday.count
        if inputTotal > 0 { s.cacheHit = Double(cacheReadTotal) / Double(inputTotal) }
        if let top = modelTok.max(by: { $0.value < $1.value }), s.total > 0 {
            s.topModel = "\(prettyModel(top.key)) · \(Int(Double(top.value) / Double(s.total) * 100))%"
        }
        if s.model == "Claude", let lm = latestModel { s.model = prettyModel(lm.1) }
        for i in (0..<7).reversed() {
            let d = cal.date(byAdding: .day, value: -i, to: todayStart)!
            s.week.append(DayBucket(id: d, tokens: perDay[d] ?? 0, isToday: i == 0))
        }
        s.weekTotal = s.week.reduce(0) { $0 + $1.tokens }
        s.live = liveSessions()
        s.tips = makeTips(s, avgContext: s.responses > 0 ? inputTotal / s.responses : 0)
        return s
    }

    static func limit(_ any: Any?, now: Date) -> LimitWindow? {
        guard let d = any as? [String: Any], let used = (d["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
        let resets = (d["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        if let r = resets, r < now { return LimitWindow(usedPct: 0, resetsAt: nil) } // window already reset
        return LimitWindow(usedPct: used, resetsAt: resets)
    }

    private func parse(_ url: URL) -> [String: Rec] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var out: [String: Rec] = [:]
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            guard line.contains("\"output_tokens\""), line.contains("\"assistant\"") else { continue }
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  obj["type"] as? String == "assistant",
                  let msg = obj["message"] as? [String: Any],
                  let u = msg["usage"] as? [String: Any],
                  let tsStr = obj["timestamp"] as? String,
                  let ts = iso.date(from: tsStr) ?? isoPlain.date(from: tsStr) else { continue }
            let model = msg["model"] as? String ?? "unknown"
            if model == "<synthetic>" { continue }
            // One API response can be written as several lines (one per content block): dedupe by message id.
            let id = (msg["id"] as? String) ?? (obj["requestId"] as? String) ?? (obj["uuid"] as? String) ?? UUID().uuidString
            func n(_ k: String) -> Int { (u[k] as? NSNumber)?.intValue ?? 0 }
            out[id] = Rec(ts: ts, model: model,
                          inp: n("input_tokens"), cw: n("cache_creation_input_tokens"),
                          cr: n("cache_read_input_tokens"), out: n("output_tokens"),
                          session: obj["sessionId"] as? String ?? url.lastPathComponent)
        }
        return out
    }

    private func liveSessions() -> [LiveSession] {
        let dir = home.appendingPathComponent(".claude/sessions").path
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return [] }
        var res: [LiveSession] = []
        for f in files where f.hasSuffix(".json") {
            guard let pid = Int32(f.dropLast(5)), pid > 0, kill(pid, 0) == 0 else { continue }
            res.append(LiveSession(id: pid, project: projectName(procCwd(pid))))
        }
        return res.sorted { $0.id < $1.id }
    }

    private func projectName(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "?" }
        if path == home.path { return "~" }
        return (path as NSString).lastPathComponent
    }

    private func procCwd(_ pid: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafePointer(to: &info.pvi_cdir.vip_path) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
    }

    private func makeTips(_ s: Snapshot, avgContext: Int) -> [String] {
        var t: [String] = []
        if let f = s.five {
            if f.leftPct < 15 {
                t.append("Only \(Int(f.leftPct))% of your 5-hour window left. It resets in \(fmtDuration(f.resetsAt?.timeIntervalSinceNow ?? 0)), so save big tasks for then.")
            } else if f.leftPct > 60, let r = f.resetsAt, r.timeIntervalSinceNow < 3600 {
                t.append("\(Int(f.leftPct))% of this 5-hour window is unused and it resets in \(fmtDuration(r.timeIntervalSinceNow)). Good moment for a big task.")
            }
        }
        if let w = s.seven, w.leftPct < 25 {
            t.append("Weekly limit is down to \(Int(w.leftPct))%. Switch to Sonnet with /model for routine edits to stretch it.")
        }
        if let h = s.cacheHit, s.responses > 10, h < 0.6 {
            t.append("Only \(Int(h * 100))% of today's input came from cache. Restarting less and keeping CLAUDE.md stable keeps prompts cached and replies faster.")
        }
        if avgContext > 120_000 {
            t.append("Replies are averaging \(fmtTokens(avgContext)) tokens of context. Use /compact, or /clear when you switch to an unrelated task.")
        }
        if s.live.count > 1 {
            t.append("\(s.live.count) sessions are running at once. Give each its own folder or git worktree so their edits don't collide.")
        }
        t += [
            "For bigger tasks, press Shift+Tab to enter plan mode and agree on the plan before any files change.",
            "Run /init to create a CLAUDE.md with your project's rules so you don't repeat them every session.",
            "Ask Claude to use subagents for wide searches. Your main context stays small and focused.",
            "Use /resume (or claude --continue) to pick up an earlier session instead of re-explaining.",
            "Paste screenshots straight into Claude Code. It's the fastest way to explain a UI bug.",
            "Type ! followed by a command to run it in the session, so Claude sees the output too.",
        ]
        return t
    }
}


// MARK: - Claude views

struct ClaudeBurst: View {
    var active: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !active)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(0..<8, id: \.self) { i in
                    Capsule().fill(claudeOrange)
                        .frame(width: 2.2, height: 6.5)
                        .offset(y: -3.6)
                        .rotationEffect(.degrees(Double(i) * 45))
                }
            }
            .rotationEffect(.degrees(active ? t.truncatingRemainder(dividingBy: 6) / 6 * 360 : 0))
            .scaleEffect(active ? 1 + 0.08 * sin(t * 3) : 1)
            .opacity(active ? 1 : 0.6)
            .shadow(color: claudeOrange.opacity(active ? 0.7 : 0), radius: 4)
        }
    }
}


struct LimitRing: View {
    let title: String; let w: LimitWindow?
    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Ring(fraction: (w?.leftPct ?? 0) / 100, color: limitColor(w?.leftPct ?? 100), line: 6)
                VStack(spacing: -1) {
                    Text(w.map { "\(Int($0.leftPct.rounded()))%" } ?? "—")
                        .font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(.white)
                    Text("left").font(.system(size: 9, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 68, height: 68)
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
            Text(subtitle).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
        }
        .frame(width: 92)
    }
    var subtitle: String {
        guard let w else { return "waiting for sync" }
        if let r = w.resetsAt { return "resets in " + fmtDuration(r.timeIntervalSinceNow) }
        return "fresh window"
    }
}

struct Stat: View {
    let label: String; let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 16, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(.white)
            Text(label).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct WeekBars: View {
    let days: [DayBucket]; let total: Int
    private static let fmt: DateFormatter = { let f = DateFormatter(); f.dateFormat = "EEEEE"; return f }()
    var body: some View {
        let peak = max(1, days.map(\.tokens).max() ?? 1)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LAST 7 DAYS").section()
                Spacer()
                Text(fmtTokens(total) + " tokens")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(days) { d in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(d.isToday
                                  ? AnyShapeStyle(LinearGradient(colors: [claudeOrange, claudeOrange.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(Color.white.opacity(0.2)))
                            .frame(height: max(3, 58 * CGFloat(d.tokens) / CGFloat(peak)))
                        Text(Self.fmt.string(from: d.id))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(d.isToday ? 0.9 : 0.4))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 76, alignment: .bottom)
        }
    }
}

struct TipBar: View {
    let tips: [String]
    @State private var index = 0
    private let timer = Timer.publish(every: 9, on: .main, in: .common).autoconnect()
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "lightbulb.fill").font(.system(size: 11)).foregroundStyle(claudeOrange)
            Text(tips.isEmpty ? "" : tips[index % tips.count])
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.8))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .id(index).transition(.opacity)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.35))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.06))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
        )
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { index += 1 } }
        .onReceive(timer) { _ in withAnimation(.easeInOut(duration: 0.3)) { index += 1 } }
    }
}


struct ClaudeView: View {
    @EnvironmentObject var store: UsageStore
    var body: some View {
        let s = store.snap
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ClaudeBurst(active: store.isActive).frame(width: 12, height: 12)
                Text(s.model).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(.white.opacity(0.1)))
                Circle().fill(s.live.isEmpty ? Color.white.opacity(0.3) : hubGreen).frame(width: 6, height: 6)
                Text(liveText(s)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                Spacer()
                if let u = s.limitsUpdated {
                    Text("limits synced \(fmtSince(u))").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.35))
                }
            }
            HStack(alignment: .top, spacing: 16) {
                HStack(spacing: 4) {
                    LimitRing(title: "5-hour", w: s.five)
                    LimitRing(title: "Weekly", w: s.seven)
                }
                divider
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("TODAY").section()
                        Spacer()
                        Text(s.topModel).font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                    }
                    HStack { Stat(label: "responses", value: "\(s.responses)"); Stat(label: "output tokens", value: fmtTokens(s.output)) }
                    HStack {
                        Stat(label: "cache hit", value: s.cacheHit.map { "\(Int($0 * 100))%" } ?? "—")
                        Stat(label: "sessions", value: "\(s.sessions)")
                    }
                }
                .frame(width: 168)
                divider
                WeekBars(days: s.week, total: s.weekTotal)
            }
            .frame(height: 104)
            TipBar(tips: s.tips)
        }
        .onAppear { store.refresh() }
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(width: 1, height: 96)
    }

    private func liveText(_ s: Snapshot) -> String {
        if s.live.isEmpty { return "no live sessions" }
        return "\(s.live.count) live · " + s.live.map(\.project).joined(separator: ", ")
    }
}
