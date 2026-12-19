import SwiftUI
import PhotosUI
import UIKit
import AVFoundation

/// 撮影と編集。プレビューは画面いっぱいで、撮影後も同じ画角のまま編集に切り替わる。
/// 編集は StudioDoc に積み重ね、投稿するときだけ一枚に焼き込む。
struct CameraView: View {
    enum Tool: String, CaseIterable { case filter, text, stamp, pen, mask, poll
        var name: String {
            switch self {
            case .filter: return "フィルター"
            case .text: return "文字"
            case .stamp: return "スタンプ"
            case .pen: return "ペン"
            case .mask: return "モザイク"
            case .poll: return "投票"
            }
        }
    }

    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var cam = Camera()
    @ObservedObject private var fonts = FontLoader.shared

    // 画面
    @State private var screen: CGSize = UIScreen.main.bounds.size
    @State private var insets = EdgeInsets()
    @State private var panelHeight: CGFloat = 260
    @State private var keyboard: CGFloat = 0

    // 撮影
    @State private var flashOn = false
    @State private var timer = 0
    @State private var countdown: Int?
    @State private var countTask: Task<Void, Never>?
    @State private var capturing = false
    @State private var blink: Double = 0
    @State private var screenFlash = false
    @State private var focusPoint: CGPoint?
    @State private var focusTick = 0
    @State private var exposureStart: Float?
    @State private var pinchBase: Double?
    @State private var libraryItem: PhotosPickerItem?

    // 編集
    @State private var raw: UIImage?
    @State private var base: UIImage?
    @State private var pixel: UIImage?
    @State private var tile: UIImage?
    @State private var doc = StudioDoc()
    @State private var past: [StudioDoc] = []
    @State private var future: [StudioDoc] = []
    @State private var tool: Tool?
    @State private var entry = StudioDoc()
    @State private var sel: UUID?
    @State private var strokeRedo: [StudioStroke] = []
    @State private var drawing = false
    @State private var homePreview = false
    @State private var friendsOnly = false
    /// すれ違いと友達に加え、フォロワーにもこの写真を見せる
    @State private var extended = false
    @State private var person = false
    @State private var hasText = false
    @State private var checking = false
    @State private var shotID = UUID()
    @State private var targetDay = Day.today()
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @State private var layerSizes: [UUID: CGSize] = [:]
    @State private var gestureTarget: UUID?
    @State private var gestureStart: StudioLayer?
    @State private var gestureDoc: StudioDoc?
    @State private var edgeSwipe = false
    @State private var guideX = false
    @State private var guideY = false
    @GestureState private var comparing = false

    // 道具ごとの設定
    @State private var manual = false
    @State private var control = 0
    @State private var group = PhotoLook.groups.first ?? "自然"
    @State private var bgTarget = false
    @State private var penKind = 0
    @State private var penColor = 0
    @State private var penWidth: Double = 0.018
    @State private var maskKind = 0
    @State private var maskWidth: Double = 0.09
    @FocusState private var typing: Bool

    // シート
    @State private var review = false
    @State private var audience = false
    @State private var askRetake = false
    @State private var postError: String?
    @State private var posting = false

    private var existing: [MyToday] { app.me?.record(on: app.recordDay)?.items ?? [] }
    private var aspect: CGFloat { screen.height > 0 ? screen.width / screen.height : 0.46 }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if cam.denied && raw == nil {
                deniedView
            } else if raw == nil {
                captureScreen
            } else {
                editScreen
            }
            if libraryItem != nil {
                ProgressView("写真を読み込み中…")
                    .padding(18).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        // 画面全体の大きさ（キーボードが出ても縮めない）
        .background(GeometryReader { g in
            Color.clear
                .onAppear { screen = CGSize(width: g.size.width, height: max(screen.height, g.size.height)) }
                .onChange(of: g.size) { _, v in if v.height >= screen.height - 1 || v.width != screen.width { screen = v } }
        }.ignoresSafeArea())
        .foregroundColor(.white)
        .preferredColorScheme(.dark)
        .onAppear {
            readInsets()
            cam.start()
            fonts.load()
            #if DEBUG
            debugStart()
            #endif
        }
        .onDisappear { cam.stop(); countTask?.cancel(); noticeTask?.cancel() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, countdown != nil { cancelCountdown() }
        }
        .task(id: libraryItem) { if let item = libraryItem { await importPhoto(item) } }
        .task(id: renderKey) { await renderBase() }
        .sheet(isPresented: $review) { reviewSheet }
        .sheet(isPresented: $audience) { audienceSheet }
        .sheet(isPresented: $askRetake) { retakeSheet }
    }

    // MARK: - 撮影画面

