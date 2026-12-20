// Renders the Notch Hub and Glass Bar app icons (1024×1024 PNG, macOS icon grid).
import SwiftUI
import AppKit

let orange = Color(red: 0.98, green: 0.58, blue: 0.28)
let tile = RoundedRectangle(cornerRadius: 186, style: .continuous)

/// A "glass" slab: translucent fill, bright rim, top highlight.
struct GlassSlab<S: Shape>: View {
    let shape: S
    var body: some View {
        ZStack {
            shape.fill(LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .topLeading, endPoint: .center))
            shape.stroke(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.15), .white.opacity(0.35)],
                                        startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 3)
        }
    }
}

struct IconBase<Content: View>: View {
    let colors: [Color]
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack {
            content()
        }
        .frame(width: 824, height: 824)
        .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
        .clipShape(tile)
        .overlay(tile.stroke(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 2))
        .shadow(color: .black.opacity(0.35), radius: 22, y: 14)
        .frame(width: 1024, height: 1024)
    }
}

// MARK: Notch Hub

struct NotchShape: Shape {
    func path(in r: CGRect) -> Path {
        Path(roundedRect: CGRect(x: r.minX, y: r.minY - 60, width: r.width, height: r.height + 60), cornerRadius: 44, style: .continuous)
    }
}

