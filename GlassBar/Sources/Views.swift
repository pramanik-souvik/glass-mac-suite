import AppKit
import SwiftUI

// MARK: - Liquid Glass (NSGlassEffectView loaded at runtime; the installed SDK predates it)

struct GlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat
    var tint = NSColor.black.withAlphaComponent(0.08)

    func makeNSView(context: Context) -> NSView {
        if let cls = NSClassFromString("NSGlassEffectView") as? NSObject.Type, let v = cls.init() as? NSView {
            v.setValue(Double(cornerRadius), forKey: "cornerRadius")
            v.setValue(1, forKey: "style") // clear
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

// MARK: - Search field (AppKit text field for reliable focus and arrow/enter/esc handling)

final class SearchTextField: NSTextField {}

struct SearchField: NSViewRepresentable {
    @ObservedObject var engine: SearchEngine

    func makeCoordinator() -> Coordinator { Coordinator(engine: engine) }

    func makeNSView(context: Context) -> SearchTextField {
        let f = SearchTextField()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: 22, weight: .regular)
        f.textColor = .white
        f.placeholderAttributedString = NSAttributedString(
            string: "Search apps, files, maths, actions…",
            attributes: [.foregroundColor: NSColor.white.withAlphaComponent(0.45), .font: NSFont.systemFont(ofSize: 22)])
        f.delegate = context.coordinator
        f.cell?.usesSingleLineMode = true
        f.cell?.isScrollable = true
        return f
    }

    func updateNSView(_ f: SearchTextField, context: Context) {
        if f.stringValue != engine.query { f.stringValue = engine.query }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let engine: SearchEngine
        init(engine: SearchEngine) { self.engine = engine }

        func controlTextDidChange(_ obj: Notification) {
            guard let f = obj.object as? NSTextField else { return }
            engine.query = f.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            switch sel {
            case #selector(NSResponder.moveUp(_:)): engine.move(-1); return true
            case #selector(NSResponder.moveDown(_:)), #selector(NSResponder.insertTab(_:)): engine.move(1); return true
            case #selector(NSResponder.insertNewline(_:)):
                engine.activate(alt: NSEvent.modifierFlags.contains(.command)); return true
            case #selector(NSResponder.cancelOperation(_:)):
                if engine.query.isEmpty { engine.onClose?() } else { engine.query = "" }
                return true
            default: return false
            }
        }
    }
}

// MARK: - Rows

struct IconView: View {
    let icon: ResultIcon
    var body: some View {
        switch icon {
        case .file(let url):
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().interpolation(.high).frame(width: 30, height: 30)
        case .symbol(let name, let color):
            Image(systemName: name)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.gradient))
                .frame(width: 30, height: 30)
        }
    }
}

struct ResultRow: View {
    let item: ResultItem
    let selected: Bool
    let confirming: Bool

    var body: some View {
        HStack(spacing: 12) {
            IconView(icon: item.icon)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .lineLimit(1).truncationMode(.middle)
                Text(confirming ? (item.confirm ?? "") : item.subtitle)
                    .font(.system(size: 11, weight: confirming ? .semibold : .regular))
                    .foregroundStyle(confirming ? Color(red: 1, green: 0.45, blue: 0.4) : .white.opacity(0.55))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if selected {
                HStack(spacing: 6) {
                    if let alt = item.altHint { KeyHint(keys: "⌘↩", label: alt) }
                    KeyHint(keys: "↩", label: item.hint)
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(selected ? 0.16 : 0))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(.white.opacity(selected ? 0.12 : 0), lineWidth: 1))
        )
        .contentShape(Rectangle())
    }
}

struct KeyHint: View {
    let keys: String
    let label: String
    var body: some View {
        HStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white.opacity(0.14)))
            Text(label).font(.system(size: 11))
        }
        .foregroundStyle(.white.opacity(0.7))
    }
}

// MARK: - Root

struct BarView: View {
    @ObservedObject var engine: SearchEngine
    static let width: CGFloat = 700
    static let maxRows = 7

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                    SearchField(engine: engine)
                        .frame(height: 30)
                }
                .padding(.horizontal, 20)
                .frame(height: 62)

                if !engine.results.isEmpty {
                    Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.horizontal, 14)
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(spacing: 2) {
                                ForEach(Array(engine.results.enumerated()), id: \.element.id) { idx, item in
                                    ResultRow(item: item, selected: idx == engine.selected, confirming: engine.confirming == item.id)
                                        .id(idx)
                                        .onTapGesture {
                                            engine.selected = idx
                                            engine.activate()
                                        }
                                        .onHover { if $0 { engine.selected = idx } }
                                }
                            }
                            .padding(8)
                        }
                        .frame(height: CGFloat(min(engine.results.count, Self.maxRows)) * 50 + 16)
                        .onChange(of: engine.selected) { _, new in
                            withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(new, anchor: nil) }
                        }
                    }
                    footer
                } else if engine.query.isEmpty {
                    tips
                }
            }
            .frame(width: Self.width)
            .background(GlassBackground(cornerRadius: 26))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white.opacity(0.14), lineWidth: 1))
            .animation(.spring(response: 0.28, dampingFraction: 0.9), value: engine.results.count)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.black.opacity(0.001).onTapGesture { engine.onClose?() }) // click outside closes
    }

    private var footer: some View {
        HStack(spacing: 14) {
            KeyHint(keys: "↑↓", label: "Navigate")
            KeyHint(keys: "↩", label: "Open")
            KeyHint(keys: "⌘↩", label: "Alternate")
            Spacer()
            KeyHint(keys: "esc", label: "Close")
        }
        .padding(.horizontal, 18)
        .frame(height: 34)
        .background(Color.white.opacity(0.04))
    }

    private var tips: some View {
        HStack(spacing: 8) {
            ForEach(["25*4+10", "10 km to mi", "50 usd to inr", "quit Safari", "clip", "dark mode"], id: \.self) { t in
                Text(t)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule().fill(.white.opacity(0.1)))
                    .onTapGesture { engine.query = t }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
    }
}
