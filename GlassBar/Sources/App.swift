import AppKit
import SwiftUI
import Carbon

/// Borderless floating panel that can take keyboard focus without activating the app behind it.
final class BarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Global hotkey via Carbon (works without Accessibility permission).
final class HotKey {
    private static var action: (() -> Void)?
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init?(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) {
        HotKey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKey.action?() }
            return noErr
        }, 1, &spec, nil, &handler)
        let id = EventHotKeyID(signature: OSType(0x4742_4152), id: 1) // "GBAR"
        let status = RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else {
            FileHandle.standardError.write("Glass Bar: could not register hotkey (status \(status))\n".data(using: .utf8)!)
            return nil
        }
    }
}

func log(_ msg: String) {
    FileHandle.standardError.write("\(Date()) \(msg)\n".data(using: .utf8)!)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: BarPanel!
    private let engine = SearchEngine()
    private var hotKey: HotKey?
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = BarPanel(contentRect: NSRect(x: 0, y: 0, width: BarView.width + 60, height: 520),
                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.delegate = self
        let host = NSHostingView(rootView: BarView(engine: engine))
        host.sizingOptions = []
        panel.contentView = host

        engine.onClose = { [weak self] in self?.hide() }
        hotKey = HotKey(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey)) { [weak self] in
            log("hotkey pressed")
            self?.toggle()
        }
        log(hotKey == nil ? "hotkey registration FAILED" : "hotkey registered (option-space)")
        // Test hook: `post local.glassbar.toggle` distributed notification toggles the bar.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("local.glassbar.toggle"), object: nil, queue: .main) { [weak self] n in
            log("toggle via notification")
            self?.toggle()
            // Optional object: text to type into the bar (used for README screenshots).
            if let q = n.object as? String, !q.isEmpty { self?.engine.query = q }
        }

        // ⌘↩ for the alternate action (a text field doesn't report it as a separate command).
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self, self.panel.isVisible else { return e }
            if (e.keyCode == 36 || e.keyCode == 76) && e.modifierFlags.contains(.command) {
                self.engine.activate(alt: true)
                return nil
            }
            return e
        }
    }

    private func toggle() { panel.isVisible ? hide() : show() }

    private func show() {
        engine.reset()
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
        let f = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: f.midX - size.width / 2, y: f.maxY - f.height * 0.18 - size.height))
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        if let field = findField(panel.contentView) { panel.makeFirstResponder(field) }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            panel.animator().alphaValue = 1
        }
        log("show: frame \(panel.frame) visible \(panel.isVisible) key \(panel.isKeyWindow)")
    }

    private func hide() {
        guard panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.1
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
            self?.engine.reset()
        })
    }

    func windowDidResignKey(_ notification: Notification) { hide() }

    private func findField(_ v: NSView?) -> NSTextField? {
        guard let v else { return nil }
        if let f = v as? SearchTextField { return f }
        for s in v.subviews { if let f = findField(s) { return f } }
        return nil
    }
}

@main
struct GlassBarMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
