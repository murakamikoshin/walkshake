import SwiftUI
import AVFoundation
import UIKit

/// アプリ内のカメラ（外側のカメラだけ・角丸の四角で撮る）
final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    @Published var denied = false
    private var onPhoto: ((UIImage?) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.configure() : (self.denied = true) }
            }
        default: denied = true
        }
    }

    private func configure() {
        queue.async {
            if self.session.inputs.isEmpty {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo
                if let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let input = try? AVCaptureDeviceInput(device: dev), self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                if self.session.canAddOutput(self.output) { self.session.addOutput(self.output) }
                self.session.commitConfiguration()
            }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }

    func shoot(_ done: @escaping (UIImage?) -> Void) {
        onPhoto = done
        queue.async {
            let s = AVCapturePhotoSettings()
            if let c = self.output.connection(with: .video) { c.videoRotationAngle = 90 }
            self.output.capturePhoto(with: s, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let img = photo.fileDataRepresentation().flatMap { UIImage(data: $0) }
        DispatchQueue.main.async { self.onPhoto?(img?.normalized()); self.onPhoto = nil }
    }
}

extension UIImage {
    /// 向きの情報を画素に焼き込む
    func normalized() -> UIImage {
        if imageOrientation == .up { return self }
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    final class V: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> V {
        let v = V(); v.preview.session = session; v.preview.videoGravity = .resizeAspectFill; return v
    }
    func updateUIView(_ uiView: V, context: Context) {}
}

/// 撮る：インスタと同じく縦長の全画面。シャッターの下（か横スワイプ）で「投稿」と「ストーリー」を切り替える。
/// 投稿＝今日の1枚（1日1回・上げるまで何度でも撮り直せる・上げたら変えられない・4:5）／ストーリー（何枚でも・2択の投票・9:16）
struct CameraView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var cam = Camera()

    @State private var mode: String
    init(start: String = "today") { _mode = State(initialValue: start) }
    @State private var raw: UIImage?
    @State private var filter: PhotoFilter = .none
    @State private var shown: UIImage?
    @State private var scope = "all"
    @State private var person = false
    @State private var hasText = false
    @State private var checking = false
    @State private var pollOn = false
    @State private var pollA = ""
    @State private var pollB = ""
    @State private var posting = false
    @State private var error: String?
    @State private var confirmPost = false
    @State private var flash = false

    @State private var needsAsk = AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined

    private var todayDone: Bool { app.me?.todayPost != nil }

    /// 今日の1枚は4:5（インスタの投稿と同じ）、ストーリーは9:16（全画面）
    private var aspect: CGFloat { mode == "today" ? 4.0 / 5.0 : 9.0 / 16.0 }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                ZStack {
                    if let img = shown {
                        Color.black
                        Image(uiImage: img).resizable().scaledToFit()
                    } else if cam.denied {
                        VStack(spacing: 12) {
                            Text("カメラが使えない").font(.system(size: 16, weight: .bold))
                            Button("設定を開く") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                                .font(.system(size: 14, weight: .semibold))
                        }
                    } else {
                        CameraPreview(session: cam.session)
                        if mode == "today" {
                            // 今日の1枚で写る範囲（4:5）の外を暗くする
                            GeometryReader { g in
                                let h = g.size.width / aspect
                                let pad = max(0, (g.size.height - h) / 2)
                                VStack(spacing: 0) {
                                    Color.black.opacity(0.55).frame(height: pad)
                                    Spacer()
                                    Color.black.opacity(0.55).frame(height: pad)
                                }
                            }
                            .allowsHitTesting(false)
                        }
                    }
                    if flash { Color.white }
                    if checking { ProgressView().tint(.white) }

                    // 上：閉じる・今日の1枚／ストーリー
                    VStack {
                        HStack {
                            Button { dismiss() } label: {
                                Image(systemName: "xmark").font(.system(size: 20, weight: .bold)).frame(width: 44, height: 44)
                                    .background(Circle().fill(Color.black.opacity(0.35)))
                            }
                            .accessibilityLabel("閉じる")
                            Spacer()
                            scopeButton
                        }
                        .padding(10)
                        Spacer()
                        if raw != nil { overlayControls.padding(.bottom, 12) }
                        else if mode == "today" && todayDone {
                            Text("今日の投稿はもう上げた。ストーリーなら何枚でも").font(.system(size: 14, weight: .bold))
                                .padding(.horizontal, 14).frame(height: 34).background(Capsule().fill(Color.black.opacity(0.5))).padding(.bottom, 16)
                        }
                    }
                }
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .gesture(DragGesture(minimumDistance: 30).onEnded { v in
                    // インスタと同じく、横にスワイプで投稿／ストーリーを切り替え
                    guard raw == nil, abs(v.translation.width) > abs(v.translation.height) else { return }
                    withAnimation(.easeOut(duration: 0.2)) { mode = v.translation.width < 0 ? "story" : "today" }
                })
                .frame(maxHeight: .infinity, alignment: .top)

                bottomBar.padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 8)
            }
        }
        .foregroundColor(.white)
        .overlay {
            if needsAsk { CameraPermissionView { needsAsk = false; cam.start() } }
        }
        .onAppear {
            if !needsAsk { cam.start() }
            if todayDone { mode = "story" }
        }
        .onDisappear { cam.stop() }
        .alert(hasText ? "文字が写ってる。名札や住所が見えてない？" : (mode == "today" ? "投稿したら変えられない" : "上げる？"), isPresented: $confirmPost) {
            Button("上げる") { Task { await post() } }
            Button("やめる", role: .cancel) {}
        } message: {
            Text(mode == "today" ? "投稿は1日1回だけ" : "すれ違ってから24時間の人だけが見られる")
        }
    }

    private func modeTab(_ m: String, _ t: String) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2)) { mode = m } } label: {
            VStack(spacing: 4) {
                Text(t).font(.system(size: 15, weight: .semibold)).foregroundColor(mode == m ? Theme.ink : Theme.mute)
                Circle().fill(mode == m ? Theme.ink : Color.clear).frame(width: 5, height: 5)
            }
            .frame(minWidth: 64, minHeight: 44)
        }
        .accessibilityLabel(t + (mode == m ? "、選択中" : ""))
    }

    private var scopeButton: some View {
        Button { scope = scope == "all" ? "friends" : "all" } label: {
            HStack(spacing: 6) {
                Image(systemName: scope == "all" ? "person.2" : "person.crop.circle.badge.checkmark").font(.system(size: 14, weight: .bold))
                Text(scope == "all" ? "みんな" : "友達だけ").font(.system(size: 14, weight: .semibold))
            }
            .padding(.horizontal, 14).frame(width: 110, height: 40).background(Capsule().fill(Theme.s1))
        }
        .accessibilityLabel("見せる相手：\(scope == "all" ? "みんな" : "友達だけ")")
    }

    /// 撮ったあと写真の上に重ねるもの：加工・人が写ってる知らせ・投票
    private var overlayControls: some View {
        VStack(spacing: 10) {
            if person {
                Text(scope == "friends" ? "人が写ってるので、友達だけに見せる" : "人が写ってる。すれ違った人には見えない")
                    .font(.system(size: 13, weight: .bold)).padding(.horizontal, 12).frame(height: 30)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
            }
            if mode == "story" {
                if pollOn {
                    HStack(spacing: 8) {
                        pollField($pollA, "A")
                        pollField($pollB, "B")
                        Button { pollOn = false; pollA = ""; pollB = "" } label: { Image(systemName: "xmark").frame(width: 36, height: 36) }
                            .accessibilityLabel("投票をやめる")
                    }
                    .padding(.horizontal, 12)
                } else {
                    Button { pollOn = true } label: {
                        Label("2択の投票", systemImage: "chart.bar.xaxis").font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 14).frame(height: 34).background(Capsule().fill(Color.black.opacity(0.55)))
                    }
                }
            }
            if let e = error {
                Text(e).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.heart)
                    .padding(.horizontal, 12).frame(height: 30).background(Capsule().fill(Color.black.opacity(0.7)))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PhotoFilter.allCases) { f in
                        Button {
                            filter = f
                            if let r = raw { shown = f.apply(r) }
                        } label: {
                            Text(f.rawValue).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 34)
                                .background(Capsule().fill(filter == f ? Theme.ink : Color.black.opacity(0.5)))
                                .foregroundColor(filter == f ? .black : Theme.ink)
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
        }
    }

    /// 下：撮る前は「見せる相手・シャッター」、撮ったあとは「撮り直す・見せる相手・上げる」
    @ViewBuilder private var bottomBar: some View {
        if raw == nil {
            VStack(spacing: 14) {
            HStack {
                Spacer()
                Button(action: shoot) {
                    ZStack {
                        Circle().fill(Color.white).frame(width: 76, height: 76)
                        Circle().stroke(Color.black, lineWidth: 3).frame(width: 64, height: 64)
                    }
                }
                .disabled(cam.denied || (mode == "today" && todayDone))
                .opacity(mode == "today" && todayDone ? 0.3 : 1)
                .accessibilityLabel("シャッター")
                Spacer()
            }
            // シャッターの下で切り替え（インスタと同じ位置）
            HStack(spacing: 26) {
                modeTab("today", "投稿")
                modeTab("story", "ストーリー")
            }
            }
        } else {
            HStack(spacing: 10) {
                Button { raw = nil; shown = nil; filter = .none; error = nil } label: {
                    Text("撮り直す").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 50)
                        .background(Capsule().fill(Theme.s1))
                }
                Button {
                    if pollOn && (pollA.trimmingCharacters(in: .whitespaces).isEmpty || pollB.trimmingCharacters(in: .whitespaces).isEmpty) { error = "投票の2つを入れて"; return }
                    if pollOn && (NG.bad(pollA) || NG.bad(pollB)) { error = "投票に使えない言葉が入ってる"; return }
                    confirmPost = true
                } label: {
                    Group { if posting { ProgressView().tint(.black) } else { Text("上げる") } }
                        .font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 50)
                        .background(Capsule().fill(Theme.ink)).foregroundColor(.black)
                }
                .disabled(posting || checking)
            }
        }
    }

    private func pollField(_ b: Binding<String>, _ p: String) -> some View {
        TextField("", text: b, prompt: Text(p).foregroundColor(Theme.mute))
            .font(.system(size: 15, weight: .bold)).padding(.horizontal, 12).frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.6)))
            .onChange(of: b.wrappedValue) { _, v in if v.count > 16 { b.wrappedValue = String(v.prefix(16)) } }
    }

    private func shoot() {
        withAnimation(.easeOut(duration: 0.08)) { flash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation { flash = false } }
        cam.shoot { img in
            guard let img else { error = "撮れなかった"; return }
            let sq = img.cropped(aspect: aspect, width: 1080)
            raw = sq; shown = sq; filter = .none; error = nil
            checking = true
            Task {
                let r = await PhotoCheck.check(sq)
                person = r.person; hasText = r.text
                if r.person { scope = "friends" }   // 人が写っているときは最初から「友達だけ」（本人が戻せる）
                checking = false
            }
        }
    }

    private func post() async {
        guard let img = shown else { return }
        posting = true; error = nil
        let poll: (String, String)? = (mode == "story" && pollOn) ? (pollA.trimmingCharacters(in: .whitespaces), pollB.trimmingCharacters(in: .whitespaces)) : nil
        if let e = await app.upload(image: img, kind: mode, scope: scope, person: person, poll: poll) {
            error = e; posting = false; return
        }
        posting = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