    private var captureScreen: some View {
        ZStack {
            CameraPreview(camera: cam)
                .ignoresSafeArea()
                .gesture(TapGesture(count: 2).onEnded { flipCamera() }
                    .exclusively(before: SpatialTapGesture().onEnded { v in tapFocus(v.location) }))
                .simultaneousGesture(MagnifyGesture().onChanged { v in
                    if pinchBase == nil { pinchBase = cam.zoom }
                    cam.setZoom((pinchBase ?? 1) * Double(v.magnification))
                }.onEnded { _ in pinchBase = nil })
                .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { v in
                    if BackSwipe.matches(v) { close() }
                })
            shade(edit: false).allowsHitTesting(false)
            if let p = focusPoint { focusBox(p) }
            if screenFlash { Color.white.ignoresSafeArea().allowsHitTesting(false) }
            Color.white.opacity(blink).ignoresSafeArea().allowsHitTesting(false)
            if let n = countdown {
                Text("\(n)").font(.system(size: 96, weight: .bold)).monospacedDigit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.2))
                    .ignoresSafeArea()
                    .onTapGesture { cancelCountdown() }
                    .accessibilityLabel("\(n)秒後に撮影。タップで中止")
            }
            VStack(spacing: 0) {
                captureHeader
                Spacer(minLength: 0)
                captureFooter.disabled(libraryItem != nil)
            }
            noticeView
        }
    }

    private var captureHeader: some View {
        HStack(spacing: 8) {
            glassIcon("cross", label: "閉じる") { close() }
            HStack(spacing: 1) {
                Button { flashOn.toggle(); haptic(.light); say(flashOn ? "フラッシュ オン" : "フラッシュ オフ") } label: {
                    StudioIcon(flashOn ? "flash" : "off", size: 21).frame(width: 44, height: 44)
                        .foregroundColor(flashOn ? Color(hex: 0xFFD54A) : .white)
                }
                .accessibilityLabel(flashOn ? "フラッシュ オン" : "フラッシュ オフ")
                Button { cycleTimer() } label: {
                    HStack(spacing: 1) {
                        StudioIcon("timer", size: 21)
                        if timer > 0 { Text("\(timer)").font(.system(size: 11, weight: .bold)) }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .foregroundColor(timer > 0 ? Color(hex: 0xFFD54A) : .white)
                }
                .accessibilityLabel(timer == 0 ? "セルフタイマー オフ" : "セルフタイマー \(timer)秒")
            }
            .buttonStyle(StudioPress())
            .padding(.horizontal, 3)
            .background(Glass())
            .disabled(countdown != nil || capturing)
            Spacer(minLength: 0)
            scopeButton.disabled(countdown != nil || capturing)
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    private var captureFooter: some View {
        VStack(spacing: 15) {
            HStack(spacing: 3) {
                ForEach(cam.lenses, id: \.self) { f in
                    let on = isLens(f)
                    Button { cam.setZoom(f, ramp: true); haptic(.selection) } label: {
                        Text(lensLabel(f, on: on))
                            .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                            .frame(minWidth: 44, minHeight: 44)
                            .background(Circle().fill(on ? Color.white.opacity(0.19) : .clear))
                    }
                    .buttonStyle(StudioPress())
                    .accessibilityLabel("\(lensText(f))倍")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(.vertical, 3).padding(.horizontal, 4)
            .background(Capsule().fill(Color(hex: 0x040506, alpha: 0.34)))
            .opacity(cam.lenses.count > 1 ? 1 : 0)
            .disabled(cam.lenses.count <= 1 || countdown != nil || capturing)
            .accessibilityHidden(cam.lenses.count <= 1)

            ZStack {
                HStack {
                    PhotosPicker(selection: $libraryItem, matching: .images) {
                        StudioIcon("library", size: 24).frame(width: 46, height: 46)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.14)))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.93), lineWidth: 2))
                    }
                    .buttonStyle(StudioPress())
                    .accessibilityLabel("写真を選ぶ")
                    Spacer()
                    Button { flipCamera() } label: {
                        StudioIcon("flip", size: 28).frame(width: 50, height: 50).background(Circle().fill(Color.white.opacity(0.15)))
                    }
                    .buttonStyle(StudioPress())
                    .accessibilityLabel("カメラを切り替え")
                }
                .disabled(capturing || countdown != nil)
                Button(action: shutterTapped) {
                    Circle().fill(Color.white).padding(4)
                        .overlay(Circle().stroke(Color.white, lineWidth: 4))
                        .frame(width: 82, height: 82)
                        .shadow(color: .black.opacity(0.13), radius: 6)
                }
                .buttonStyle(ShutterStyle())
                .disabled(capturing)
                .accessibilityLabel(countdown == nil ? "撮影" : "タイマーを中止")
            }
            .padding(.horizontal, 15)

            recordLabel.padding(.bottom, 5)
        }
        .padding(.horizontal, 20).padding(.bottom, 8)
    }

    private var recordLabel: some View {
        HStack(spacing: 7) {
            Circle().fill(Studio.mint).frame(width: 6, height: 6)
            Text(existing.isEmpty ? "今日の1枚目" : "今日の\(existing.count + 1)枚目")
                .font(.system(size: 13, weight: .semibold)).tracking(0.6)
        }
        .shadow(color: .black.opacity(0.5), radius: 6)
    }

    private func focusBox(_ p: CGPoint) -> some View {
        let range = cam.exposureRange
        let span = max(0.01, CGFloat(range.upperBound - range.lowerBound))
        let level = CGFloat(cam.exposure - range.lowerBound) / span
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).stroke(Color(hex: 0xFFD54A), lineWidth: 1.5)
                .frame(width: 69, height: 69)
                .position(p)
                .allowsHitTesting(false)
            VStack(spacing: 4) {
                Rectangle().fill(Color(hex: 0xFFD54A).opacity(0.7)).frame(width: 1, height: 46 * (1 - level))
                StudioIcon("sun", size: 20).foregroundColor(Color(hex: 0xFFD54A))
                Rectangle().fill(Color(hex: 0xFFD54A).opacity(0.7)).frame(width: 1, height: 46 * level)
            }
            .frame(width: 44, height: 120)
            .contentShape(Rectangle())
            .position(x: min(p.x + 62, screen.width - 24), y: p.y)
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                if exposureStart == nil { exposureStart = cam.exposure }
                cam.setExposure((exposureStart ?? 0) - Float(v.translation.height / 70))
                focusTick += 1
            }.onEnded { _ in exposureStart = nil; hideFocusLater() })
            .accessibilityElement()
            .accessibilityLabel("明るさ")
            .accessibilityAdjustableAction { d in
                cam.setExposure(cam.exposure + (d == .increment ? 0.3 : -0.3))
            }
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }

    // MARK: - 編集画面

    private var editScreen: some View {
        ZStack {
            // 見出しはキーボードで動かさない。下のパネルはキーボードの上に上がる
            VStack(spacing: 0) {
                if tool == nil { editHeader } else { toolHeader }
                Spacer(minLength: 0)
            }
            .ignoresSafeArea(.keyboard)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if let l = typingLayer {
                    // 入力中の文字は、見出しとパネルの間に大きく出す（保存される位置は変わらない）
                    LayerView(layer: { var x = l; x.angle = 0; return x }(), width: screen.width)
                        .scaleEffect(0.92)
                        .frame(maxWidth: .infinity)
                        .allowsHitTesting(false)
                    Spacer(minLength: 12)
                }
                if let t = tool { toolPanel(t) } else { editFooter }
            }
            .padding(.top, 62)
            noticeView
            if posting {
                ProgressView().tint(.white).scaleEffect(1.3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(0.35)).ignoresSafeArea()
            }
        }
        // 写真は画面いっぱいに敷き、キーボードが出ても動かさない（操作の部分だけキーボードの上に上がる）
        .background {
            ZStack(alignment: .top) {
                canvasArea
                if typingLayer != nil { Color.black.opacity(0.55).allowsHitTesting(false) }
                if tool == nil || tool == .filter || tool == .poll {
                    shade(edit: true).allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
        }
        .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86), value: tool)
    }

    /// 写真。ペンとモザイクのときは、下の操作パネルに隠れないよう全体を縮めて見せる
    private var canvasArea: some View {
        let fitted = tool == .pen || tool == .mask
        let size = fitted ? fittedSize : screen
        let top = fitted ? insets.top + 60 : 0
        return ZStack(alignment: .top) {
            if let base {
                StudioCanvas(base: showOriginal ? (raw ?? base) : base, pixel: pixel, doc: showOriginal ? StudioDoc() : doc,
                             selected: (tool == .text || tool == .stamp) ? sel : nil,
                             hideLayer: typingLayer?.id,
                             onSize: { id, s in if layerSizes[id] != s { layerSizes[id] = s } })
                    .frame(width: size.width, height: size.height)
                    .overlay { guides(size) }
                    .overlay { if homePreview && tool == nil { homeFrame(size) } }
                    .clipShape(RoundedRectangle(cornerRadius: fitted ? 12 : 0, style: .continuous))
                    .contentShape(Rectangle())
                    .gesture(canvasGesture(size))
                    .simultaneousGesture(SpatialTapGesture().onEnded { v in tapCanvas(v.location, size) })
                    .offset(y: textOffset(size))
                    .padding(.top, top)
            }
        }
        .frame(width: screen.width, height: screen.height, alignment: .top)
    }

    private var fittedSize: CGSize {
        let avail = max(200, screen.height - insets.top - 60 - panelHeight - 12)
        let h = min(avail, screen.width / aspect)
        return CGSize(width: h * aspect, height: h)
    }

    private var showOriginal: Bool { comparing && tool == .filter }

    /// 文字を打っている間、その文字がキーボードと操作パネルに隠れないよう写真ごと上へ寄せる
    private func textOffset(_ size: CGSize) -> CGFloat { 0 }

    private var typingLayer: StudioLayer? {
        guard tool == .text, typing, let id = sel else { return nil }
        return doc.layers.first { $0.id == id && $0.isText }
    }

    private func guides(_ size: CGSize) -> some View {
        ZStack {
            if guideX { Rectangle().fill(Studio.mint).frame(width: 1, height: size.height) }
            if guideY { Rectangle().fill(Studio.mint).frame(width: size.width, height: 1) }
        }
        .allowsHitTesting(false)
    }

    /// ホームでは中央の 4:5 だけが表示される。切り取られる所を暗くする
    private func homeFrame(_ size: CGSize) -> some View {
        let h = min(size.height, size.width * 1.25)
        return ZStack {
            Color.black.opacity(0.74)
                .mask(
                    Rectangle().overlay(Rectangle().frame(width: size.width, height: h).blendMode(.destinationOut))
                        .compositingGroup()
                )
            Rectangle().stroke(Color.white.opacity(0.8), lineWidth: 1).frame(width: size.width, height: h)
        }
        .allowsHitTesting(false)
    }

    private var editHeader: some View {
        HStack(spacing: 8) {
            glassIcon("back", label: "撮り直す") { askRetake = true }
            HStack(spacing: 1) {
                Button { undo() } label: { StudioIcon("undo", size: 21).frame(width: 44, height: 44) }
                    .disabled(past.isEmpty).accessibilityLabel("元に戻す")
                Button { redo() } label: { StudioIcon("redo", size: 21).frame(width: 44, height: 44) }
                    .disabled(future.isEmpty).accessibilityLabel("やり直す")
            }
            .buttonStyle(StudioPress())
            .padding(.horizontal, 3)
            .background(Glass())
            Spacer(minLength: 0)
            scopeButton
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    private var toolHeader: some View {
        HStack {
            glassIcon("cross", label: "キャンセル") { cancelTool() }
            Spacer()
            Text(toolTitle).font(.system(size: 14, weight: .semibold)).shadow(color: .black.opacity(0.55), radius: 5)
            Spacer()
            Button { doneTool() } label: {
                Text("完了").font(.system(size: 14, weight: .semibold)).foregroundColor(Studio.mint)
                    .padding(.horizontal, 17).frame(minHeight: 44)
                    .background(Capsule().fill(Color(hex: 0x101315, alpha: 0.72)))
            }
            .buttonStyle(StudioPress())
        }
        .padding(.horizontal, 16).padding(.top, 6)
    }

    private var toolTitle: String {
        guard let t = tool else { return "" }
        if t == .filter { return manual ? "調整" : (doc.look?.name ?? "フィルター") }
        return t.name
    }

    private var editFooter: some View {
        VStack(spacing: 15) {
            HStack {
                Spacer()
                Button { homePreview.toggle(); haptic(.light) } label: {
                    HStack(spacing: 6) {
                        StudioIcon("frame", size: 16)
                        Text(homePreview ? "全体に戻す" : "ホーム表示").font(.system(size: 12, weight: .semibold))
                    }
                    .padding(.horizontal, 12).frame(minHeight: 38)
                    .background(Capsule().fill(Color.black.opacity(0.53)))
                    .frame(minHeight: 44)
                }
                .buttonStyle(StudioPress())
                .accessibilityLabel(homePreview ? "全体に戻す" : "ホームでの見え方")
            }
            HStack(spacing: 0) {
                ForEach(Tool.allCases, id: \.self) { t in
                    Button { openTool(t) } label: {
                        VStack(spacing: 7) {
                            StudioIcon(t.rawValue, size: 25)
                            Text(t.name).font(.system(size: 11, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 60)
                        .overlay(alignment: .topTrailing) {
                            if toolActive(t) { Circle().fill(Studio.mint).frame(width: 6, height: 6).offset(x: -12, y: 3) }
                        }
                        .shadow(color: .black.opacity(0.4), radius: 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioPress())
                }
            }
            .padding(.horizontal, -12)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Circle().fill(Studio.mint).frame(width: 6, height: 6)
                        Text(existing.isEmpty ? "今日の記録" : "今日の記録 \(existing.count + 1)枚目").font(.system(size: 15, weight: .bold))
                    }
                    Text("今日の24時まで（日本時間）").font(.system(size: 12)).foregroundColor(Color(hex: 0xEEEEEE))
                }
                Spacer()
                Button { targetDay = Day.today(); postError = nil; review = true } label: {
                    HStack(spacing: 10) {
                        Text("投稿前の確認").font(.system(size: 15, weight: .bold)).lineLimit(1)
                        StudioIcon("next", size: 19)
                    }
                    .foregroundColor(Color(hex: 0x101113))
                    .padding(.horizontal, 15).frame(minHeight: 48)
                    .background(Capsule().fill(Color.white))
                }
                .buttonStyle(StudioPress())
                .disabled(posting)
            }
            .padding(.top, 10).padding(.bottom, 4)
            .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1) }
        }
        .padding(.horizontal, 20).padding(.bottom, 6)
    }

    private func toolActive(_ t: Tool) -> Bool {
        switch t {
        case .filter: return doc.hasColor
        case .poll: return doc.poll != nil
        case .text: return doc.layers.contains { $0.isText }
        case .stamp: return doc.layers.contains { !$0.isText }
        case .pen: return !doc.pen.isEmpty
        case .mask: return !doc.mask.isEmpty
        }
    }

    // MARK: - 道具のパネル

    private func toolPanel(_ t: Tool) -> some View {
        VStack(spacing: 9) {
            switch t {
            case .filter: filterPanel
            case .text: textPanel
            case .stamp: stampPanel
            case .pen: penPanel
            case .mask: maskPanel
            case .poll: pollPanel
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous)
                .fill(Color(hex: 0x111214, alpha: 0.93))
                .background(.ultraThinMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22, style: .continuous))
                .ignoresSafeArea(edges: .bottom)
        )
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !typing { panelHeight = $0 + insets.bottom } }
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    // フィルター
    private var filterPanel: some View {
        VStack(spacing: 9) {
            HStack(spacing: 22) {
                ForEach([false, true], id: \.self) { m in
                    Button { manual = m } label: {
                        Text(m ? "調整" : "フィルター").font(.system(size: 13, weight: .semibold))
                            .foregroundColor(manual == m ? .white : Color(hex: 0x9C9DA2))
                            .padding(.vertical, 4)
                            .overlay(alignment: .bottom) { if manual == m { Rectangle().fill(Studio.mint).frame(height: 2).offset(y: 3) } }
                            .frame(minHeight: 36)
                    }
                    .buttonStyle(StudioPress())
                }
            }
            if manual {
                sliderRow(StudioDoc.tuneNames[control], value: Binding(get: { doc.tune[control] }, set: { doc.tune[control] = $0.rounded() }),
                          range: StudioDoc.tuneRange(control), unit: "")
                chipStrip(StudioDoc.tuneNames, selected: control) { control = $0 }
                Button { doc.tune = Array(repeating: 0, count: 6) } label: { chipLabel("調整をリセット", on: false) }
                    .buttonStyle(StudioPress()).disabled(!doc.tune.contains { $0 != 0 })
            } else {
                sliderRow("強さ", value: Binding(get: { doc.amount * 100 }, set: { doc.amount = ($0 / 100).rounded(toPlaces: 2) }),
                          range: 0...100, unit: "%")
                    .disabled(doc.look == nil).opacity(doc.look == nil ? 0.45 : 1)
                chipStrip(PhotoLook.groups, selected: PhotoLook.groups.firstIndex(of: group) ?? 0) { group = PhotoLook.groups[$0] }
                lookTiles
            }
            Text("写真を長押しして元の色と比較").font(.system(size: 12)).foregroundColor(Color(hex: 0xC5C6CA))
        }
    }

    private var lookTiles: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    lookTile(nil)
                    ForEach(PhotoLook.catalog.filter { $0.group == group }) { lookTile($0) }
                }
                .padding(.horizontal, 16).padding(.vertical, 2)
            }
            .padding(.horizontal, -16)
            .onChange(of: group, initial: true) { _, g in
                if let l = doc.look, l.group == g { proxy.scrollTo(l.id, anchor: .center) } else { proxy.scrollTo("なし", anchor: .leading) }
            }
        }
    }

    private func lookTile(_ look: PhotoLook?) -> some View {
        let on = doc.look == look
        let name = look?.name ?? "なし"
        return Button {
            doc.look = look
            if look != nil && doc.amount == 0 { doc.amount = 0.8 }
            haptic(.selection)
        } label: {
            VStack(spacing: 5) {
                LookTile(source: tile, look: look)
                    .overlay(RoundedRectangle(cornerRadius: 11).stroke(on ? Studio.mint : .clear, lineWidth: 2).padding(-2))
                Text(name).font(.system(size: 11, weight: .medium)).foregroundColor(on ? Studio.mint : Color(hex: 0xCCCCCC))
            }
            .padding(3)
        }
        .buttonStyle(StudioPress())
        .id(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // 文字
    private var textPanel: some View {
        let cur = selIndex.map { doc.layers[$0] }
        return VStack(spacing: 9) {
            if let l = cur, l.isText {
                HStack(spacing: 9) {
                    TextField("文字を入力", text: Binding(get: { layer(l.id)?.text ?? "" },
                                                     set: { v in update(l.id) { $0.text = String(v.prefix(80)) } }), axis: .vertical)
                        .lineLimit(1...3)
                        .font(.system(size: 16))
                        .focused($typing)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(typing ? Studio.mint : .clear, lineWidth: 1))
                    Button { update(l.id) { $0.style = ($0.style + 1) % 3 } } label: {
                        chipLabel(["標準", "背景", "縁取り"][l.style], on: false)
                    }
                    .buttonStyle(StudioPress()).accessibilityLabel("文字の装飾")
                    Button { removeSelected() } label: { StudioIcon("trash", size: 22).frame(width: 44, height: 44) }
                        .buttonStyle(StudioPress()).accessibilityLabel("文字を削除")
                }
                HStack(spacing: 7) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(0..<4, id: \.self) { f in
                                Button { update(l.id) { $0.font = f } } label: {
                                    Text(Studio.fontNames[f]).font(Studio.font(f, size: 13))
                                        .foregroundColor(l.font == f ? Color(hex: 0x101113) : .white)
                                        .padding(.horizontal, 14).frame(minHeight: 36)
                                        .background(Capsule().fill(l.font == f ? Color.white : Color.white.opacity(0.075)))
                                }
                                .buttonStyle(StudioPress())
                            }
                        }
                    }
                    Button { update(l.id) { $0.align = ($0.align + 1) % 3 } } label: {
                        StudioIcon(["alignL", "alignC", "alignR"][l.align], size: 21).frame(width: 40, height: 40)
                    }
                    .buttonStyle(StudioPress()).accessibilityLabel(["左揃え", "中央揃え", "右揃え"][l.align])
                    Button { update(l.id) { $0.shadow.toggle() } } label: {
                        StudioIcon("shadow", size: 21).frame(width: 40, height: 40)
                            .background(Circle().fill(l.shadow ? Color.white.opacity(0.2) : .clear))
                    }
                    .buttonStyle(StudioPress()).accessibilityLabel(l.shadow ? "影 オン" : "影 オフ")
                }
                HStack(spacing: 6) {
                    Button { bgTarget.toggle() } label: {
                        Text(bgTarget ? "背景色" : "文字色").font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 10).frame(minHeight: 34)
                            .background(Capsule().fill(Color.white.opacity(0.1)))
                    }
                    .buttonStyle(StudioPress())
                    palette(selected: bgTarget ? l.bgColor : l.color) { c in
                        let bg = bgTarget
                        update(l.id) { x in
                            if bg { x.bgColor = c; if x.style == 0 { x.style = 1 } } else { x.color = c }
                        }
                    }
                }
                if !typing {
                    HStack(spacing: 12) {
                        Text("サイズ").font(.system(size: 13))
                        Slider(value: Binding(get: { layer(l.id)?.size ?? l.size }, set: { v in update(l.id) { $0.size = v } }), in: 0.03...0.3).tint(.white)
                        Text("傾き").font(.system(size: 13))
                        Slider(value: Binding(get: { layer(l.id)?.angle ?? 0 }, set: { v in update(l.id) { $0.angle = v.rounded() } }), in: -180...180).tint(.white)
                    }
                    .frame(minHeight: 37)
                }
            }
        }
    }

    // スタンプ
    private var stampPanel: some View {
        let cur = selIndex.map { doc.layers[$0] }
        return VStack(spacing: 9) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                ForEach(0..<12, id: \.self) { k in
                    Button { placeSticker(k) } label: {
                        StickerView(kind: k, text: Studio.dateStamp(), unit: 96)
                            .scaleEffect(k == 6 ? 0.72 : 0.86)
                            .frame(maxWidth: .infinity).frame(height: 62)
                            .clipped()
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(StudioPress())
                    .accessibilityLabel(Studio.stickerNames[k])
                }
            }
            if let l = cur, !l.isText {
                HStack(spacing: 12) {
                    Text("サイズ").font(.system(size: 13))
                    Slider(value: Binding(get: { layer(l.id)?.size ?? l.size }, set: { v in update(l.id) { $0.size = v } }), in: 0.35...2.6).tint(.white)
                    Text("傾き").font(.system(size: 13))
                    Slider(value: Binding(get: { layer(l.id)?.angle ?? 0 }, set: { v in update(l.id) { $0.angle = v.rounded() } }), in: -180...180).tint(.white)
                    Button { removeSelected() } label: { StudioIcon("trash", size: 22).frame(width: 44, height: 44) }
                        .buttonStyle(StudioPress()).accessibilityLabel("スタンプを削除")
                }
                .frame(minHeight: 37)
            } else {
                Text("置いたスタンプは、タップでもう一度編集できます").font(.system(size: 12)).foregroundColor(Color(hex: 0xC5C6CA))
            }
        }
    }

    // ペン
    private var penPanel: some View {
        VStack(spacing: 9) {
            HStack(spacing: 4) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(0..<4, id: \.self) { k in
                            Button { penKind = k; haptic(.selection) } label: { chipLabel(["ペン", "マーカー", "ネオン", "消しゴム"][k], on: penKind == k) }
                                .buttonStyle(StudioPress())
                        }
                    }
                }
                strokeButtons(for: \.pen)
            }
            if penKind != 3 {
                palette(selected: penColor) { penColor = $0 }
            }
            sliderRow("太さ", value: Binding(get: { penWidth * 1000 }, set: { penWidth = $0 / 1000 }), range: 5...90, unit: "")
        }
    }

    // モザイク
    private var maskPanel: some View {
        VStack(spacing: 9) {
            HStack(spacing: 4) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { k in
                            Button { maskKind = k; haptic(.selection) } label: { chipLabel(["モザイク", "塗りつぶし", "消しゴム"][k], on: maskKind == k) }
                                .buttonStyle(StudioPress())
                        }
                    }
                }
                strokeButtons(for: \.mask)
            }
            Text(maskKind == 1 ? "名札や住所など、読まれたくない文字は塗りつぶしが確実です" : "顔・車のナンバー・名札・住所・学校名などをなぞって隠せます")
                .font(.system(size: 12)).foregroundColor(Color(hex: 0xC5C6CA)).multilineTextAlignment(.center)
            sliderRow("太さ", value: Binding(get: { maskWidth * 1000 }, set: { maskWidth = $0 / 1000 }), range: 40...300, unit: "")
        }
    }

    private func strokeButtons(for key: WritableKeyPath<StudioDoc, [StudioStroke]>) -> some View {
        let canUndo = doc[keyPath: key].count > entry[keyPath: key].count
        return HStack(spacing: 0) {
            Button {
                if let s = doc[keyPath: key].popLast() { strokeRedo.append(s) }
            } label: { StudioIcon("undo", size: 21).frame(width: 44, height: 44) }
                .disabled(!canUndo).accessibilityLabel("一筆戻す")
            Button {
                if let s = strokeRedo.popLast() { doc[keyPath: key].append(s) }
            } label: { StudioIcon("redo", size: 21).frame(width: 44, height: 44) }
                .disabled(strokeRedo.isEmpty).accessibilityLabel("一筆やり直す")
        }
        .buttonStyle(StudioPress())
    }

    // 投票
    private var pollPanel: some View {
        VStack(spacing: 9) {
            Text("この写真に二択の投票を付ける").font(.system(size: 12)).foregroundColor(Color(hex: 0xC5C6CA))
            ForEach(0..<2, id: \.self) { k in
                HStack(spacing: 9) {
                    Text(k == 0 ? "A" : "B").font(.system(size: 13, weight: .semibold)).frame(width: 14)
                    TextField("選択肢を入力", text: Binding(
                        get: { (doc.poll ?? ["", ""])[k] },
                        set: { v in var p = doc.poll ?? ["", ""]; p[k] = String(v.prefix(18)); doc.poll = p }))
                        .font(.system(size: 16))
                        .padding(.horizontal, 12).frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
                    Text("\(((doc.poll ?? ["", ""])[k]).count)/18").font(.system(size: 11)).monospacedDigit().foregroundColor(Color(hex: 0x9C9DA2))
                }
            }
            if entry.poll != nil || doc.poll != nil {
                Button { doc.poll = nil; tool = nil; commit(from: entry) } label: { chipLabel("投票を外す", on: false) }
                    .buttonStyle(StudioPress())
            }
        }
    }

    // MARK: - 部品

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        HStack(spacing: 12) {
            Text(label).font(.system(size: 13)).lineLimit(1)
            Slider(value: value, in: range).tint(.white)
            Text("\(Int(value.wrappedValue.rounded()))\(unit)").font(.system(size: 13)).monospacedDigit()
                .foregroundColor(Color(hex: 0xDDDDDD)).frame(minWidth: 42, alignment: .trailing)
        }
        .frame(minHeight: 37)
    }

    private func chipLabel(_ t: String, on: Bool) -> some View {
        Text(t).font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize()
            .foregroundColor(on ? Color(hex: 0x101113) : .white)
            .padding(.horizontal, 14).frame(minHeight: 36)
            .background(Capsule().fill(on ? Color.white : Color.white.opacity(0.075)))
            .frame(minHeight: 44)
    }

    private func chipStrip(_ items: [String], selected: Int, pick: @escaping (Int) -> Void) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(Array(items.enumerated()), id: \.offset) { i, t in
                        Button { pick(i); haptic(.selection) } label: { chipLabel(t, on: i == selected) }
                            .buttonStyle(StudioPress()).id(i)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
            .onChange(of: selected, initial: true) { _, v in proxy.scrollTo(v, anchor: .center) }
        }
    }

    private func palette(selected: Int, pick: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<Studio.colors.count, id: \.self) { c in
                Button { pick(c) } label: {
                    Circle().fill(Studio.colors[c]).frame(width: 27, height: 27)
                        .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 1))
                        .padding(3)
                        .overlay(Circle().stroke(selected == c ? Color.white : .clear, lineWidth: 2))
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(StudioPress())
                .accessibilityLabel(Studio.colorNames[c])
                .accessibilityAddTraits(selected == c ? .isSelected : [])
            }
        }
    }

    private var audienceName: String {
        if friendsOnly { return "友達だけ" }
        return extended ? "今日すれ違った人・友達・フォロワー" : "今日すれ違った人と友達"
    }

    private var scopeButton: some View {
        Button { audience = true } label: {
            HStack(spacing: 5) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        StudioIcon(friendsOnly ? "people" : "eye", size: 17)
                        Text(friendsOnly ? "友達だけ" : (extended ? "すれ違い＋友達＋フォロワー" : "すれ違い＋友達"))
                    }.fixedSize()
                    Text(friendsOnly ? "友達だけ" : (extended ? "フォロワー含む" : "すれ違い＋友達")).fixedSize()
                    Text("公開範囲").fixedSize()
                }.font(.system(size: 13, weight: .semibold))
                StudioIcon("down", size: 11)
            }
            .padding(.horizontal, 10).frame(minHeight: 44)
            .background(Glass())
        }
        .buttonStyle(StudioPress())
        .accessibilityLabel("公開範囲")
        .accessibilityValue(audienceName)
        .accessibilityHint("この写真を見せる相手を変更します")
    }

    private func glassIcon(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            StudioIcon(name, size: 23).frame(width: 44, height: 44).background(Glass())
        }
        .buttonStyle(StudioPress())
        .accessibilityLabel(label)
    }

    private func shade(edit: Bool) -> some View {
        LinearGradient(stops: edit ? [
            .init(color: Color.black.opacity(0.4), location: 0), .init(color: .clear, location: 0.18),
            .init(color: .clear, location: 0.61), .init(color: Color(hex: 0x070809, alpha: 0.66), location: 0.8),
            .init(color: Color(hex: 0x090A0C, alpha: 0.93), location: 1)
        ] : [
            .init(color: Color(hex: 0x07090E, alpha: 0.39), location: 0), .init(color: .clear, location: 0.2),
            .init(color: .clear, location: 0.6), .init(color: Color(hex: 0x060709, alpha: 0.15), location: 0.7),
            .init(color: Color(hex: 0x06070A, alpha: 0.58), location: 0.93), .init(color: Color(hex: 0x060709, alpha: 0.59), location: 1)
        ], startPoint: .top, endPoint: .bottom)
        .ignoresSafeArea()
    }

    @ViewBuilder private var noticeView: some View {
        if let notice {
            VStack {
                Text(notice).font(.system(size: 13)).multilineTextAlignment(.center).lineSpacing(3)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: 0x0A0A0B, alpha: 0.83)))
                    .padding(.top, 64).padding(.horizontal, 16)
                Spacer()
            }
            .allowsHitTesting(false)
            .transition(.opacity)
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    // MARK: - シート

    /// 撮影時と投稿直前の両方から同じ選択肢を操作できる。
    private var audienceOptions: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([false, true], id: \.self) { onlyFriends in
                let selected = friendsOnly == onlyFriends
                Button {
                    friendsOnly = onlyFriends
                    if onlyFriends { extended = false }
                    haptic(.selection)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: onlyFriends ? "person.2.fill" : "arrow.left.arrow.right")
                            .frame(width: 22)
                        Text(onlyFriends ? "友達だけ" : "今日すれ違った人と友達")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 0)
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(selected ? Theme.acc : Theme.quiet)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 6).frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(onlyFriends ? "友達だけ" : "今日すれ違った人と友達")
                .accessibilityAddTraits(selected ? .isSelected : [])
                if !onlyFriends { Divider() }
            }
            if !friendsOnly {
                Divider()
                Toggle("フォロワーにも公開", isOn: $extended)
                    .font(.subheadline).tint(Theme.acc).frame(minHeight: 50)
            }
        }
        .padding(.horizontal, 14)
        .background(Theme.sheetWell, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var audienceNote: String {
        if friendsOnly { return "すれ違っていない日でも、友達なら見られます。" }
        if extended { return "このあとすれ違う人や、今日すれ違っていないフォロワーにも見えます。" }
        return "このあと今日中にすれ違う人にも見えます。"
    }

    private var reviewSheet: some View {
        ScrollView {
            SheetBox(title: existing.isEmpty ? "今日の記録を投稿" : "今日の記録に追加") {
                HStack(spacing: 14) {
                    if let base {
                        StudioCanvas(base: base, pixel: pixel, doc: doc)
                            .frame(width: 64, height: 64 / aspect)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityLabel("投稿する写真")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(audienceName).font(.callout.bold())
                        Text("\(dayLabel(targetDay)) 24時まで（日本時間）")
                            .font(.footnote).foregroundColor(Theme.quiet)
                        if let p = doc.poll { Text("投票　\(p[0]) ／ \(p[1])").font(.footnote) }
                    }
                }.padding(.vertical, 8)
                audienceOptions.padding(.top, 8)
                Text(audienceNote).font(.footnote).foregroundColor(Theme.quiet).padding(.vertical, 10)
                Label(privacyReminder, systemImage: "eye")
                    .font(.footnote).foregroundColor(Theme.bare).fixedSize(horizontal: false, vertical: true)
                if let postError {
                    Text(postError).font(.subheadline).foregroundColor(Theme.red).padding(.top, 12)
                }
                Btn(submitTitle) { Task { await post() } }
                    .padding(.top, 16).disabled(checking)
                Btn("編集に戻る", kind: .bare) { review = false }
            }
            .disabled(posting)
        }
        .interactiveDismissDisabled(posting)
        .presentationDetents([.fraction(0.82), .large])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
    }

    private var submitTitle: String {
        if posting { return "投稿中…" }
        if checking { return "写真を確認中…" }
        return existing.isEmpty ? "投稿する" : "追加する"
    }

    private var privacyReminder: String {
        if checking { return "人や文字の写り込みを端末上で確認しています。" }
        if person && hasText { return "顔や名札、住所などは編集画面で隠せます。" }
        if person { return "人が写っています。公開してよいか確認しましょう。" }
        if hasText { return "文字が写っています。名札や住所は編集画面で隠せます。" }
        return "名前や住所などの写り込みを確認しましょう。"
    }

    private var audienceSheet: some View {
        ScrollView {
            SheetBox(title: "この写真を見せる人") {
                audienceOptions
                Hint(audienceNote).padding(.top, 12)
                Small("公開は今日の24時まで（日本時間）")
                Btn("完了") { audience = false }.padding(.top, 18)
            }
        }
        .presentationDetents([.height(430), .large])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
    }

    private var retakeSheet: some View {
        SheetBox(title: "撮り直しますか？") {
            Hint("この写真の編集内容は消えます。")
            Btn("撮り直す") { askRetake = false; retake() }.padding(.top, 12)
            Btn("編集に戻る", kind: .bare) { askRetake = false }
        }
        .fitSheet()
    }

    private var deniedView: some View {
        PageScreen(title: "今日の記録") {
            Art(icon: "lock")
            H2("カメラはオフです")
            Hint("端末の写真からも投稿できます。撮影するには設定でカメラを許可してください。")
            PhotosPicker(selection: $libraryItem, matching: .images) {
                Text("写真を選ぶ").font(.callout.weight(.semibold)).foregroundColor(.black)
                    .frame(maxWidth: .infinity, minHeight: 49)
                    .background(Theme.text, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }.disabled(libraryItem != nil)
            Btn("設定を開く", kind: .minor) {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            }
        }
    }

    // MARK: - 撮影の動き

    private func isLens(_ f: Double) -> Bool {
        let sorted = cam.lenses.sorted()
        guard let i = sorted.firstIndex(of: f) else { return false }
        let next = i + 1 < sorted.count ? sorted[i + 1] : .infinity
        return cam.zoom >= f - 0.04 && cam.zoom < next - 0.04
    }

    private func lensText(_ f: Double) -> String { f == 0.5 ? "0.5" : String(Int(f)) }

    private func lensLabel(_ f: Double, on: Bool) -> String {
        guard on else { return lensText(f) }
        let z = cam.zoom
        if abs(z - f) < 0.05 { return lensText(f) + "×" }
        return String(format: z < 10 ? "%.1f" : "%.0f", z) + "×"
    }

    private func close() {
        countTask?.cancel()
        dismiss()
    }

    private func flipCamera() {
        guard raw == nil, !capturing, countdown == nil, libraryItem == nil else { return }
        haptic(.light)
        focusPoint = nil
        cam.flip()
    }

    private func cycleTimer() {
        timer = timer == 0 ? 3 : (timer == 3 ? 10 : 0)
        haptic(.light)
        say(timer == 0 ? "タイマー オフ" : "\(timer)秒後に撮影")
    }

    private func tapFocus(_ p: CGPoint) {
        guard countdown == nil else { return }
        cam.focus(at: p)
        withAnimation(.easeOut(duration: 0.15)) { focusPoint = p }
        focusTick += 1
        haptic(.light)
        hideFocusLater()
    }

    private func hideFocusLater() {
        let tick = focusTick
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            if tick == focusTick, exposureStart == nil { withAnimation { focusPoint = nil } }
        }
    }

    private func shutterTapped() {
        if countdown != nil { cancelCountdown(); return }
        guard !capturing, libraryItem == nil else { return }
        if timer > 0 {
            countdown = timer
            countTask = Task { @MainActor in
                for n in stride(from: timer, to: 0, by: -1) {
                    guard !Task.isCancelled else { return }
                    countdown = n
                    haptic(.light)
                    do { try await Task.sleep(for: .seconds(1)) } catch { return }
                }
                guard !Task.isCancelled else { return }
                countdown = nil
                capture()
            }
        } else {
            capture()
        }
    }

    private func cancelCountdown() {
        countTask?.cancel()
        countTask = nil
        countdown = nil
        say("タイマーを中止しました")
    }

    private func capture() {
        guard !capturing, raw == nil, libraryItem == nil, scenePhase == .active else { return }
        capturing = true
        focusPoint = nil
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        let useScreenFlash = flashOn && (cam.front || !cam.hasFlash)
        let go = {
            guard scenePhase == .active, raw == nil else {
                screenFlash = false; capturing = false; return
            }
            #if targetEnvironment(simulator)
            let take: (Bool, @escaping (UIImage?) -> Void) -> Void = { _, done in done(nil) }
            #else
            guard cam.running, cam.session.isRunning, !cam.session.inputs.isEmpty, !cam.session.outputs.isEmpty else {
                screenFlash = false; capturing = false
                say("カメラを使えません。左下から写真を選べます。")
                return
            }
            let take: (Bool, @escaping (UIImage?) -> Void) -> Void = { f, done in cam.shoot(flash: f, done) }
            #endif
            take(flashOn && !useScreenFlash) { shot in
                screenFlash = false
                capturing = false
                var img = shot
                #if targetEnvironment(simulator)
                if img == nil { img = Self.simulatorPhoto() }
                #endif
                guard let img else { toast("撮れませんでした"); return }
                if !reduceMotion {
                    blink = flashOn ? 1 : 0.32
                    withAnimation(.easeOut(duration: flashOn ? 0.3 : 0.15)) { blink = 0 }
                }
                enterEdit(img.covered(aspect: aspect, width: 1080))
            }
        }
        if useScreenFlash {
            screenFlash = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { go() }
        } else {
            go()
        }
    }

    @MainActor private func importPhoto(_ item: PhotosPickerItem) async {
        defer { if libraryItem == item { libraryItem = nil } }
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else {
            if !Task.isCancelled { toast("この写真は読み込めませんでした") }
            return
        }
        guard !Task.isCancelled, libraryItem == item, !capturing, raw == nil else { return }
        enterEdit(img.covered(aspect: aspect, width: 1080))
    }

    private func enterEdit(_ img: UIImage) {
        readInsets()
        raw = img
        base = img
        pixel = nil
        tile = img.squared(144)
        doc = StudioDoc()
        entry = doc
        past = []; future = []
        tool = nil; sel = nil
        homePreview = false
        layerSizes = [:]
        shotID = UUID()
        person = false; hasText = false
        cam.stop()
        checking = true
        let id = shotID
        Task { @MainActor in
            let r = await PhotoCheck.check(img)
            guard shotID == id else { return }
            person = r.person; hasText = r.text
            checking = false
            if r.text { showNotice("文字が写っています。名札や住所はモザイクで隠せます") }
            else if r.person { showNotice("人が写っています。公開範囲は右上で選べます") }
        }
    }

    private func retake() {
        extended = false
        raw = nil; base = nil; pixel = nil; tile = nil
        doc = StudioDoc(); past = []; future = []
        tool = nil; sel = nil; homePreview = false
        checking = false; shotID = UUID()
        notice = nil
        cam.resume()
    }

    // MARK: - 編集の動き

    private struct RenderKey: Equatable { var look: PhotoLook?; var amount: Double; var tune: [Double]; var wantPixel: Bool; var shot: UUID }
    private var renderKey: RenderKey {
        RenderKey(look: doc.look, amount: doc.amount, tune: doc.tune, wantPixel: tool == .mask || !doc.mask.isEmpty, shot: shotID)
    }

    @MainActor private func renderBase() async {
        guard let raw else { return }
        let key = renderKey
        do { try await Task.sleep(for: .milliseconds(30)) } catch { return }
        let out: UIImage
        if doc.hasColor {
            guard let r = await LookRenderer.shared.renderStudio(raw, edit: key.look == nil ? PhotoEdit() : PhotoEdit(look: key.look, intensity: key.amount), tune: key.tune) else { return }
            out = r
        } else { out = raw }
        guard !Task.isCancelled, renderKey == key else { return }
        base = out
        if key.wantPixel { pixel = await LookRenderer.shared.pixelated(out) }
    }

    private func layer(_ id: UUID) -> StudioLayer? { doc.layers.first { $0.id == id } }

    private func update(_ id: UUID, _ change: (inout StudioLayer) -> Void) {
        guard let i = doc.layers.firstIndex(where: { $0.id == id }) else { return }
        change(&doc.layers[i])
    }

    private var selIndex: Int? { sel.flatMap { id in doc.layers.firstIndex { $0.id == id } } }

    private func commit(from old: StudioDoc) {
        guard old != doc else { return }
        past.append(old)
        if past.count > 35 { past.removeFirst() }
        future = []
    }

    private func undo() {
        guard let p = past.popLast() else { return }
        future.append(doc); doc = p; haptic(.light)
    }

    private func redo() {
        guard let n = future.popLast() else { return }
        past.append(doc); doc = n; haptic(.light)
    }

    private func openTool(_ t: Tool, select: UUID? = nil) {
        entry = doc
        strokeRedo = []
        notice = nil
        homePreview = false
        sel = select
        switch t {
        case .text:
            if select == nil {
                var l = StudioLayer()
                l.y = 0.36
                doc.layers.append(l)
                sel = l.id
            }
            tool = t
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { typing = true }
            return
        case .filter:
            manual = false
            if let g = doc.look?.group { group = g }
        case .poll:
            if doc.poll == nil { doc.poll = ["", ""] }
        default: break
        }
        tool = t
    }

    private func doneTool() {
        guard let t = tool else { return }
        if t == .poll, let p = doc.poll {
            let a = p[0].trimmingCharacters(in: .whitespacesAndNewlines), b = p[1].trimmingCharacters(in: .whitespacesAndNewlines)
            if a.isEmpty && b.isEmpty && entry.poll == nil { doc.poll = nil }
            else if a.isEmpty || b.isEmpty { say("選択肢を2つとも入力してください"); return }
            else if a == b { say("違う選択肢を2つ入力してください"); return }
            else if NG.bad(a) || NG.bad(b) { say("使えない言葉が入っています"); return }
            else { doc.poll = [a, b] }
        }
        if t == .text {
            doc.layers.removeAll { $0.isText && $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }
        typing = false
        commit(from: entry)
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) { tool = nil }
        sel = nil
        guideX = false; guideY = false
    }

    private func cancelTool() {
        typing = false
        doc = entry
        strokeRedo = []
        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) { tool = nil }
        sel = nil
    }

    private func removeSelected() {
        guard let i = selIndex else { return }
        doc.layers.remove(at: i)
        sel = nil
        haptic(.light)
        if tool == .text { doneTool() }
    }

    private func placeSticker(_ k: Int) {
        haptic(.selection)
        let date = k == 6 ? Studio.dateStamp() : ""
        if let i = selIndex, !doc.layers[i].isText {
            doc.layers[i].sticker = k
            doc.layers[i].text = date
            return
        }
        var l = StudioLayer()
        l.sticker = k; l.text = date; l.size = 1
        l.x = 0.5; l.y = 0.42
        doc.layers.append(l)
        sel = l.id
    }

    private func hit(_ p: CGPoint, _ size: CGSize, kinds: (StudioLayer) -> Bool = { _ in true }) -> UUID? {
        for l in doc.layers.reversed() where kinds(l) {
            let s = layerSizes[l.id] ?? CGSize(width: 90, height: 44)
            let dx = p.x - l.x * size.width, dy = p.y - l.y * size.height
            let a = -l.angle * .pi / 180
            let rx = dx * cos(a) - dy * sin(a), ry = dx * sin(a) + dy * cos(a)
            if abs(rx) <= s.width / 2 + 18 && abs(ry) <= s.height / 2 + 18 { return l.id }
        }
        return nil
    }

    private func tapCanvas(_ p: CGPoint, _ size: CGSize) {
        switch tool {
        case nil:
            if homePreview { return }
            guard let id = hit(p, size), let l = doc.layers.first(where: { $0.id == id }) else { return }
            openTool(l.isText ? .text : .stamp, select: id)
        case .text?:
            if let id = hit(p, size, kinds: { $0.isText }), id != sel {
                doc.layers.removeAll { $0.id == sel && $0.text.isEmpty }
                sel = id
                typing = true
            }
        case .stamp?:
            sel = hit(p, size, kinds: { !$0.isText })
        default: break
        }
    }

    /// 写真の上の指の動き。ペン・モザイクでは描き、それ以外では文字やスタンプを動かす（2本指で拡大縮小・回転）
    private func canvasGesture(_ size: CGSize) -> AnyGesture<Void> {
        switch tool {
        case .pen?, .mask?:
            return AnyGesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { v in drawStroke(v.location, size) }
                .onEnded { _ in drawing = false }
                .map { _ in () })
        case .filter?:
            return AnyGesture(LongPressGesture(minimumDuration: 0.15).sequenced(before: DragGesture(minimumDistance: 0))
                .updating($comparing) { value, held, _ in if case .second(true, _) = value { held = true } }
                .map { _ in () })
        case .poll?:
            return AnyGesture(TapGesture().map { _ in () })
        default:
            let g = SimultaneousGesture(DragGesture(minimumDistance: 3, coordinateSpace: .local),
                                        SimultaneousGesture(MagnifyGesture(), RotateGesture()))
            return AnyGesture(g
                .onChanged { v in moveLayer(drag: v.first, mag: v.second?.first, rot: v.second?.second, size: size) }
                .onEnded { v in endMove(v.first) }
                .map { _ in () })
        }
    }

    private func drawStroke(_ loc: CGPoint, _ size: CGSize) {
        let p = CGPoint(x: min(max(loc.x / size.width, 0), 1), y: min(max(loc.y / size.height, 0), 1))
        let isPen = tool == .pen
        if !drawing {
            drawing = true
            strokeRedo = []
            let kind: StudioStroke.Kind = isPen ? [.ink, .marker, .neon, .erase][penKind] : [.pixel, .cover, .erase][maskKind]
            let s = StudioStroke(kind: kind, color: penColor, width: isPen ? penWidth : maskWidth, points: [p])
            if isPen { doc.pen.append(s) } else { doc.mask.append(s) }
            return
        }
        if isPen {
            guard var s = doc.pen.popLast() else { return }
            if let last = s.points.last, hypot(last.x - p.x, last.y - p.y) < 0.002 { doc.pen.append(s); return }
            s.points.append(p); doc.pen.append(s)
        } else {
            guard var s = doc.mask.popLast() else { return }
            if let last = s.points.last, hypot(last.x - p.x, last.y - p.y) < 0.002 { doc.mask.append(s); return }
            s.points.append(p); doc.mask.append(s)
        }
    }

    private func moveLayer(drag: DragGesture.Value?, mag: MagnifyGesture.Value?, rot: RotateGesture.Value?, size: CGSize) {
        if gestureTarget == nil && !edgeSwipe {
            let start = drag?.startLocation ?? mag?.startLocation ?? .zero
            if tool == nil, let d = drag, d.startLocation.x < 30, mag == nil {
                edgeSwipe = true
                return
            }
            let allowed: (StudioLayer) -> Bool = { l in
                switch tool {
                case .text?: return l.isText
                case .stamp?: return !l.isText
                default: return true
                }
            }
            var target = hit(start, size, kinds: allowed)
            if target == nil, mag != nil || rot != nil, let s = sel, tool == .text || tool == .stamp { target = s }
            guard let id = target, let l = doc.layers.first(where: { $0.id == id }) else { return }
            gestureTarget = id
            gestureStart = l
            gestureDoc = doc
            if tool == .text || tool == .stamp { sel = id }
        }
        guard !edgeSwipe, let id = gestureTarget, let s = gestureStart, let i = doc.layers.firstIndex(where: { $0.id == id }) else { return }
        var l = doc.layers[i]
        if let d = drag {
            var x = s.x + d.translation.width / size.width
            var y = s.y + d.translation.height / size.height
            let snapX = abs(x - 0.5) < 0.014, snapY = abs(y - 0.5) < 0.01
            if snapX != guideX, snapX { haptic(.selection) }
            guideX = snapX; guideY = snapY
            if snapX { x = 0.5 }
            if snapY { y = 0.5 }
            l.x = min(max(x, 0.04), 0.96)
            l.y = min(max(y, 0.05), 0.95)
        }
        if let m = mag {
            let k = Double(m.magnification)
            l.size = l.isText ? min(max(s.size * k, 0.03), 0.3) : min(max(s.size * k, 0.35), 2.6)
        }
        if let r = rot {
            var a = s.angle + r.rotation.degrees
            while a > 180 { a -= 360 }
            while a < -180 { a += 360 }
            if abs(a) < 3 { a = 0 }
            l.angle = a
        }
        doc.layers[i] = l
    }

    private func endMove(_ drag: DragGesture.Value?) {
        defer { gestureTarget = nil; gestureStart = nil; gestureDoc = nil; guideX = false; guideY = false; edgeSwipe = false }
        if edgeSwipe {
            if let d = drag, BackSwipe.matches(d) { askRetake = true }
            return
        }
        if tool == nil, let old = gestureDoc { commit(from: old) }
    }

    // MARK: - 投稿

    private func postingError(_ message: String) {
        postError = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }

    private func confirmNewDay() {
        targetDay = Day.today()
        extended = false
        postingError("日付が変わりました。\(dayLabel(targetDay))の公開範囲をもう一度確認してください。")
    }

    private func post() async {
        guard review, !posting, !checking, let raw else { return }
        guard Day.today() == targetDay else { confirmNewDay(); return }
        posting = true
        postError = nil
        defer { posting = false }
        // 高画質の原画からもう一度作り直してから焼き込む（プレビュー用の画像は使わない）
        var full = raw
        if doc.hasColor {
            guard let r = await LookRenderer.shared.renderStudio(raw, edit: doc.photoEdit, tune: doc.tune) else {
                postingError("写真を用意できませんでした。もう一度お試しください。"); return
            }
            full = r
        }
        var px: UIImage? = nil
        if doc.mask.contains(where: { $0.kind == .pixel }) {
            px = await LookRenderer.shared.pixelated(full)
            guard px != nil else {
                postingError("モザイクを反映できなかったため、投稿を中止しました。")
                return
            }
        }
        guard let image = StudioCanvas.export(base: full, pixel: px, doc: doc) else {
            postingError("写真を用意できませんでした。もう一度お試しください。"); return
        }
        let adding = !existing.isEmpty
        let p = doc.poll.map { ($0[0], $0[1]) }
        let e = await app.upload(image: image, shotID: shotID, day: targetDay,
                                 scope: friendsOnly ? "friends" : (extended ? "extended" : "all"), person: person, poll: p)
        if let e {
            if e.contains("日付") {
                confirmNewDay()
            } else if e.contains("つながらない") || e == "上げられなかった" {
                postingError("投稿を確認できません。編集内容はこのまま、通信を確認して再度お試しください。")
            } else {
                postingError(e)
            }
            return
        }
        review = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        toast(adding ? "今日の記録に追加しました" : "今日の記録を始めました")
        let day = targetDay
        dismiss()
        if nav.tab == .home && nav.path.isEmpty && app.home?.showsJournal == true { return }
        if nav.path.last != .record(day) { nav.push(.record(day)) }
    }

    // MARK: - その他

    private func dayLabel(_ d: String) -> String {
        let p = d.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let dd = Int(p[2]) else { return d }
        return "\(m)月\(dd)日"
    }

    /// 画面の上下の安全領域。ウインドウから直接読む（キーボードの影響を受けない）
    private func readInsets() {
        let w = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        if let i = w?.safeAreaInsets { insets = EdgeInsets(top: i.top, leading: i.left, bottom: i.bottom, trailing: i.right) }
        if let b = w?.bounds.size, b.height > 0 { screen = b }
    }

    private func showNotice(_ s: String) {
        noticeTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { notice = s }
        UIAccessibility.post(notification: .announcement, argument: s)
        noticeTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { notice = nil } }
        }
    }

    private func say(_ s: String) { showNotice(s) }

    private enum Haptic { case light, selection }
    private func haptic(_ h: Haptic) {
        switch h {
        case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    #if DEBUG
    /// シミュレーターの確認用（配布版には入らない）
    private func debugStart() {
        let d = UserDefaults.standard
        guard d.string(forKey: "debugShoot") == "1" else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            enterEdit(Self.simulatorPhoto().covered(aspect: aspect, width: 1080))
            if d.string(forKey: "debugSample") == "1" {
                var a = StudioLayer(); a.text = "帰り道"; a.y = 0.33; a.size = 0.12; a.font = 1
                var b = StudioLayer(); b.text = "DEC 15"; b.y = 0.39; b.size = 0.035; b.font = 0
                var c = StudioLayer(); c.sticker = 9; c.size = 0.8; c.x = 0.72; c.y = 0.28; c.angle = 11
                var e = StudioLayer(); e.sticker = 6; e.text = Studio.dateStamp(); e.x = 0.2; e.y = 0.62; e.size = 1
                doc.layers = [a, b, c, e]
                doc.pen = [StudioStroke(kind: .neon, color: 4, width: 0.014,
                                        points: (0..<20).map { CGPoint(x: 0.15 + Double($0) * 0.035, y: 0.5 + sin(Double($0) / 3) * 0.03) })]
                doc.mask = [StudioStroke(kind: .pixel, width: 0.12, points: [CGPoint(x: 0.6, y: 0.62), CGPoint(x: 0.8, y: 0.64)])]
                past = [StudioDoc()]
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                switch d.string(forKey: "debugTool") ?? "" {
                case "filter": openTool(.filter); doc.look = PhotoLook.catalog[1]
                case "adjust": openTool(.filter); manual = true; doc.tune[3] = 40
                case "text": if let t = doc.layers.first(where: { $0.isText }) { openTool(.text, select: t.id) } else { openTool(.text) }
                case "stamp": openTool(.stamp)
                case "pen": openTool(.pen)
                case "mask": openTool(.mask)
                case "poll": openTool(.poll); doc.poll = ["カレー", "ラーメン"]
                case "preview": homePreview = true
                case "review": review = true
                default: break
                }
                if d.string(forKey: "debugExport") == "1" { Task { await debugExport() } }
            }
        }
    }

    /// 投稿と同じ手順で一枚に焼き込み、アプリの書類フォルダに保存する（確認用）
    @MainActor private func debugExport() async {
        guard let raw else { return }
        doc.look = PhotoLook.catalog[7]; doc.tune[5] = 30
        let t0 = Date()
        guard let full = await LookRenderer.shared.renderStudio(raw, edit: doc.photoEdit, tune: doc.tune) else { return }
        let px = await LookRenderer.shared.pixelated(full)
        guard let img = StudioCanvas.export(base: full, pixel: px, doc: doc) else { return }
        let ms = Int(Date().timeIntervalSince(t0) * 1000)
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? img.jpegData(compressionQuality: 0.86)?.write(to: dir.appendingPathComponent("export.jpg"))
        let info = "\(Int(img.size.width * img.scale))x\(Int(img.size.height * img.scale)) \(ms)ms jpeg=\(img.jpegData(compressionQuality: 0.86)?.count ?? 0)"
        try? info.write(to: dir.appendingPathComponent("export.txt"), atomically: true, encoding: .utf8)
    }
    #endif

    #if targetEnvironment(simulator)
    /// シミュレーターにはカメラがないので、確認用の空の色（配布版には入らない）
    static func simulatorPhoto() -> UIImage {
        let size = CGSize(width: 1500, height: 2000)
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { c in
            let colors = [UIColor(red: 0.24, green: 0.36, blue: 0.62, alpha: 1).cgColor,
                          UIColor(red: 0.95, green: 0.6, blue: 0.42, alpha: 1).cgColor,
                          UIColor(red: 0.2, green: 0.16, blue: 0.2, alpha: 1).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.62, 1])!
            c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }
    #else
    static func simulatorPhoto() -> UIImage { UIImage() }
    #endif
}

// MARK: - 共通の小さな部品

struct StudioIcon: View {
    let name: String
    var size: CGFloat
    init(_ name: String, size: CGFloat = 23) { self.name = name; self.size = size }
    var body: some View {
        Image("c." + name).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 半透明の黒とぼかし
struct Glass: View {
    var body: some View {
        Capsule().fill(Color(hex: 0x0B0C0E, alpha: 0.44)).background(Material.ultraThinMaterial.opacity(0.6), in: Capsule())
    }
}

/// 押すと少し縮む
struct StudioPress: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? 1 : 0.42)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// シャッター：押すと中の白が縮む
struct ShutterStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct LookTile: View {
    let source: UIImage?
    let look: PhotoLook?
    @State private var image: UIImage?

    var body: some View {
        Color.white.opacity(0.06).frame(width: 53, height: 62)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else { ProgressView().controlSize(.small) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .task(id: source != nil) {
                guard let source else { return }
                let r = look == nil ? source : await LookRenderer.shared.render(source, edit: PhotoEdit(look: look))
                if !Task.isCancelled { image = r ?? source }
            }
    }
}

extension Double {
    func rounded(toPlaces p: Int) -> Double {
        let k = pow(10, Double(p)); return (self * k).rounded() / k
    }
}
