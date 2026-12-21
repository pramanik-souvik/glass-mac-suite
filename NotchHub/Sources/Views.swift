import AppKit
import SwiftUI
import UniformTypeIdentifiers
import QuickLookThumbnailing

// MARK: - Shared style

let hubAccent = Color(red: 0.98, green: 0.62, blue: 0.32)
let hubGreen = Color(red: 0.36, green: 0.86, blue: 0.56)
let hubAmber = Color(red: 1.0, green: 0.78, blue: 0.30)
let hubRed = Color(red: 1.0, green: 0.38, blue: 0.38)

enum Tab: String, CaseIterable, Identifiable {
    case music, shelf, clipboard, timer, system, claude
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .music: return "music.note"
        case .shelf: return "tray.full.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .timer: return "timer"
        case .system: return "gauge.with.dots.needle.33percent"
        case .claude: return "sparkle"
        }
    }
    var title: String {
        switch self {
        case .music: return "Now Playing"
        case .shelf: return "Shelf"
        case .clipboard: return "Clipboard"
        case .timer: return "Focus"
        case .system: return "System"
        case .claude: return "Claude"
        }
    }
}

final class NotchState: ObservableObject {
    @Published var expanded = false
    @Published var tab: Tab = Tab(rawValue: UserDefaults.standard.string(forKey: "tab") ?? "") ?? .music {
        didSet { UserDefaults.standard.set(tab.rawValue, forKey: "tab") }
    }
    @Published var notchW: CGFloat = 180
    @Published var notchH: CGFloat = 32
    @Published var dropTargeted = false
    let expandedSize = CGSize(width: 660, height: 236)
    let wing: CGFloat = 36
}

func mmss(_ t: TimeInterval) -> String {
    let s = max(0, Int(t.rounded(.up)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
                     : String(format: "%d:%02d", s / 60, s % 60)
}

func fmtBytes(_ b: Double) -> String {
    ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory)
}

func fmtRate(_ bps: Double) -> String {
    if bps < 1024 { return "0 KB/s" }
    if bps < 1024 * 1024 { return String(format: "%.0f KB/s", bps / 1024) }
    return String(format: "%.1f MB/s", bps / 1024 / 1024)
}

func fmtAgo(_ d: Date) -> String {
    let s = Int(-d.timeIntervalSinceNow)
    if s < 60 { return "now" }
    if s < 3600 { return "\(s / 60)m ago" }
    return "\(s / 3600)h ago"
}

extension Text {
    func section() -> some View {
        self.font(.system(size: 9, weight: .bold)).tracking(0.9).foregroundStyle(.white.opacity(0.4))
    }
}

struct GlassButtonStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(prominent ? .black : .white.opacity(0.9))
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(prominent ? AnyShapeStyle(hubAccent) : AnyShapeStyle(Color.white.opacity(configuration.isPressed ? 0.2 : 0.1))))
            .overlay(Capsule().stroke(.white.opacity(prominent ? 0 : 0.08), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .contentShape(Capsule())
    }
}

struct IconButtonStyle: ButtonStyle {
    var size: CGFloat = 15
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.5 : 0.92))
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .contentShape(Rectangle())
    }
}

struct Ring: View {
    var fraction: Double
    var color: Color
    var line: CGFloat = 2.5
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.14), lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.45), radius: line)
        }
    }
}

struct Equalizer: View {
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let h = 0.3 + 0.7 * abs(sin(t * (4.2 + Double(i) * 1.3) + Double(i) * 1.7))
                    Capsule().fill(color).frame(width: 2.5, height: 12 * h)
                }
            }
            .frame(height: 12, alignment: .bottom)
        }
    }
}

