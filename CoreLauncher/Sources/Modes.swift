// Modes — Study / Chill / Code & Write. Switching changes Core's apps and colour,
// opens/hides/quits apps, sets the wallpaper, and (in Study) locks distracting apps.
import AppKit
import SwiftUI
import Carbon

enum Mode: String, CaseIterable {
    case study, chill, code

    var title: String {
        switch self {
        case .study: return "Study"
        case .chill: return "Chill"
        case .code: return "Code & Write"
        }
    }
    var symbol: String {
        switch self {
        case .study: return "book.fill"
        case .chill: return "moon.stars.fill"
        case .code: return "chevron.left.forwardslash.chevron.right"
        }
    }
    var tagline: String {
        switch self {
        case .study: return "Discord & WhatsApp locked. Deep focus."
        case .chill: return "Everything unlocked. Unwind."
        case .code: return "Editor, terminal and Claude ready."
        }
    }
    /// Custom logo bundled with the app (nil = use the SF Symbol).
    var logo: NSImage? {
        let name: String
        switch self {
        case .study: name = "StudyLogo"
        case .chill: name = "ChillLogo"
        case .code: name = "CodeLogo"
        }
        guard let u = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
        return NSImage(contentsOf: u)
    }
    var defaultTheme: Int {
        switch self {
        case .study: return 1   // Ember
        case .chill: return 2   // Violet
        case .code: return 0    // Arc Blue
        }
    }
    var wallpaper: URL {
        let dir = NSHomeDirectory() + "/Pictures/Wallpapers/"
        switch self {
        case .study: return URL(fileURLWithPath: dir + "studying.jpg")
        case .chill: return URL(fileURLWithPath: dir + "chilling.png")
        case .code: return URL(fileURLWithPath: dir + "coding-writing.jpg")
        }
    }
    /// Apps shown around the core in this mode.
    var coreApps: [String] {
        switch self {
        case .study:
            return ["/System/Applications/Notes.app", "/Applications/ResearchGate.app", NSHomeDirectory() + "/Applications/Chrome Apps.localized/ResearchOS.app",
                    "/Applications/Google Chrome.app", "/System/Applications/Calendar.app", "/System/Applications/Preview.app", "/Applications/Claude.app"]
        case .chill:
            return ["/System/Applications/Music.app", "/Applications/WhatsApp.app", "/Applications/Discord.app",
                    "/Applications/Google Chrome.app", "/Applications/Safari.app", "/System/Applications/Photos.app"]
        case .code:
            return ["/Applications/Visual Studio Code.app", "/System/Applications/Utilities/Terminal.app", "/Applications/Claude.app",
                    "/Applications/Google Chrome.app", "/Applications/ResearchGate.app", "/Applications/Ollama.app",
                    "/System/Applications/Notes.app", "/System/Library/CoreServices/Finder.app"]
        }
    }
    /// Opened when switching into the mode.
    var launch: [String] {
        switch self {
        case .study: return ["/System/Applications/Notes.app", "/Applications/ResearchGate.app", "/Applications/Google Chrome.app",
                             NSHomeDirectory() + "/Applications/Chrome Apps.localized/ResearchOS.app"]
        case .chill: return ["/System/Applications/Music.app", "/Applications/WhatsApp.app"]
        case .code: return ["/Applications/Visual Studio Code.app", "/Applications/Claude.app"]
        }
    }
    /// Quit on entering, and kept closed while the mode is active.
    var locked: Set<String> {
        self == .study ? ["com.hnc.Discord", "net.whatsapp.WhatsApp"] : []
    }
    /// Hidden (never quit) on entering.
    var hide: Set<String> {
        switch self {
        case .study: return ["com.apple.Photos", "com.apple.Music"]
        case .chill: return ["com.microsoft.VSCode", "com.apple.Terminal", "com.apple.Preview", "com.electron.ollama"]
        case .code: return ["com.hnc.Discord", "net.whatsapp.WhatsApp", "com.apple.Music", "com.apple.Photos"]
        }
    }
}

// MARK: - Glass toast

