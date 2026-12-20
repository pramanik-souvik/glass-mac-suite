// Core — a glowing power-core app launcher that lives on the desktop.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Themes

struct Theme {
    let name: String
    let glow: Color
    let deep: Color
}

let themes: [Theme] = [
    Theme(name: "Arc Blue", glow: Color(red: 0.40, green: 0.88, blue: 1.00), deep: Color(red: 0.02, green: 0.10, blue: 0.20)),
    Theme(name: "Ember", glow: Color(red: 1.00, green: 0.60, blue: 0.28), deep: Color(red: 0.18, green: 0.06, blue: 0.02)),
    Theme(name: "Violet", glow: Color(red: 0.74, green: 0.52, blue: 1.00), deep: Color(red: 0.10, green: 0.04, blue: 0.20)),
]

// MARK: - Liquid Glass (NSGlassEffectView loaded at runtime; the installed SDK predates it)

struct GlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat
    func makeNSView(context: Context) -> NSView {
        if let cls = NSClassFromString("NSGlassEffectView") as? NSObject.Type, let v = cls.init() as? NSView {
            v.setValue(Double(cornerRadius), forKey: "cornerRadius")
            v.setValue(1, forKey: "style") // clear
            v.setValue(NSColor.black.withAlphaComponent(0.10), forKey: "tintColor")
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
    func updateNSView(_ v: NSView, context: Context) { v.setValue(Double(cornerRadius), forKey: "cornerRadius") }
}

// MARK: - Model

final class CoreModel: ObservableObject {
    static let maxApps = 10
    static let sizes: [(String, CGFloat)] = [("Small", 0.8), ("Medium", 1.0), ("Large", 1.25)]

    @Published private(set) var mode: Mode
    @Published var apps: [URL] = [] { didSet { save() } }
    @Published var running = Set<String>()
    @Published var hovered: Int?          // index into slots (apps, then the + slot)
    @Published var pointerInside = false  // animate only while the pointer is over the core
    @Published var themeIndex: Int { didSet { UserDefaults.standard.set(themeIndex, forKey: "theme." + mode.rawValue) } }
    @Published var scale: CGFloat { didSet { UserDefaults.standard.set(Double(scale), forKey: "scale"); onResize?() } }
    @Published var flash = Date.distantPast
    var onResize: (() -> Void)?
    var onSwitchMode: ((Mode) -> Void)?

    var theme: Theme { themes[themeIndex % themes.count] }
    var diameter: CGFloat { 340 * scale }
    var canAdd: Bool { apps.count < Self.maxApps }
    var slotCount: Int { apps.count + (canAdd ? 1 : 0) }

    init() {
        let m = Mode(rawValue: UserDefaults.standard.string(forKey: "mode") ?? "") ?? .code
        mode = m
        themeIndex = Self.storedTheme(m)
        let s = UserDefaults.standard.double(forKey: "scale")
        scale = s > 0 ? CGFloat(s) : 1.0
        apps = Self.storedApps(m)
        refreshRunning()
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.refreshRunning() }
        }
    }

    private func save() { UserDefaults.standard.set(apps.map(\.path), forKey: "apps." + mode.rawValue) }

    static func storedTheme(_ m: Mode) -> Int {
        (UserDefaults.standard.object(forKey: "theme." + m.rawValue) as? Int) ?? m.defaultTheme
    }

    static func storedApps(_ m: Mode) -> [URL] {
        let paths = UserDefaults.standard.stringArray(forKey: "apps." + m.rawValue) ?? m.coreApps
        return paths.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    func setMode(_ m: Mode) {
        mode = m
        UserDefaults.standard.set(m.rawValue, forKey: "mode")
        hovered = nil
        themeIndex = Self.storedTheme(m)
        apps = Self.storedApps(m)
    }

    func refreshRunning() {
        running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.standardizedFileURL.path })
    }

    func isRunning(_ u: URL) -> Bool { running.contains(u.standardizedFileURL.path) }

    func runningApp(_ u: URL) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleURL?.standardizedFileURL.path == u.standardizedFileURL.path }
    }

    func name(_ u: URL) -> String {
        FileManager.default.displayName(atPath: u.path).replacingOccurrences(of: ".app", with: "")
    }

    func open(_ u: URL) {
        flash = Date()
        NSWorkspace.shared.openApplication(at: u, configuration: NSWorkspace.OpenConfiguration())
    }
    func hide(_ u: URL) { runningApp(u)?.hide() }
    func quit(_ u: URL) { runningApp(u)?.terminate() }
    func reveal(_ u: URL) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
    func remove(_ u: URL) { apps.removeAll { $0 == u }; hovered = nil }

    func add(_ urls: [URL]) {
        for u in urls.map(\.standardizedFileURL) where u.pathExtension == "app" && !apps.contains(u) && apps.count < Self.maxApps {
            apps.append(u)
        }
    }

    func chooseApps() {
        NSApp.activate(ignoringOtherApps: true)
        let p = NSOpenPanel()
        p.title = "Add apps to Core"
        p.prompt = "Add"
        p.allowedContentTypes = [.applicationBundle]
        p.allowsMultipleSelection = true
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        if p.runModal() == .OK { add(p.urls) }
    }

    // Geometry shared by the view and the hover tracker (view coordinates, origin top-left).
    var orbitRadius: CGFloat { diameter / 2 * 0.74 }
    var iconSize: CGFloat { diameter / 2 * 0.27 }

    func slotCenter(_ i: Int) -> CGPoint {
        let n = max(slotCount, 1)
        let a = (-90 + Double(i) * 360 / Double(n)) * .pi / 180
        return CGPoint(x: diameter / 2 + orbitRadius * CGFloat(cos(a)), y: diameter / 2 + orbitRadius * CGFloat(sin(a)))
    }
}