struct Artwork: View {
    var image: NSImage?
    var size: CGFloat
    var radius: CGFloat
    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(colors: [hubAccent.opacity(0.8), Color.purple.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note").font(.system(size: size * 0.38, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct NotchShape: Shape {
    var topR: CGFloat
    var botR: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(topR, botR) }
        set { topR = newValue.first; botR = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + topR, y: r.minY + topR), control: CGPoint(x: r.minX + topR, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + topR, y: r.maxY - botR))
        p.addQuadCurve(to: CGPoint(x: r.minX + topR + botR, y: r.maxY), control: CGPoint(x: r.minX + topR, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - topR - botR, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - topR, y: r.maxY - botR), control: CGPoint(x: r.maxX - topR, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - topR, y: r.minY + topR))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - topR, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Liquid Glass

/// How far the panel extends above the top of the screen (hides the glass's top corners).
let notchGlassLift: CGFloat = 40

/// Real macOS Liquid Glass (NSGlassEffectView, loaded at runtime because the installed SDK predates it).
/// Falls back to a frosted NSVisualEffectView on systems without it.
struct GlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat
    var tint = NSColor.black.withAlphaComponent(0.12)
    var clear = true

    func makeNSView(context: Context) -> NSView {
        if let cls = NSClassFromString("NSGlassEffectView") as? NSObject.Type, let v = cls.init() as? NSView {
            v.setValue(Double(cornerRadius), forKey: "cornerRadius")
            v.setValue(clear ? 1 : 0, forKey: "style") // 0 = regular, 1 = clear
            v.setValue(tint, forKey: "tintColor")
            return v
        }
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = cornerRadius
        v.layer?.masksToBounds = true
        return v
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var state: NotchState
    @EnvironmentObject var media: MediaModel
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var timer: FocusTimerModel
    @EnvironmentObject var sys: SystemModel
    @EnvironmentObject var claude: UsageStore

    var hasLive: Bool {
        media.playing || timer.isActive || timer.finished || sys.lowBattery || !shelf.items.isEmpty
    }

    var body: some View {
        let e = state.expanded
        // Collapsed: exactly the hardware notch (no flared corners), plus side wings only for live info.
        let topR: CGFloat = e ? 14 : 0
        let botR: CGFloat = e ? 28 : 9
        let collapsed = CGSize(width: state.notchW + (hasLive ? state.wing * 2 : 0), height: state.notchH)
        let size = e ? state.expandedSize : collapsed
        ZStack(alignment: .top) {
            // Liquid Glass body when expanded. It extends above the screen edge,
            // so only its rounded bottom corners are visible.
            // The outer frame keeps the layout size equal to the panel; the glass overflows upward only.
            GlassBackground(cornerRadius: 30)
                .frame(width: size.width, height: size.height + notchGlassLift)
                .frame(width: size.width, height: size.height, alignment: .bottom)
                .opacity(e ? 1 : 0)
            // Solid black when collapsed, so it blends into the camera housing.
            NotchShape(topR: topR, botR: botR)
                .fill(Color.black)
                .opacity(e ? 0 : 1)
            ZStack(alignment: .top) {
                if e {
                    ExpandedView()
                        .frame(width: state.expandedSize.width - 28, height: state.expandedSize.height, alignment: .top)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.1)),
                                                removal: .opacity.animation(.easeIn(duration: 0.08))))
                } else if hasLive {
                    CollapsedView()
                        .frame(width: collapsed.width)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .mask(NotchShape(topR: e ? 0 : topR, botR: botR))
        }
        .frame(width: size.width, height: size.height)
        .opacity(e || hasLive ? 1 : 0)
        .padding(.top, notchGlassLift)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.42, dampingFraction: 0.8), value: e)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: hasLive)
        .contextMenu {
            Button("Quit Notch Hub") { NSApp.terminate(nil) }
        }
    }
}

// MARK: - Collapsed (live activity)

struct CollapsedView: View {
    @EnvironmentObject var state: NotchState
    @EnvironmentObject var media: MediaModel
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var timer: FocusTimerModel
    @EnvironmentObject var sys: SystemModel
    @EnvironmentObject var claude: UsageStore