struct NotchHubIcon: View {
    var body: some View {
        IconBase(colors: [Color(red: 0.13, green: 0.12, blue: 0.16), Color(red: 0.04, green: 0.04, blue: 0.06)]) {
            // Glow behind the glass
            Circle().fill(orange).frame(width: 560).blur(radius: 110).offset(x: -150, y: 230).opacity(0.95)
            Circle().fill(Color(red: 0.55, green: 0.30, blue: 0.95)).frame(width: 480).blur(radius: 120).offset(x: 200, y: 170).opacity(0.75)
            Circle().fill(Color(red: 1.0, green: 0.35, blue: 0.45)).frame(width: 260).blur(radius: 90).offset(x: 40, y: 330).opacity(0.6)

            // Glass panel hanging from the notch
            ZStack {
                GlassSlab(shape: RoundedRectangle(cornerRadius: 70, style: .continuous))
                VStack(spacing: 34) {
                HStack(spacing: 40) {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .fill(LinearGradient(colors: [orange, Color(red: 0.85, green: 0.25, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 170, height: 170)
                        .overlay(Image(systemName: "music.note").font(.system(size: 80, weight: .bold)).foregroundStyle(.white))
                        .shadow(color: .black.opacity(0.35), radius: 14, y: 8)
                    VStack(alignment: .leading, spacing: 22) {
                        Capsule().fill(.white.opacity(0.9)).frame(width: 230, height: 22)
                        Capsule().fill(.white.opacity(0.45)).frame(width: 160, height: 18)
                        HStack(alignment: .bottom, spacing: 12) {
                            ForEach([0.55, 1.0, 0.7, 0.9, 0.45], id: \.self) { h in
                                Capsule().fill(orange).frame(width: 18, height: 70 * h)
                            }
                        }
                        .frame(height: 70, alignment: .bottom)
                    }
                }
                HStack(spacing: 70) {
                    Image(systemName: "backward.fill").font(.system(size: 44, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                    Image(systemName: "pause.fill").font(.system(size: 60, weight: .bold)).foregroundStyle(.white)
                    Image(systemName: "forward.fill").font(.system(size: 44, weight: .bold)).foregroundStyle(.white.opacity(0.75))
                }
                }
                .offset(y: 6)
            }
            .frame(width: 640, height: 420)
            .offset(y: -66)

            // The notch itself, flush with the top edge
            NotchShape()
                .fill(Color.black)
                .frame(width: 300, height: 92)
                .overlay(
                    HStack {
                        Circle().fill(orange).frame(width: 22).shadow(color: orange, radius: 10)
                        Spacer()
                        Circle().fill(Color(red: 0.36, green: 0.86, blue: 0.56)).frame(width: 22)
                    }
                    .padding(.horizontal, 38).offset(y: 6)
                )
                .offset(y: -366)
        }
    }
}

// MARK: Glass Bar

struct GlassBarIcon: View {
    var body: some View {
        IconBase(colors: [Color(red: 0.10, green: 0.12, blue: 0.28), Color(red: 0.05, green: 0.05, blue: 0.14)]) {
            Circle().fill(Color(red: 0.25, green: 0.55, blue: 1.0)).frame(width: 560).blur(radius: 110).offset(x: -170, y: -170).opacity(0.95)
            Circle().fill(Color(red: 0.70, green: 0.35, blue: 1.0)).frame(width: 520).blur(radius: 120).offset(x: 190, y: 120).opacity(0.85)
            Circle().fill(Color(red: 1.0, green: 0.45, blue: 0.70)).frame(width: 300).blur(radius: 100).offset(x: -60, y: 300).opacity(0.55)

            VStack(spacing: 26) {
                ForEach(0..<2, id: \.self) { i in
                    HStack(spacing: 24) {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(i == 0 ? Color(red: 0.35, green: 0.65, blue: 1.0) : Color(red: 0.75, green: 0.45, blue: 1.0))
                            .frame(width: 64, height: 64)
                        Capsule().fill(.white.opacity(i == 0 ? 0.55 : 0.32)).frame(width: i == 0 ? 330 : 260, height: 20)
                        Spacer()
                    }
                    .padding(.horizontal, 44)
                    .frame(width: 640, height: 104)
                    .background(i == 0 ? AnyView(GlassSlab(shape: RoundedRectangle(cornerRadius: 34, style: .continuous)).opacity(0.7)) : AnyView(Color.clear))
                }
            }
            .offset(y: 150)

            ZStack {
                GlassSlab(shape: Capsule())
                HStack(spacing: 34) {
                    Image(systemName: "magnifyingglass").font(.system(size: 92, weight: .semibold)).foregroundStyle(.white)
                    Capsule().fill(.white).frame(width: 9, height: 92)
                    Spacer()
                }
                .padding(.horizontal, 64)
            }
            .frame(width: 680, height: 190)
            .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
            .offset(y: -110)
        }
    }
}


// MARK: Claude Code URL Handler

struct ClaudeURLIcon: View {
    let clay = Color(red: 0.85, green: 0.47, blue: 0.34)
    var body: some View {
        IconBase(colors: [Color(red: 0.20, green: 0.13, blue: 0.11), Color(red: 0.08, green: 0.05, blue: 0.05)]) {
            Circle().fill(clay).frame(width: 600).blur(radius: 120).offset(x: -130, y: -150).opacity(0.95)
            Circle().fill(Color(red: 0.95, green: 0.70, blue: 0.45)).frame(width: 380).blur(radius: 110).offset(x: 210, y: 210).opacity(0.7)
            Circle().fill(Color(red: 0.70, green: 0.30, blue: 0.30)).frame(width: 320).blur(radius: 100).offset(x: 200, y: -230).opacity(0.6)

            // Glass terminal window
            ZStack(alignment: .topLeading) {
                GlassSlab(shape: RoundedRectangle(cornerRadius: 64, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 18) {
                        ForEach([Color(red: 1, green: 0.42, blue: 0.38), Color(red: 1, green: 0.78, blue: 0.30), Color(red: 0.36, green: 0.86, blue: 0.56)], id: \.self) { c in
                            Circle().fill(c).frame(width: 30, height: 30)
                        }
                    }
                    .padding(.leading, 46).padding(.top, 40)
                    HStack(alignment: .center, spacing: 26) {
                        Text(">").font(.system(size: 170, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        RoundedRectangle(cornerRadius: 8).fill(Color(red: 1.0, green: 0.80, blue: 0.62)).frame(width: 110, height: 22).offset(y: 52)
                    }
                    .padding(.leading, 70).padding(.top, 30)
                }
            }
            .frame(width: 600, height: 440)
            .shadow(color: .black.opacity(0.3), radius: 26, y: 14)
            .offset(x: -30, y: -40)

            // Link badge
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(red: 1.0, green: 0.66, blue: 0.48), clay], startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().stroke(.white.opacity(0.8), lineWidth: 5)
                Image(systemName: "link").font(.system(size: 104, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: 230, height: 230)
            .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
            .offset(x: 230, y: 210)
        }
    }
}


// MARK: Core

struct CoreIcon: View {
    let glow = Color(red: 0.40, green: 0.88, blue: 1.00)
    var body: some View {
        IconBase(colors: [Color(red: 0.05, green: 0.12, blue: 0.22), Color(red: 0.01, green: 0.03, blue: 0.08)]) {
            Circle().fill(glow).frame(width: 640).blur(radius: 140).opacity(0.35)
            // glass disc
            ZStack {
                GlassSlab(shape: Circle())
                Circle().stroke(glow.opacity(0.6), lineWidth: 4).frame(width: 600, height: 600)
                Circle().stroke(glow.opacity(0.10), lineWidth: 110).frame(width: 470, height: 470)
                ForEach(0..<8, id: \.self) { i in
                    let a = (-90 + Double(i) * 45) * .pi / 180
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.9), glow.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 66, height: 66)
                        .shadow(color: glow, radius: 10)
                        .offset(x: 235 * CGFloat(cos(a)), y: 235 * CGFloat(sin(a)))
                }
                Circle().trim(from: 0, to: 1).stroke(glow, style: StrokeStyle(lineWidth: 30, dash: [64, 14]))
                    .frame(width: 300, height: 300).shadow(color: glow, radius: 16)
                Circle().stroke(glow, lineWidth: 5).frame(width: 238, height: 238)
                Circle().fill(RadialGradient(colors: [.white, glow, glow.opacity(0)], center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 300, height: 300)
                Circle().fill(.white).frame(width: 150, height: 150).shadow(color: glow, radius: 30).shadow(color: .white, radius: 10)
            }
            .frame(width: 680, height: 680)
        }
    }
}


// MARK: Study mode logo

struct RoadShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX - 6, y: r.minY))
        p.addLine(to: CGPoint(x: r.midX + 6, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct StudyLogo: View {
    let sky1 = Color(red: 0.40, green: 0.70, blue: 1.0)
    let sky2 = Color(red: 0.12, green: 0.34, blue: 0.68)
    let sign = Color(red: 1.0, green: 0.55, blue: 0.22)
    func page(_ widths: [CGFloat]) -> some View {
        GlassSlab(shape: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .frame(width: 230, height: 160)
            .overlay(VStack(alignment: .leading, spacing: 18) {
                ForEach(widths, id: \.self) { w in Capsule().fill(.white.opacity(0.8)).frame(width: w, height: 10) }
            })
    }
    var body: some View {
        IconBase(colors: [sky1, sky2, Color(red: 0.05, green: 0.11, blue: 0.26)]) {
            // crisp little clouds
            ForEach([(-230.0, -270.0, 1.0), (-130.0, -300.0, 0.8), (190.0, -240.0, 0.9), (280.0, -270.0, 0.7)], id: \.0) { c in
                Capsule().fill(.white.opacity(0.85)).frame(width: 170 * c.2, height: 64 * c.2).blur(radius: 6).offset(x: c.0, y: c.1)
            }
            // sun on the horizon
            Circle().fill(sign).frame(width: 260).blur(radius: 70).offset(y: -40).opacity(0.6)
            Circle().fill(LinearGradient(colors: [Color(red: 1.0, green: 0.80, blue: 0.48), sign], startPoint: .top, endPoint: .bottom))
                .frame(width: 140, height: 140).offset(y: -40)
                .shadow(color: sign.opacity(0.9), radius: 22)
            Rectangle().fill(Color(red: 0.07, green: 0.15, blue: 0.33)).frame(width: 824, height: 420).offset(y: 240)
            Capsule().fill(.white.opacity(0.4)).frame(width: 600, height: 3).offset(y: 30)
            // the path rising from the book's spine to the sun
            RoadShape()
                .fill(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.9)], startPoint: .top, endPoint: .bottom))
                .frame(width: 120, height: 160)
                .offset(y: 110)
            // open book
            ZStack {
                page([170, 140, 160, 110])
                    .rotation3DEffect(.degrees(24), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.6)
                    .offset(x: -117)
                page([150, 170, 120, 160])
                    .rotation3DEffect(.degrees(-24), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.6)
                    .offset(x: 117)
                Capsule().fill(.white).frame(width: 8, height: 168).shadow(color: .white, radius: 6)
            }
            .shadow(color: .black.opacity(0.35), radius: 18, y: 10)
            .offset(y: 268)
        }
    }
}


// MARK: Chill mode logo

struct ChillLogo: View {
    let crimson = Color(red: 0.92, green: 0.22, blue: 0.24)
    let ember = Color(red: 1.0, green: 0.45, blue: 0.38)
    let steel = Color(red: 0.30, green: 0.45, blue: 0.62)
    var body: some View {
        IconBase(colors: [Color(red: 0.06, green: 0.07, blue: 0.11), Color(red: 0.01, green: 0.01, blue: 0.02)]) {
            // ink vortex
            ForEach(0..<9, id: \.self) { i in
                let d = CGFloat(250 + i * 58)
                Circle()
                    .trim(from: 0, to: 0.30 + 0.04 * CGFloat(i % 3))
                    .stroke(steel.opacity(0.55 - Double(i) * 0.04),
                            style: StrokeStyle(lineWidth: CGFloat(22 - i * 2), lineCap: .round))
                    .frame(width: d, height: d)
                    .rotationEffect(.degrees(Double(i) * 47 + 20))
            }
            ForEach(0..<4, id: \.self) { i in
                let d = CGFloat(300 + i * 110)
                Circle()
                    .trim(from: 0, to: 0.16)
                    .stroke(crimson.opacity(0.75), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: d, height: d)
                    .rotationEffect(.degrees(Double(i) * 83 + 200))
            }
            // glow
            Circle().fill(crimson).frame(width: 340).blur(radius: 90).opacity(0.55)
            // crescent moon
            Circle()
                .fill(LinearGradient(colors: [ember, crimson, Color(red: 0.55, green: 0.06, blue: 0.10)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 300, height: 300)
                .mask(
                    ZStack {
                        Circle().frame(width: 300, height: 300)
                        Circle().frame(width: 250, height: 250).offset(x: 78, y: -58).blendMode(.destinationOut)
                    }
                    .compositingGroup()
                )
                .shadow(color: crimson.opacity(0.9), radius: 26)
                .rotationEffect(.degrees(-8))
            // sparks
            ForEach([(150.0, -170.0, 16.0), (210.0, -40.0, 10.0), (-200.0, -190.0, 9.0), (-230.0, 150.0, 12.0), (180.0, 210.0, 8.0)], id: \.0) { s in
                Circle().fill(s.2 > 11 ? Color.white : ember).frame(width: s.2, height: s.2)
                    .shadow(color: ember, radius: 6).offset(x: s.0, y: s.1)
            }
        }
    }
}


// MARK: Code & Write mode logo

struct NibShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: r.minX + 0.18 * w, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + 0.82 * w, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + w, y: r.minY + 0.48 * h), control: CGPoint(x: r.minX + w, y: r.minY + 0.15 * h))
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + 0.48 * h))
        p.addQuadCurve(to: CGPoint(x: r.minX + 0.18 * w, y: r.minY), control: CGPoint(x: r.minX, y: r.minY + 0.15 * h))
        p.closeSubpath()
        return p
    }
}

