import SwiftUI
import UIKit

/// 写真と編集内容を重ねて描く。画面のプレビューにも、投稿用の書き出し（ImageRenderer）にも同じものを使う。
struct StudioCanvas: View {
    let base: UIImage
    let pixel: UIImage?
    let doc: StudioDoc
    var selected: UUID? = nil
    var hideLayer: UUID? = nil
    var onSize: ((UUID, CGSize) -> Void)? = nil

    var body: some View {
        GeometryReader { g in
            let size = g.size
            ZStack(alignment: .topLeading) {
                Image(uiImage: base).resizable().frame(width: size.width, height: size.height)
                if !doc.mask.isEmpty {
                    MaskLayer(strokes: doc.mask, pixel: pixel).frame(width: size.width, height: size.height)
                }
                if !doc.pen.isEmpty {
                    PenLayer(strokes: doc.pen).frame(width: size.width, height: size.height)
                }
                ForEach(doc.layers) { layer in
                    LayerView(layer: layer, width: size.width, selected: layer.id == selected)
                        .background(GeometryReader { lg in
                            Color.clear
                                .onAppear { onSize?(layer.id, lg.size) }
                                .onChange(of: lg.size) { _, v in onSize?(layer.id, v) }
                        })
                        .rotationEffect(.degrees(layer.angle))
                        .position(x: layer.x * size.width, y: layer.y * size.height)
                        .opacity(layer.id == hideLayer ? 0 : 1)
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    /// 指の通り道を滑らかな曲線にする
    static func path(_ pts: [CGPoint], _ size: CGSize) -> Path {
        var p = Path()
        let m = pts.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        guard let first = m.first else { return p }
        p.move(to: first)
        if m.count == 1 { p.addLine(to: CGPoint(x: first.x + 0.1, y: first.y)); return p }
        for i in 1..<m.count {
            let mid = CGPoint(x: (m[i - 1].x + m[i].x) / 2, y: (m[i - 1].y + m[i].y) / 2)
            p.addQuadCurve(to: mid, control: m[i - 1])
        }
        p.addLine(to: m[m.count - 1])
        return p
    }

    /// 投稿用に、元画像と同じ画素数で一枚に焼き込む
    @MainActor static func export(base: UIImage, pixel: UIImage?, doc: StudioDoc) -> UIImage? {
        let pw = base.size.width * base.scale, ph = base.size.height * base.scale
        guard pw > 0, ph > 0 else { return nil }
        let w: CGFloat = 390, h = w * ph / pw
        let renderer = ImageRenderer(content: StudioCanvas(base: base, pixel: pixel, doc: doc).frame(width: w, height: h))
        renderer.scale = pw / w
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

private struct MaskLayer: View {
    let strokes: [StudioStroke]
    let pixel: UIImage?
    var body: some View {
        Canvas { ctx, size in
            let px = pixel.map { ctx.resolve(Image(uiImage: $0).interpolation(.none)) }
            let rect = CGRect(origin: .zero, size: size)
            for s in strokes {
                let path = StudioCanvas.path(s.points, size)
                let style = StrokeStyle(lineWidth: s.width * size.width, lineCap: .round, lineJoin: .round)
                switch s.kind {
                case .pixel:
                    if let px {
                        ctx.drawLayer { c in
                            c.clip(to: path.strokedPath(style))
                            c.draw(px, in: rect)
                        }
                    }
                case .cover:
                    ctx.stroke(path, with: .color(Color(hex: 0x131418)), style: style)
                case .erase:
                    var c = ctx
                    c.blendMode = .clear
                    c.stroke(path, with: .color(.black), style: style)
                default: break
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct PenLayer: View {
    let strokes: [StudioStroke]
    var body: some View {
        Canvas { ctx, size in
            for s in strokes {
                let path = StudioCanvas.path(s.points, size)
                let lw = s.width * size.width
                let style = StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round)
                let color = Studio.colors[min(max(s.color, 0), Studio.colors.count - 1)]
                switch s.kind {
                case .ink:
                    ctx.stroke(path, with: .color(color), style: style)
                case .marker:
                    var l = ctx
                    l.opacity = 0.55
                    l.drawLayer { c in
                        c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: lw * 1.6, lineCap: .square, lineJoin: .round))
                    }
                case .neon:
                    var l = ctx
                    l.addFilter(.shadow(color: color, radius: lw * 0.9))
                    l.addFilter(.shadow(color: color.opacity(0.8), radius: lw * 0.4))
                    l.drawLayer { c in
                        c.stroke(path, with: .color(color), style: style)
                        c.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: lw * 0.45, lineCap: .round, lineJoin: .round))
                    }
                case .erase:
                    var c = ctx
                    c.blendMode = .clear
                    c.stroke(path, with: .color(.black), style: style)
                default: break
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// 文字かスタンプひとつ（回転と位置は呼ぶ側で付ける）
struct LayerView: View {
    let layer: StudioLayer
    let width: CGFloat
    var selected = false

    var body: some View {
        Group {
            if let s = layer.sticker {
                StickerView(kind: s, text: layer.text, unit: width * 0.36 * layer.size)
            } else {
                TextLayerView(layer: layer, width: width)
            }
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.white.opacity(0.9), lineWidth: 1)
                    .padding(-8)
                    .overlay(alignment: .topLeading) { dot.offset(x: -13, y: -13) }
                    .overlay(alignment: .bottomTrailing) { dot.offset(x: 13, y: 13) }
                    .allowsHitTesting(false)
            }
        }
    }

    private var dot: some View { Circle().fill(.white).frame(width: 10, height: 10).shadow(color: .black.opacity(0.2), radius: 2) }
}

struct TextLayerView: View {
    let layer: StudioLayer
    let width: CGFloat

    var body: some View {
        let fs = max(8, layer.size * width)
        let empty = layer.text.isEmpty
        let fg = Studio.colors[layer.color]
        let bg = Studio.colors[layer.bgColor]
        let align: TextAlignment = layer.align == 0 ? .leading : (layer.align == 2 ? .trailing : .center)
        let frameAlign: Alignment = layer.align == 0 ? .leading : (layer.align == 2 ? .trailing : .center)
        let base = Text(empty ? "文字を入力" : layer.text)
            .font(Studio.font(layer.font, size: fs))
            .multilineTextAlignment(align)
            .lineSpacing(fs * 0.08)
            .fixedSize(horizontal: false, vertical: true)
        let shadow = layer.shadow ? Color.black.opacity(0.45) : .clear
        return Group {
            switch layer.style {
            case 1:
                base.foregroundColor(fg)
                    .padding(.horizontal, fs * 0.34).padding(.vertical, fs * 0.16)
                    .background(RoundedRectangle(cornerRadius: fs * 0.26, style: .continuous).fill(bg))
                    .shadow(color: shadow, radius: fs * 0.08, y: fs * 0.03)
            case 2:
                ZStack {
                    ForEach(0..<12, id: \.self) { i in
                        let a = Double(i) / 12 * 2 * .pi
                        base.foregroundColor(bg).offset(x: cos(a) * fs * 0.07, y: sin(a) * fs * 0.07)
                    }
                    base.foregroundColor(fg)
                }
                .shadow(color: shadow, radius: fs * 0.08, y: fs * 0.03)
            default:
                base.foregroundColor(fg).shadow(color: shadow, radius: fs * 0.1, y: fs * 0.03)
            }
        }
        .opacity(empty ? 0.6 : 1)
        .frame(maxWidth: width * 0.9, alignment: frameAlign)
        .fixedSize()
    }
}

// MARK: - スタンプ（Walkshake のオリジナル。SF Symbols と端末の書体だけで描く）

struct StickerView: View {
    let kind: Int
    var text = ""
    let unit: CGFloat

    private var mincho: String { "HiraMinProN-W6" }
    private var maru: String { "HiraMaruProN-W4" }

    var body: some View {
        let u = max(unit, 1)
        switch kind {
        case 0: // 帰り道
            VStack(spacing: u * 0.035) {
                Text("帰り道").font(.custom(mincho, size: u * 0.3)).tracking(u * 0.02)
                Rectangle().frame(width: u * 0.66, height: max(1, u * 0.012))
                Text("ON THE WAY HOME").font(.system(size: u * 0.062, weight: .semibold)).tracking(u * 0.022)
            }
            .foregroundColor(.white)
            .shadow(color: .black.opacity(0.4), radius: u * 0.03, y: u * 0.01)
        case 1: // 寄り道
            HStack(spacing: u * 0.04) {
                Image(systemName: "arrow.turn.up.right").font(.system(size: u * 0.12, weight: .heavy))
                Text("寄り道").font(.custom(maru, size: u * 0.16)).fontWeight(.heavy)
            }
            .foregroundColor(Color(hex: 0x0F1A13))
            .padding(.horizontal, u * 0.1).padding(.vertical, u * 0.055)
            .background(Capsule().fill(Studio.mint))
            .overlay(Capsule().stroke(Color.white, lineWidth: u * 0.018))
            .rotationEffect(.degrees(-6))
            .shadow(color: .black.opacity(0.25), radius: u * 0.03, y: u * 0.015)
        case 2: // きょうの空
            VStack(alignment: .leading, spacing: u * 0.02) {
                Text("TODAY'S SKY").font(.system(size: u * 0.05, weight: .bold)).tracking(u * 0.02).opacity(0.85)
                Text("きょうの空").font(.custom(maru, size: u * 0.15)).fontWeight(.heavy)
            }
            .foregroundColor(.white)
            .padding(.horizontal, u * 0.09).padding(.vertical, u * 0.07)
            .background(
                RoundedRectangle(cornerRadius: u * 0.07, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x5FB4FF), Color(hex: 0xA9DEFF)], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(alignment: .topTrailing) {
                Circle().fill(Color(hex: 0xFFE38A)).frame(width: u * 0.11, height: u * 0.11).offset(x: u * 0.035, y: -u * 0.035)
            }
            .shadow(color: .black.opacity(0.22), radius: u * 0.03, y: u * 0.015)
        case 3: // ひとやすみ
            HStack(spacing: u * 0.05) {
                Circle().stroke(Color(hex: 0x8C6A48), lineWidth: u * 0.012).frame(width: u * 0.045, height: u * 0.045)
                Image(systemName: "cup.and.saucer.fill").font(.system(size: u * 0.1))
                Text("ひとやすみ").font(.custom(mincho, size: u * 0.13))
            }
            .foregroundColor(Color(hex: 0x6B4A2B))
            .padding(.leading, u * 0.06).padding(.trailing, u * 0.1).padding(.vertical, u * 0.06)
            .background(TagShape().fill(Color(hex: 0xF6EBD6)))
            .rotationEffect(.degrees(-4))
            .shadow(color: .black.opacity(0.25), radius: u * 0.03, y: u * 0.015)
        case 4: // 散歩中
            HStack(spacing: u * 0.045) {
                Circle().fill(Studio.mint).frame(width: u * 0.045, height: u * 0.045)
                Text("散歩中").font(.system(size: u * 0.14, weight: .bold))
                Image(systemName: "figure.walk").font(.system(size: u * 0.11, weight: .semibold))
            }
            .foregroundColor(.white)
            .padding(.horizontal, u * 0.09).padding(.vertical, u * 0.06)
            .background(Capsule().fill(Color(hex: 0x111214).opacity(0.86)))
            .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: max(1, u * 0.008)))
        case 5: // また明日
            HStack(alignment: .firstTextBaseline, spacing: u * 0.04) {
                Text("また明日").font(.custom(mincho, size: u * 0.2))
                Image(systemName: "moon.stars.fill").font(.system(size: u * 0.12)).foregroundColor(Color(hex: 0xFFE38A))
            }
            .foregroundColor(.white)
            .padding(.bottom, u * 0.03)
            .overlay(alignment: .bottom) {
                Line().stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: max(1, u * 0.01), lineCap: .round, dash: [u * 0.005, u * 0.035]))
                    .frame(height: 1)
            }
            .shadow(color: .black.opacity(0.4), radius: u * 0.03, y: u * 0.01)
        case 6: // 日付（日本時間）
            let parts = text.split(separator: "|").map(String.init)
            let month = Int(parts.first ?? "") ?? 1
            let months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
            VStack(spacing: 0) {
                Text(months[max(0, min(11, month - 1))]).font(.system(size: u * 0.06, weight: .heavy)).tracking(u * 0.015)
                    .foregroundColor(.white).frame(maxWidth: .infinity).padding(.vertical, u * 0.025)
                    .background(Color(hex: 0xFF5768))
                Text(parts.count > 1 ? parts[1] : "1").font(.system(size: u * 0.2, weight: .bold, design: .rounded))
                    .foregroundColor(Color(hex: 0x18181B)).padding(.top, u * 0.01)
                Text(parts.count > 2 ? parts[2] : "").font(.system(size: u * 0.048, weight: .semibold)).tracking(u * 0.015)
                    .foregroundColor(Color(hex: 0x8A8B90)).padding(.bottom, u * 0.035)
            }
            .frame(width: u * 0.34)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: u * 0.045, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: u * 0.035, y: u * 0.015)
        case 7: // OFF DUTY
            Text("OFF DUTY").font(.system(size: u * 0.12, weight: .black)).tracking(u * 0.03)
                .foregroundColor(Color(hex: 0xFFC959))
                .padding(.horizontal, u * 0.07).padding(.vertical, u * 0.04)
                .overlay(RoundedRectangle(cornerRadius: u * 0.035).stroke(Color(hex: 0xFFC959), lineWidth: u * 0.018))
                .rotationEffect(.degrees(-7))
                .shadow(color: .black.opacity(0.35), radius: u * 0.025, y: u * 0.01)
        case 8: // ハート
            ZStack {
                Image(systemName: "heart.fill").font(.system(size: u * 0.32)).foregroundColor(.white)
                Image(systemName: "heart.fill").font(.system(size: u * 0.26)).foregroundColor(Color(hex: 0xFF6F8E))
            }
            .shadow(color: .black.opacity(0.25), radius: u * 0.03, y: u * 0.015)
        case 9: // 星
            ZStack {
                Sparkle().fill(Color(hex: 0xFFE07A)).frame(width: u * 0.3, height: u * 0.3)
                Sparkle().fill(Color.white).frame(width: u * 0.1, height: u * 0.1).offset(x: u * 0.17, y: -u * 0.12)
                Circle().fill(Color.white).frame(width: u * 0.035, height: u * 0.035).offset(x: -u * 0.16, y: u * 0.12)
            }
            .shadow(color: Color(hex: 0xFFC959).opacity(0.6), radius: u * 0.04)
        case 10: // 太陽
            ZStack {
                ForEach(0..<12, id: \.self) { i in
                    Capsule().fill(Color(hex: 0xFFB547)).frame(width: u * 0.025, height: u * 0.07)
                        .offset(y: -u * 0.17).rotationEffect(.degrees(Double(i) * 30))
                }
                Circle().fill(LinearGradient(colors: [Color(hex: 0xFFD25E), Color(hex: 0xFF9A3C)], startPoint: .top, endPoint: .bottom))
                    .frame(width: u * 0.22, height: u * 0.22)
            }
            .frame(width: u * 0.42, height: u * 0.42)
            .shadow(color: .black.opacity(0.2), radius: u * 0.025, y: u * 0.01)
        default: // 月
            ZStack {
                Image(systemName: "moon.fill").font(.system(size: u * 0.3)).foregroundColor(Color(hex: 0xFFF0B8))
                Sparkle().fill(Color.white).frame(width: u * 0.07, height: u * 0.07).offset(x: u * 0.17, y: -u * 0.1)
                Sparkle().fill(Color.white.opacity(0.85)).frame(width: u * 0.045, height: u * 0.045).offset(x: u * 0.2, y: u * 0.06)
            }
            .shadow(color: Color(hex: 0xFFF0B8).opacity(0.5), radius: u * 0.04)
        }
    }
}

private struct TagShape: Shape {
    func path(in r: CGRect) -> Path {
        let n = r.height * 0.32
        var p = Path()
        p.move(to: CGPoint(x: r.minX + n, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 6, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + 6), control: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 6))
        p.addQuadCurve(to: CGPoint(x: r.maxX - 6, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + n, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.midY))
        p.closeSubpath()
        return p
    }
}

private struct Line: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(); p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p
    }
}

/// 4つの角を持つきらめき
struct Sparkle: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), a = r.width / 2, b = r.height / 2, k: CGFloat = 0.18
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - b))
        p.addQuadCurve(to: CGPoint(x: c.x + a, y: c.y), control: CGPoint(x: c.x + a * k, y: c.y - b * k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + b), control: CGPoint(x: c.x + a * k, y: c.y + b * k))
        p.addQuadCurve(to: CGPoint(x: c.x - a, y: c.y), control: CGPoint(x: c.x - a * k, y: c.y + b * k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - b), control: CGPoint(x: c.x - a * k, y: c.y - b * k))
        p.closeSubpath()
        return p
    }
}