    var body: some View {
        HStack(spacing: 0) {
            left.frame(width: state.wing)
            Spacer(minLength: state.notchW)
            right.frame(width: state.wing)
        }
        .frame(height: state.notchH)
    }

    @ViewBuilder private var left: some View {
        if media.playing {
            Artwork(image: media.artwork, size: 20, radius: 5)
        } else if timer.isActive || timer.finished {
            Ring(fraction: timer.progress(), color: timer.mode == .focus ? hubAccent : hubGreen).frame(width: 14, height: 14)
        } else if sys.lowBattery {
            Image(systemName: "battery.25percent").font(.system(size: 13)).foregroundStyle(hubRed)
        } else if !shelf.items.isEmpty {
            Image(systemName: "tray.full.fill").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
        }
    }

    @ViewBuilder private var right: some View {
        if timer.isActive {
            Text(mmss(timer.remaining()))
                .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(timer.isRunning ? .white : .white.opacity(0.45))
        } else if timer.finished {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(hubGreen)
        } else if media.playing {
            Equalizer(color: hubAccent)
        } else if sys.lowBattery {
            Text("\(sys.battery ?? 0)%").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(hubRed)
        } else if !shelf.items.isEmpty {
            Text("\(shelf.items.count)").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.8))
        }
    }
}

// MARK: - Expanded

struct ExpandedView: View {
    @EnvironmentObject var state: NotchState
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var sys: SystemModel

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Tab.allCases) { t in
                    Button { withAnimation(.easeInOut(duration: 0.18)) { state.tab = t } } label: {
                        Image(systemName: t.icon)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(state.tab == t ? .white : .white.opacity(0.45))
                            .frame(width: 28, height: 22)
                            .background(Capsule().fill(.white.opacity(state.tab == t ? 0.14 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(t.title)
                }
                Spacer(minLength: state.notchW + 24)
                Text(state.tab.title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                if let b = sys.battery {
                    Text("·").foregroundStyle(.white.opacity(0.3))
                    Image(systemName: batterySymbol(b, charging: sys.charging))
                        .font(.system(size: 11)).foregroundStyle(sys.lowBattery ? hubRed : .white.opacity(0.7))
                    Text("\(b)%").font(.system(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(height: state.notchH)

            Group {
                switch state.tab {
                case .music: NowPlayingView()
                case .shelf: ShelfView()
                case .clipboard: ClipboardView()
                case .timer: TimerView()
                case .system: SystemView()
                case .claude: ClaudeView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
        .onDrop(of: [.fileURL], isTargeted: $state.dropTargeted) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { shelf.add([url]) } }
                }
            }
            state.tab = .shelf
            return true
        }
    }
}

func batterySymbol(_ pct: Int, charging: Bool) -> String {
    if charging { return "battery.100percent.bolt" }
    switch pct {
    case ..<13: return "battery.0percent"
    case ..<38: return "battery.25percent"
    case ..<63: return "battery.50percent"
    case ..<88: return "battery.75percent"
    default: return "battery.100percent"
    }
}

// MARK: - Now Playing

struct NowPlayingView: View {
    @EnvironmentObject var media: MediaModel

    var body: some View {
        if let src = media.source {
            HStack(spacing: 16) {
                Artwork(image: media.artwork, size: 136, radius: 18)
                    .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                VStack(alignment: .leading, spacing: 4) {
                    Label(src.rawValue, systemImage: src == .music ? "music.note" : "dot.radiowaves.left.and.right")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.45))
                    Text(media.title.isEmpty ? "Unknown track" : media.title)
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                    Text([media.artist, media.album].filter { !$0.isEmpty }.joined(separator: " — "))
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    Spacer(minLength: 6)
                    if media.duration > 0 { TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        let pos = media.currentPosition(ctx.date)
                        VStack(spacing: 4) {
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.white.opacity(0.15))
                                    Capsule().fill(.white.opacity(0.85))
                                        .frame(width: media.duration > 0 ? g.size.width * pos / media.duration : 0)
                                }
                            }
                            .frame(height: 4)
                            HStack {
                                Text(mmss(pos)); Spacer()
                                Text(media.duration > 0 ? "-" + mmss(media.duration - pos) : "")
                            }
                            .font(.system(size: 9.5, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.45))
                        }
                    } }  // no position known (e.g. Spotify web): skip the progress row
                    HStack(spacing: 30) {
                        Button(action: media.previous) { Image(systemName: "backward.fill") }.buttonStyle(IconButtonStyle(size: 16))
                        Button(action: media.playPause) {
                            Image(systemName: media.playing ? "pause.fill" : "play.fill").frame(width: 28)
                        }
                        .buttonStyle(IconButtonStyle(size: 24))
                        Button(action: media.next) { Image(systemName: "forward.fill") }.buttonStyle(IconButtonStyle(size: 16))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 2)
                }
            }
            .padding(.top, 4)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "music.note.list").font(.system(size: 28)).foregroundStyle(.white.opacity(0.35))
                Text("Nothing playing").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                Text("Play something in Music or Spotify and it shows up here.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
                HStack {
                    if MediaModel.isInstalled(.music) { Button("Open Music") { media.open(.music) }.buttonStyle(GlassButtonStyle()) }
                    if MediaModel.isInstalled(.spotify) { Button("Open Spotify") { media.open(.spotify) }.buttonStyle(GlassButtonStyle()) }
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

// MARK: - Shelf

struct FileThumb: View {
    let url: URL
    var size: CGFloat = 54
    @State private var thumb: NSImage?
    var body: some View {
        Image(nsImage: thumb ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable().aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .task(id: url) {
                let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size, height: size),
                                                       scale: 2, representationTypes: .all)
                if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: req) {
                    thumb = rep.nsImage
                }
            }
    }
}