struct ChevronShape: Shape {
    let left: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if left {
            p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        } else {
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        }
        return p
    }
}


struct Skyline: View {
    let blocks: [(CGFloat, CGFloat)]
    let spireEvery: Int
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                VStack(spacing: 0) {
                    if i % spireEvery == 1 { Rectangle().fill(.white).frame(width: 4, height: 34) }
                    Rectangle().fill(.white).frame(width: b.0, height: b.1)
                        .overlay(
                            VStack(spacing: 14) {
                                ForEach(0..<Int(b.1 / 34), id: \.self) { _ in
                                    Rectangle().fill(Color(red: 0.2, green: 0.1, blue: 0.35).opacity(0.25)).frame(height: 5)
                                }
                            }
                            .padding(.horizontal, 8).padding(.top, 12),
                            alignment: .top
                        )
                }
            }
        }
        .frame(width: 824, height: 340, alignment: .bottom)
        .mask(LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom))
    }
}

struct CodeLogo: View {
    let crimson = Color(red: 0.95, green: 0.18, blue: 0.24)
    let violet = Color(red: 0.55, green: 0.30, blue: 0.95)
    var body: some View {
        IconBase(colors: [Color(red: 0.20, green: 0.10, blue: 0.38), Color(red: 0.07, green: 0.03, blue: 0.16), Color(red: 0.03, green: 0.01, blue: 0.07)]) {
            Circle().fill(violet).frame(width: 600).blur(radius: 140).offset(x: -120, y: -230).opacity(0.7)
            Circle().fill(crimson).frame(width: 380).blur(radius: 110).offset(y: -30).opacity(0.55)
            // skyline: back layer (taller, fainter) and front layer (shorter, brighter)
            Skyline(blocks: [(44, 150), (30, 210), (60, 120), (36, 260), (52, 170), (28, 230), (70, 140), (40, 300), (34, 190),
                             (58, 150), (30, 250), (48, 180), (64, 130), (38, 220), (50, 160)], spireEvery: 4)
                .opacity(0.35)
                .offset(y: 250)
            Skyline(blocks: [(70, 90), (46, 130), (90, 70), (54, 160), (80, 100), (40, 140), (96, 80), (60, 120), (74, 95), (50, 150)], spireEvery: 3)
                .opacity(0.7)
                .offset(y: 300)
            // brackets
            ChevronShape(left: true)
                .stroke(.white, style: StrokeStyle(lineWidth: 46, lineCap: .round, lineJoin: .round))
                .frame(width: 130, height: 250)
                .shadow(color: crimson, radius: 18)
                .offset(x: -215, y: -60)
            ChevronShape(left: false)
                .stroke(.white, style: StrokeStyle(lineWidth: 46, lineCap: .round, lineJoin: .round))
                .frame(width: 130, height: 250)
                .shadow(color: crimson, radius: 18)
                .offset(x: 215, y: -60)
            // pen nib as the slash
            ZStack {
                NibShape()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.45, blue: 0.45), crimson, Color(red: 0.55, green: 0.05, blue: 0.15)],
                                         startPoint: .top, endPoint: .bottom))
                NibShape().stroke(.white.opacity(0.7), lineWidth: 4)
                Capsule().fill(.white.opacity(0.9)).frame(width: 7, height: 150).offset(y: 80)
                Circle().fill(Color(red: 0.07, green: 0.03, blue: 0.16)).frame(width: 30, height: 30).offset(y: 2)
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 4).frame(width: 30, height: 30).offset(y: 2))
            }
            .frame(width: 150, height: 300)
            .shadow(color: crimson.opacity(0.9), radius: 24)
            .rotationEffect(.degrees(22))
            .offset(y: -60)
        }
    }
}

@MainActor func render<V: View>(_ v: V, to path: String) {
    let r = ImageRenderer(content: v.frame(width: 1024, height: 1024))
    r.scale = 1
    r.isOpaque = false
    guard let cg = r.cgImage else { print("render failed", path); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    print("wrote", path)
}

MainActor.assumeIsolated {
    let dir = CommandLine.arguments[1]
    render(NotchHubIcon(), to: dir + "/NotchHub.png")
    render(GlassBarIcon(), to: dir + "/GlassBar.png")
    render(ClaudeURLIcon(), to: dir + "/ClaudeURLHandler.png")
    render(CoreIcon(), to: dir + "/Core.png")
    render(StudyLogo(), to: dir + "/StudyLogo.png")
    render(ChillLogo(), to: dir + "/ChillLogo.png")
    render(CodeLogo(), to: dir + "/CodeLogo.png")
}