// MARK: - Reactor drawing

struct SegmentRing: Shape {
    let count: Int
    let gapDegrees: Double
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), rad = r.width / 2
        for i in 0..<count {
            let step = 360.0 / Double(count)
            let s = Angle.degrees(Double(i) * step + gapDegrees / 2), e = Angle.degrees(Double(i + 1) * step - gapDegrees / 2)
            p.move(to: CGPoint(x: c.x + rad * CGFloat(cos(s.radians)), y: c.y + rad * CGFloat(sin(s.radians))))
            p.addArc(center: c, radius: rad, startAngle: s, endAngle: e, clockwise: false)
        }
        return p
    }
}

struct TickRing: Shape {
    let count: Int
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), outer = r.width / 2
        for i in 0..<count {
            let a = Double(i) / Double(count) * 2 * .pi
            let len: CGFloat = i % 6 == 0 ? 9 : 4
            p.move(to: CGPoint(x: c.x + (outer - len) * CGFloat(cos(a)), y: c.y + (outer - len) * CGFloat(sin(a))))
            p.addLine(to: CGPoint(x: c.x + outer * CGFloat(cos(a)), y: c.y + outer * CGFloat(sin(a))))
        }
        return p
    }
}

struct ReactorRings: View {
    let d: CGFloat
    let glow: Color
    let active: Bool
    let animating: Bool
    let flash: Date

    var body: some View {
        let r = d / 2
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animating)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let pulse = 0.5 + 0.5 * sin(t * 1.7)
            let burst = max(0, 1 - ctx.date.timeIntervalSince(flash) / 0.9)
            let boost = (active ? 0.25 : 0) + burst * 0.6
            ZStack {
                TickRing(count: 72).stroke(glow.opacity(0.55), lineWidth: 1.6)
                    .frame(width: r * 1.92, height: r * 1.92)
                    .rotationEffect(.degrees(t * 5))
                Circle().stroke(glow.opacity(0.5), lineWidth: 1.2).frame(width: r * 1.80, height: r * 1.80)
                // Orbit band behind the app icons
                Circle().stroke(glow.opacity(0.08 + boost * 0.08), lineWidth: r * 0.34).frame(width: r * 1.48, height: r * 1.48)
                Circle().stroke(glow.opacity(0.25), lineWidth: 1).frame(width: r * 1.82 - r * 0.02, height: r * 1.82 - r * 0.02).opacity(0)
                // Segmented coil ring
                SegmentRing(count: 10, gapDegrees: 7)
                    .stroke(glow.opacity(0.75 + 0.25 * pulse), style: StrokeStyle(lineWidth: r * 0.085, lineCap: .butt))
                    .frame(width: r * 0.98, height: r * 0.98)
                    .shadow(color: glow.opacity(0.9), radius: 5 + 5 * pulse + 10 * boost)
                    .rotationEffect(.degrees(-t * 3))
                Circle().stroke(glow.opacity(0.85), lineWidth: 2).frame(width: r * 0.80, height: r * 0.80)
                Circle().stroke(glow.opacity(0.35), lineWidth: 1).frame(width: r * 1.14, height: r * 1.14)
                // Core glow
                Circle()
                    .fill(RadialGradient(colors: [.white, glow.opacity(0.9), glow.opacity(0)], center: .center, startRadius: 0, endRadius: r * 0.42))
                    .frame(width: r * 0.84, height: r * 0.84)
                    .opacity(0.75 + 0.2 * pulse + boost * 0.3)
                Circle()
                    .fill(RadialGradient(colors: [.white, Color.white.opacity(0.92), glow.opacity(0.9)], center: .center, startRadius: 0, endRadius: r * 0.30))
                    .frame(width: r * 0.56 * (1 + 0.025 * pulse + 0.06 * burst), height: r * 0.56 * (1 + 0.025 * pulse + 0.06 * burst))
                    .shadow(color: glow, radius: 14 + 8 * pulse + 24 * boost)
            }
            .frame(width: d, height: d)
            .drawingGroup()
        }
    }
}