struct ShelfTile: View {
    let url: URL
    @EnvironmentObject var shelf: ShelfModel
    @State private var hover = false
    var body: some View {
        VStack(spacing: 5) {
            FileThumb(url: url)
            Text(url.lastPathComponent)
                .font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                .lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle)
                .frame(width: 76, height: 26, alignment: .top)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(hover ? 0.1 : 0.05)))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button { shelf.remove(url) } label: {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).symbolRenderingMode(.hierarchical)
                }
                .buttonStyle(IconButtonStyle(size: 13)).offset(x: 3, y: -3)
            }
        }
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { shelf.open(url) }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .contextMenu {
            Button("Open") { shelf.open(url) }
            Button("Show in Finder") { shelf.reveal([url]) }
            Button("AirDrop…") { shelf.airDrop([url]) }
            Divider()
            Button("Remove from Shelf") { shelf.remove(url) }
        }
        .help(url.path)
    }
}

struct ShelfView: View {
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var state: NotchState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if shelf.items.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down").font(.system(size: 26)).foregroundStyle(.white.opacity(state.dropTargeted ? 0.9 : 0.4))
                    Text("Drop files here").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Text("Drag files toward the notch to hold them, then drag them out wherever you need them.")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 6) {
                    Text("\(shelf.items.count) ITEM\(shelf.items.count == 1 ? "" : "S") · DRAG OUT TO USE").section()
                    Spacer()
                    Button { shelf.airDrop(shelf.items) } label: { Label("AirDrop", systemImage: "airplayaudio") }
                        .buttonStyle(GlassButtonStyle())
                    Button { shelf.reveal(shelf.items) } label: { Label("Finder", systemImage: "folder") }
                        .buttonStyle(GlassButtonStyle())
                    Button("Clear") { shelf.clear() }.buttonStyle(GlassButtonStyle())
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(shelf.items, id: \.self) { ShelfTile(url: $0) }
                    }
                    .padding(.vertical, 4)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(state.dropTargeted ? hubAccent : .white.opacity(0.1),
                              style: StrokeStyle(lineWidth: state.dropTargeted ? 2 : 1, dash: [6, 5]))
        )
        .onAppear { shelf.prune() }
    }
}