struct ToastView: View {
    var logo: NSImage? = nil
    let symbol: String
    let title: String
    let subtitle: String
    let glow: Color
    var body: some View {
        HStack(spacing: 14) {
            if let logo {
                Image(nsImage: logo).resizable().interpolation(.high)
                    .frame(width: 50, height: 50)
                    .shadow(color: glow.opacity(0.6), radius: 8)
                    .padding(-5)
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(glow.gradient))
                    .shadow(color: glow.opacity(0.8), radius: 10)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                Text(subtitle).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(width: 380, height: 66)
        .background(GlassBackground(cornerRadius: 33))
        .clipShape(Capsule())
        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
    }
}

final class Toast {
    private let panel: NSPanel
    private var hideWork: DispatchWorkItem?

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 400, height: 80), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle]
    }

    func show(logo: NSImage? = nil, symbol: String, title: String, subtitle: String, glow: Color) {
        let host = NSHostingView(rootView: ToastView(logo: logo, symbol: symbol, title: title, subtitle: subtitle, glow: glow)
            .frame(maxWidth: .infinity, maxHeight: .infinity))
        host.sizingOptions = []
        panel.contentView = host
        let vf = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrameOrigin(NSPoint(x: vf.midX - 200, y: vf.maxY - 100))
        hideWork?.cancel()
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; panel.animator().alphaValue = 1 }
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; self.panel.animator().alphaValue = 0 },
                                                 completionHandler: { [weak self] in
                                                     if self?.panel.alphaValue == 0 { self?.panel.orderOut(nil) }
                                                 })
        }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: w)
    }
}

// MARK: - Global hotkeys (Carbon)

final class HotKeys {
    static var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var nextID: UInt32 = 1

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async { HotKeys.handlers[id]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    @discardableResult
    func register(_ keyCode: Int, _ mods: Int, _ fn: @escaping () -> Void) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x434F_5245), id: nextID) // "CORE"
        guard RegisterEventHotKey(UInt32(keyCode), UInt32(mods), id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref else { return false }
        refs.append(ref)
        HotKeys.handlers[nextID] = fn
        nextID += 1
        return true
    }
}

// MARK: - Engine

final class ModeEngine {
    private let model: CoreModel
    private let toast = Toast()
    private let hotKeys = HotKeys()

    init(model: CoreModel) {
        self.model = model
        let keys: [(Int, Mode)] = [(kVK_ANSI_1, .study), (kVK_ANSI_2, .chill), (kVK_ANSI_3, .code)]
        for (code, mode) in keys where !hotKeys.register(code, controlKey | optionKey, { [weak self] in self?.switchTo(mode) }) {
            log("shortcut for \(mode.title) is already in use")
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("local.core.setMode"), object: nil, queue: .main) { [weak self] n in
            guard let raw = n.object as? String, let mode = Mode(rawValue: raw) else { return }
            self?.switchTo(mode)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.enforceLock(app)
        }
        model.onSwitchMode = { [weak self] m in self?.switchTo(m) }
        // Re-apply the lock after login/restart if we were studying.
        for app in NSWorkspace.shared.runningApplications { enforceLock(app, quiet: true) }
    }

    func switchTo(_ mode: Mode) {
        if mode == model.mode {
            toast.show(logo: mode.logo, symbol: mode.symbol, title: "\(mode.title) mode", subtitle: "Already on. " + mode.tagline, glow: model.theme.glow)
            return
        }
        if model.mode == .study {
            NSApp.activate(ignoringOtherApps: true)
            let a = NSAlert()
            a.messageText = "Leave Study mode?"
            a.informativeText = "Discord and WhatsApp will unlock. Stay focused a little longer?"
            a.addButton(withTitle: "Keep Studying")
            a.addButton(withTitle: "Leave Study")
            guard a.runModal() == .alertSecondButtonReturn else { return }
        }
        log("switching to \(mode.rawValue)")
        model.setMode(mode)
        apply(mode)
    }

    private func apply(_ mode: Mode) {
        for app in NSWorkspace.shared.runningApplications {
            guard let id = app.bundleIdentifier else { continue }
            if mode.locked.contains(id) { app.terminate() }
            else if mode.hide.contains(id) { app.hide() }
        }
        // Never opens apps: the user opens what they need.
        if FileManager.default.fileExists(atPath: mode.wallpaper.path) {
            for screen in NSScreen.screens {
                try? NSWorkspace.shared.setDesktopImageURL(mode.wallpaper, for: screen,
                                                           options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                                                                     .allowClipping: true])
            }
        }
        model.flash = Date()
        toast.show(logo: mode.logo, symbol: mode.symbol, title: "\(mode.title) mode", subtitle: mode.tagline, glow: model.theme.glow)
    }

    private func enforceLock(_ app: NSRunningApplication, quiet: Bool = false) {
        guard let id = app.bundleIdentifier, model.mode.locked.contains(id) else { return }
        let name = app.localizedName ?? "That app"
        app.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if !app.isTerminated { app.forceTerminate() } }
        log("locked: closed \(name)")
        if !quiet {
            toast.show(symbol: "lock.fill", title: "\(name) is locked", subtitle: "Back to it. It unlocks when you leave Study.", glow: model.theme.glow)
        }
    }
}

func log(_ msg: String) {
    FileHandle.standardError.write("\(Date()) \(msg)\n".data(using: .utf8)!)
}