// MARK: - Views

struct AppSlot: View {
    @ObservedObject var m: CoreModel
    let url: URL
    let index: Int
    var body: some View {
        let hover = m.hovered == index
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable().interpolation(.high)
            .frame(width: m.iconSize, height: m.iconSize)
            .shadow(color: m.theme.glow.opacity(hover ? 0.95 : 0.25), radius: hover ? 12 : 4)
            .overlay(alignment: .bottom) {
                if m.isRunning(url) {
                    Circle().fill(m.theme.glow).frame(width: 5, height: 5)
                        .shadow(color: m.theme.glow, radius: 3).offset(y: 7)
                }
            }
            .scaleEffect(hover ? 1.18 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hover)
            .contentShape(Circle())
            .onTapGesture { m.open(url) }
            .contextMenu {
                Button("Open") { m.open(url) }
                if m.isRunning(url) {
                    Button("Hide") { m.hide(url) }
                    Button("Quit") { m.quit(url) }
                }
                Button("Show in Finder") { m.reveal(url) }
                Divider()
                Button("Remove from Core") { m.remove(url) }
            }
    }
}

struct AddSlot: View {
    @ObservedObject var m: CoreModel
    let index: Int
    var body: some View {
        let hover = m.hovered == index
        Circle()
            .strokeBorder(m.theme.glow.opacity(hover ? 0.9 : 0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .background(Circle().fill(m.theme.glow.opacity(hover ? 0.18 : 0.06)))
            .overlay(Image(systemName: "plus").font(.system(size: m.iconSize * 0.42, weight: .semibold)).foregroundStyle(m.theme.glow))
            .frame(width: m.iconSize * 0.82, height: m.iconSize * 0.82)
            .scaleEffect(hover ? 1.12 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hover)
            .contentShape(Circle())
            .onTapGesture { m.chooseApps() }
    }
}

struct CenterLabel: View {
    @ObservedObject var m: CoreModel
    var body: some View {
        let ink = m.theme.deep
        Group {
            if let h = m.hovered {
                if h < m.apps.count {
                    VStack(spacing: 1) {
                        Text(m.name(m.apps[h])).font(.system(size: 12 * m.scale, weight: .bold, design: .rounded))
                            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                        Text(m.isRunning(m.apps[h]) ? "RUNNING" : "LAUNCH")
                            .font(.system(size: 7.5 * m.scale, weight: .heavy)).tracking(1.2).opacity(0.6)
                    }
                } else {
                    Text("ADD APPS").font(.system(size: 10 * m.scale, weight: .heavy)).tracking(1.2)
                }
            } else {
                TimelineView(.periodic(from: .now, by: 15)) { ctx in
                    VStack(spacing: 0) {
                        Text(m.mode.title.uppercased())
                            .font(.system(size: 7.5 * m.scale, weight: .heavy)).tracking(1.2).opacity(0.65)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Text(ctx.date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute()))
                            .font(.system(size: 21 * m.scale, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(ctx.date.formatted(.dateTime.weekday(.abbreviated).day()).uppercased())
                            .font(.system(size: 8 * m.scale, weight: .heavy)).tracking(1.1).opacity(0.6)
                    }
                }
            }
        }
        .foregroundStyle(ink)
        .frame(width: m.diameter * 0.25)
    }
}

struct CoreView: View {
    @ObservedObject var m: CoreModel
    var onDrag: (DragGesture.Value?) -> Void   // nil = drag ended

    var body: some View {
        let d = m.diameter
        ZStack {
            // Glass disc + tinted depth (this layer is the drag handle)
            ZStack {
                GlassBackground(cornerRadius: d / 2)
                Circle().fill(RadialGradient(colors: [m.theme.glow.opacity(0.16), m.theme.deep.opacity(0.55)],
                                             center: .center, startRadius: 0, endRadius: d / 2))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), m.theme.glow.opacity(0.4)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
            }
            .frame(width: d, height: d)
            .clipShape(Circle())
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { onDrag($0) }
                .onEnded { _ in onDrag(nil) })

            ReactorRings(d: d, glow: m.theme.glow, active: m.hovered != nil, animating: m.pointerInside, flash: m.flash)
                .allowsHitTesting(false)

            CenterLabel(m: m).allowsHitTesting(false)

            ForEach(Array(m.apps.enumerated()), id: \.element) { i, url in
                AppSlot(m: m, url: url, index: i).position(m.slotCenter(i))
            }
            if m.canAdd {
                AddSlot(m: m, index: m.apps.count).position(m.slotCenter(m.apps.count))
            }
        }
        .frame(width: d, height: d)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: m.apps)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { m.add([url]) } }
                }
            }
            return true
        }
        .contextMenu {
            Menu("Mode") {
                ForEach(Mode.allCases, id: \.self) { mode in
                    Button((mode == m.mode ? "✓ " : "    ") + mode.title + "   ⌃⌥" + String((Mode.allCases.firstIndex(of: mode) ?? 0) + 1)) {
                        m.onSwitchMode?(mode)
                    }
                }
            }
            Divider()
            Button("Add Apps…") { m.chooseApps() }
            Menu("Colour") {
                ForEach(themes.indices, id: \.self) { i in
                    Button((i == m.themeIndex ? "✓ " : "    ") + themes[i].name) { m.themeIndex = i }
                }
            }
            Menu("Size") {
                ForEach(CoreModel.sizes, id: \.0) { s in
                    Button((s.1 == m.scale ? "✓ " : "    ") + s.0) { m.scale = s.1 }
                }
            }
            Divider()
            Button("Quit Core") { NSApp.terminate(nil) }
        }
    }
}