// MARK: - Clipboard

struct ClipCard: View {
    let item: ClipItem
    @EnvironmentObject var clip: ClipboardModel
    @State private var hover = false
    var body: some View {
        HStack(spacing: 8) {
            Group {
                if item.kind == .image, let img = item.image {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 28, height: 28).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if item.kind == .files, let f = item.files.first {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: f.path)).resizable().frame(width: 28, height: 28)
                } else {
                    Image(systemName: item.icon).font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(item.kind == .link ? hubAccent : .white.opacity(0.6))
                        .frame(width: 28, height: 28)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.08)))
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(item.preview).font(.system(size: 11)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
                Text(clip.justCopied == item.id ? "Copied" : fmtAgo(item.date))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(clip.justCopied == item.id ? hubGreen : .white.opacity(0.4))
            }
            Spacer(minLength: 0)
        }
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(hover ? 0.11 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(clip.justCopied == item.id ? hubGreen.opacity(0.7) : .clear, lineWidth: 1))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture { clip.copy(item) }
        .help(item.kind == .text ? String(item.text.prefix(400)) : item.preview)
    }
}

struct ClipboardView: View {
    @EnvironmentObject var clip: ClipboardModel
    var body: some View {
        if clip.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard").font(.system(size: 26)).foregroundStyle(.white.opacity(0.4))
                Text("Nothing copied yet").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                Text("Your last 20 copies show up here. They stay in memory only, and passwords are skipped.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("RECENT · CLICK TO COPY AGAIN").section()
                    Spacer()
                    Button("Clear") { clip.clear() }.buttonStyle(GlassButtonStyle())
                }
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(clip.items) { ClipCard(item: $0) }
                    }
                }
            }
        }
    }
}

// MARK: - Focus timer

struct TimerView: View {
    @EnvironmentObject var timer: FocusTimerModel

