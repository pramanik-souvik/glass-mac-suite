import AppKit
import SwiftUI

/// Borderless panel that may extend above the top of the screen.
final class NotchPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class HubHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: NSPanel!
    private let state = NotchState()
    private let media = MediaModel()
    private let shelf = ShelfModel()
    private let clip = ClipboardModel()
    private let timer = FocusTimerModel()
    private let sys = SystemModel()
    private let claude = UsageStore()
    private var claudeTimer: Timer?
    private var hoverTimer: Timer?
    private var leftAt: Date?
    private var peekUntil: Date?
    private var dragBaseline = NSPasteboard(name: .drag).changeCount

    private var screen: NSScreen {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true

        let root = RootView()
            .environmentObject(state).environmentObject(media).environmentObject(shelf)
            .environmentObject(clip).environmentObject(timer).environmentObject(sys).environmentObject(claude)
        let host = HubHostingView(rootView: root)
        host.sizingOptions = []
        panel.contentView = host
        layout()
        panel.orderFrontRegardless()

        // When a focus/break session ends, pop the notch open briefly.
        timer.onFinish = { [weak self] in
            guard let self else { return }
            self.state.tab = .timer
            self.peekUntil = Date().addingTimeInterval(4)
            self.setExpanded(true)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(layout),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        claude.refresh()
        claudeTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.claude.refresh() }
        hoverTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        // Demo hook: post `local.notchhub.peek` with a tab name (music, shelf, clipboard, timer, system, claude)
        // to open that tab for 8 seconds without hovering. Used for README screenshots.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("local.notchhub.peek"), object: nil, queue: .main) { [weak self] n in
            guard let self else { return }
            if let raw = n.object as? String, let t = Tab(rawValue: raw) { self.state.tab = t }
            self.setExpanded(true)
            self.peekUntil = Date().addingTimeInterval(8)
        }
    }

    @objc private func layout() {
        let s = screen
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            state.notchW = r.minX - l.maxX
            state.notchH = s.safeAreaInsets.top
        } else {
            state.notchW = 180
            state.notchH = NSStatusBar.system.thickness
        }
        let w = state.expandedSize.width + 80, h = state.expandedSize.height + 50 + notchGlassLift
        panel.setFrame(NSRect(x: s.frame.midX - w / 2, y: s.frame.maxY + notchGlassLift - h, width: w, height: h), display: true)
    }

    private func tick() {
        let m = NSEvent.mouseLocation
        let s = screen
        let top = s.frame.maxY
        let pressed = NSEvent.pressedMouseButtons & 1 != 0
        let dragCount = NSPasteboard(name: .drag).changeCount
        if !pressed { dragBaseline = dragCount }
        let draggingFile = pressed && dragCount != dragBaseline

        if !state.expanded {
            let hot = NSRect(x: s.frame.midX - state.notchW / 2 - 6, y: top - state.notchH - 4,
                             width: state.notchW + 12, height: state.notchH + 6)
            let dragHot = NSRect(x: s.frame.midX - state.notchW / 2 - 120, y: top - 70,
                                 width: state.notchW + 240, height: 72)
            if draggingFile && dragHot.contains(m) {
                state.tab = .shelf
                setExpanded(true)
            } else if hot.contains(m) && !pressed {
                setExpanded(true)
            }
        } else {
            if let p = peekUntil, p > Date() { return }
            peekUntil = nil
            let area = NSRect(x: s.frame.midX - state.expandedSize.width / 2 - 14, y: top - state.expandedSize.height - 18,
                              width: state.expandedSize.width + 28, height: state.expandedSize.height + 20)
            if area.contains(m) || pressed {  // never collapse mid-click or mid-drag
                leftAt = nil
            } else if let t = leftAt {
                if Date().timeIntervalSince(t) > 0.3 { setExpanded(false) }
            } else {
                leftAt = Date()
            }
        }
    }

    private func setExpanded(_ e: Bool) {
        leftAt = nil
        state.expanded = e
        panel.ignoresMouseEvents = !e
        if e {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            media.sync()
        } else {
            state.dropTargeted = false
        }
    }
}

@main
struct NotchHubMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