// MARK: - Window

final class CoreHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: NSPanel!
    private let model = CoreModel()
    private var engine: ModeEngine?
    private var dragStartOrigin: NSPoint?
    private var dragStartMouse: NSPoint?
    private var hoverTimer: Timer?
    private let margin: CGFloat = 40   // room for the glow

    func applicationDidFinishLaunching(_ n: Notification) {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        // Just above the desktop icons, below every normal window — like a desktop widget.
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let host = CoreHostingView(rootView: CoreView(m: model) { [weak self] v in self?.drag(v) }
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        panel.contentView = host
        model.onResize = { [weak self] in self?.resize(keepCenter: true) }
        resize(keepCenter: false)
        panel.orderFrontRegardless()

        engine = ModeEngine(model: model)
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.trackHover() }
    }

    private func resize(keepCenter: Bool) {
        let side = model.diameter + margin * 2
        var origin: NSPoint
        if keepCenter {
            let c = NSPoint(x: panel.frame.midX, y: panel.frame.midY)
            origin = NSPoint(x: c.x - side / 2, y: c.y - side / 2)
        } else if let s = UserDefaults.standard.string(forKey: "origin") {
            origin = NSPointFromString(s)
        } else {
            let vf = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
            origin = NSPoint(x: vf.maxX - side - 40, y: vf.midY - side / 2)
        }
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: side, height: side)), display: true)
        saveOrigin()
    }

    private func saveOrigin() { UserDefaults.standard.set(NSStringFromPoint(panel.frame.origin), forKey: "origin") }

    private func drag(_ v: DragGesture.Value?) {
        guard v != nil else { dragStartOrigin = nil; dragStartMouse = nil; saveOrigin(); return }
        let mouse = NSEvent.mouseLocation
        if dragStartOrigin == nil { dragStartOrigin = panel.frame.origin; dragStartMouse = mouse }
        guard let o = dragStartOrigin, let m0 = dragStartMouse else { return }
        panel.setFrameOrigin(NSPoint(x: o.x + mouse.x - m0.x, y: o.y + mouse.y - m0.y))
    }

    /// Hover detection by polling the pointer (reliable for a window that never becomes key).
    private func trackHover() {
        guard dragStartOrigin == nil else { return }
        let p = NSEvent.mouseLocation
        let f = panel.frame
        var hit: Int?
        let inside = f.insetBy(dx: margin, dy: margin).contains(p)
        if inside != model.pointerInside { model.pointerInside = inside }
        if f.contains(p) {
            // view coordinates: origin top-left of the disc
            let local = CGPoint(x: p.x - f.minX - margin, y: f.maxY - p.y - margin)
            let r = model.iconSize * 0.62
            for i in 0..<model.slotCount {
                let c = model.slotCenter(i)
                if hypot(local.x - c.x, local.y - c.y) <= r { hit = i; break }
            }
        }
        if hit != model.hovered { model.hovered = hit }
    }
}

@main
struct CoreMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