    var body: some View {
        HStack(spacing: 26) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                ZStack {
                    Ring(fraction: timer.isActive ? timer.progress(ctx.date) : (timer.finished ? 1 : 1),
                         color: timer.finished ? hubGreen : (timer.mode == .focus ? hubAccent : hubGreen), line: 8)
                    VStack(spacing: 0) {
                        Text(timer.finished ? "Done" : mmss(timer.remaining(ctx.date)))
                            .font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(.white)
                        Text(statusText).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(width: 124, height: 124)
            }
            .padding(.leading, 10)

            VStack(alignment: .leading, spacing: 10) {
                if timer.finished {
                    Text(timer.mode == .focus ? "Nice work. Time for a break." : "Break's over. Ready to focus?")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(hubAccent)
                }
                Text("START").section()
                HStack(spacing: 6) {
                    Button("Focus 25") { timer.start(minutes: 25, mode: .focus) }.buttonStyle(GlassButtonStyle(prominent: timer.finished && timer.mode == .rest))
                    Button("Deep work 50") { timer.start(minutes: 50, mode: .focus) }.buttonStyle(GlassButtonStyle())
                    Button("Break 5") { timer.start(minutes: 5, mode: .rest) }.buttonStyle(GlassButtonStyle(prominent: timer.finished && timer.mode == .focus))
                    Button("Break 15") { timer.start(minutes: 15, mode: .rest) }.buttonStyle(GlassButtonStyle())
                }
                if timer.isActive {
                    HStack(spacing: 6) {
                        Button { timer.toggle() } label: {
                            Label(timer.isRunning ? "Pause" : "Resume", systemImage: timer.isRunning ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(GlassButtonStyle(prominent: true))
                        Button("+5 min") { timer.addFiveMinutes() }.buttonStyle(GlassButtonStyle())
                        Button("Stop") { timer.reset() }.buttonStyle(GlassButtonStyle())
                    }
                }
                HStack(spacing: 4) {
                    ForEach(0..<max(timer.completedToday, 4), id: \.self) { i in
                        Circle().fill(i < timer.completedToday ? hubAccent : .white.opacity(0.15)).frame(width: 7, height: 7)
                    }
                    Text("\(timer.completedToday) focus session\(timer.completedToday == 1 ? "" : "s") today")
                        .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).padding(.leading, 4)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
    }

    private var statusText: String {
        if timer.finished { return timer.mode.rawValue + " complete" }
        if timer.isRunning { return timer.mode.rawValue }
        if timer.isActive { return "Paused" }
        return "Ready"
    }
}

// MARK: - System

struct StatTile<Extra: View>: View {
    let title: String
    let fraction: Double?
    let color: Color
    let value: String
    let sub: String
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                if let fraction {
                    Ring(fraction: fraction, color: color, line: 6)
                }
                extra()
            }
            .frame(width: 62, height: 62)
            Text(value).font(.system(size: 14, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(.white).lineLimit(1)
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            Text(sub).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.05)))
    }
}

struct Sparkline: View {
    let values: [Double]
    var body: some View {
        GeometryReader { g in
            Path { p in
                guard values.count > 1 else { return }
                for (i, v) in values.enumerated() {
                    let pt = CGPoint(x: g.size.width * CGFloat(i) / CGFloat(values.count - 1),
                                     y: g.size.height * (1 - CGFloat(min(1, max(0, v)))))
                    i == 0 ? p.move(to: pt) : p.addLine(to: pt)
                }
            }
            .stroke(hubAccent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
    }
}

struct SystemView: View {
    @EnvironmentObject var sys: SystemModel

    var body: some View {
        HStack(spacing: 8) {
            if let b = sys.battery {
                StatTile(title: "Battery", fraction: Double(b) / 100,
                         color: b <= 15 ? hubRed : (b <= 30 ? hubAmber : hubGreen),
                         value: "\(b)%", sub: batterySub) {
                    Image(systemName: sys.charging ? "bolt.fill" : (sys.onAC ? "powerplug.fill" : "battery.75percent"))
                        .font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
                }
            }
            StatTile(title: "CPU", fraction: sys.cpu, color: sys.cpu > 0.85 ? hubRed : (sys.cpu > 0.6 ? hubAmber : hubGreen),
                     value: "\(Int(sys.cpu * 100))%", sub: sys.cpu > 0.85 ? "Working hard" : "Load") {
                Sparkline(values: sys.cpuHistory).frame(width: 34, height: 16)
            }
            StatTile(title: "Memory", fraction: sys.memTotal > 0 ? sys.memUsed / sys.memTotal : 0,
                     color: sys.memUsed / max(1, sys.memTotal) > 0.85 ? hubAmber : hubGreen,
                     value: fmtBytes(sys.memUsed), sub: "of " + fmtBytes(sys.memTotal)) {
                Image(systemName: "memorychip").font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
            }
            StatTile(title: "Network", fraction: nil, color: .clear, value: fmtRate(sys.down), sub: "↑ " + fmtRate(sys.up)) {
                VStack(spacing: 2) {
                    Image(systemName: "arrow.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(hubGreen)
                    Image(systemName: "arrow.up").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
                }
            }
            StatTile(title: "Disk", fraction: sys.diskTotal > 0 ? 1 - Double(sys.diskFree) / Double(sys.diskTotal) : 0,
                     color: sys.diskFree < 20_000_000_000 ? hubAmber : hubGreen,
                     value: ByteCountFormatter.string(fromByteCount: sys.diskFree, countStyle: .file),
                     sub: "free") {
                Image(systemName: "internaldrive").font(.system(size: 15)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(.top, 2)
    }

    private var batterySub: String {
        if sys.charging {
            return sys.batteryMinutes.map { "Full in \($0 / 60)h \($0 % 60)m" } ?? "Charging"
        }
        if sys.onAC { return "On power" }
        guard let m = sys.batteryMinutes else { return "On battery" }
        return "\(m / 60)h \(m % 60)m left"
    }
}
