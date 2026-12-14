import SwiftUI
import AVFoundation
import UIKit

/// アプリ内のカメラ（外側と内側を切り替えられる）
final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    @Published var denied = false
    @Published var front = false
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
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            for i in self.session.inputs { self.session.removeInput(i) }
            if let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: self.front ? .front : .back),
               let input = try? AVCaptureDeviceInput(device: dev), self.session.canAddInput(input) {
                self.session.addInput(input)
            }
            if self.session.outputs.isEmpty, self.session.canAddOutput(self.output) { self.session.addOutput(self.output) }
            self.session.commitConfiguration()
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func flip() { front.toggle(); configure() }

    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }

    func shoot(_ done: @escaping (UIImage?) -> Void) {
        onPhoto = done
        let mirror = front
        queue.async {
            let s = AVCapturePhotoSettings()
            if let c = self.output.connection(with: .video) {
                c.videoRotationAngle = 90
                if c.isVideoMirroringSupported { c.isVideoMirrored = mirror }
            }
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

/// 08 今日の1枚／12 ストーリー撮影／09 撮影後の確認／10 投稿の確定／13 投票の編集／14 人物の写り込み／15 文字の写り込み／44 カメラの許可／46 投稿に失敗
struct CameraView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @StateObject private var cam = Camera()

    @State private var mode: String
    @State private var raw: UIImage?
    @State private var edit = PhotoEdit()
    @State private var editingLooks = false
    @State private var shown: UIImage?
    @State private var friendsOnly = false
    @State private var person = false
    @State private var hasText = false
    @State private var checking = false
    @State private var poll: (String, String)?
    @State private var editingPoll = false
    @State private var capturing = false
    @State private var shotID = UUID()
    @State private var posting = false
    @State private var confirm = false
    @State private var failed = false
    @State private var flash = false
    @State private var box: CGSize = .zero

    init(start: String = "today") { _mode = State(initialValue: start) }

    private var today: Bool { mode == "today" }
    private var todayDone: Bool { app.me?.currentPost() != nil }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if cam.denied {
                deniedView.swipeBack()
            } else if editingLooks, let raw {
                PhotoEditor(original: raw, initial: edit, initialPreview: shown ?? raw) {
                    editingLooks = false
                } onApply: { choice, result in
                    edit = choice
                    shown = result
                    editingLooks = false
                }
                .transition(.opacity)
            } else if editingPoll {
                PollEditor(image: shown, initial: poll) { p in
                    withAnimation(.easeOut(duration: 0.2)) { poll = p; editingPoll = false }
                }
                .transition(.move(edge: .trailing))
            } else {
                // 画面の幅いっぱい・縦は安全領域いっぱい（だいたい9割）を撮れる範囲にして、操作はその上に重ねる
                GeometryReader { g in
                    ZStack(alignment: .bottom) {
                        cameraBox(g.size)
                        captureBar.padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 14)
                            .background(LinearGradient(colors: [.clear, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false))
                            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20, style: .continuous))
                    }
                    .onAppear { if raw == nil { box = g.size } }
                    .onChange(of: g.size) { _, v in if raw == nil { box = v } }
                }
                .padding(.bottom, 4)
            }
        }
        .disabled(posting)
        .foregroundColor(.white)
        .statusBarHidden(false)
        .onAppear {
            if todayDone && mode == "today" { mode = "story" }
            cam.start()
            #if DEBUG
            if UserDefaults.standard.string(forKey: "debugShoot") == "1" { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { shoot() } }
            if UserDefaults.standard.string(forKey: "debugLooks") == "1" { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { editingLooks = true } }
            #endif
        }
        .onDisappear { cam.stop() }
        .sheet(isPresented: $confirm) { confirmSheet }
        .sheet(isPresented: $failed) { failedSheet }
    }

    // MARK: - 写真の枠（.camera：角丸20）

    private func cameraBox(_ size: CGSize) -> some View {
        ZStack {
            if let img = shown {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: size.width, height: size.height).clipped()
            } else {
                CameraPreview(session: cam.session).frame(width: size.width, height: size.height)
            }
            if flash { Color.white.transition(.opacity) }
            if checking { ProgressView().tint(.white) }
            VStack(spacing: 0) {
                HStack {
                    Button { if raw != nil { retake() } else { dismiss() } } label: {
                        Icon(name: "close").frame(width: 44, height: 44).background(Circle().fill(Color.black.opacity(0.44)))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(raw != nil ? "撮り直す" : "閉じる")
                    Spacer()
                    scopeButton
                }
                .padding(13)
                Spacer(minLength: 0)
                if raw != nil {
                    if person {
                        sticker("人が写っています。すれ違った人には表示されません。")
                    } else if hasText {
                        sticker("名札や住所などの文字を確認してください。")
                    }
                    if !today {
                        Button { withAnimation(.easeOut(duration: 0.2)) { editingPoll = true } } label: {
                            HStack(spacing: 0) { Icon(name: "poll", size: 18); Text("　" + (poll == nil ? "投票を追加" : "投票を編集")) }
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 15).frame(minHeight: 44)
                                .background(Capsule().fill(Color.black.opacity(0.6)))
                        }
                        .buttonStyle(PressStyle())
                        .padding(.bottom, 18)
                    }
                }
            }
            .padding(.bottom, raw == nil ? 0 : 150)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30, coordinateSpace: .global).onEnded { v in
            // 左端だけは閉じる。撮影済みの写真をスワイプで捨てない。
            if raw == nil && BackSwipe.matches(v) { dismiss(); return }
            // 横にスワイプで今日の1枚／ストーリー
            guard raw == nil, !capturing, abs(v.translation.width) > 45, abs(v.translation.width) > abs(v.translation.height) else { return }
            switchMode(v.translation.width < 0 ? "story" : "today")
        })
        .animation(.easeOut(duration: 0.25), value: raw == nil)
    }

    /// .scope：公開範囲（みんな／友達だけ）
    private var scopeButton: some View {
        Button {
            if person && friendsOnly { toast("人物の写った写真は友達だけです"); return }
            friendsOnly.toggle()
        } label: {
            HStack(spacing: 0) {
                Icon(name: friendsOnly ? "group" : "eye", size: 18)
                Text("　" + (friendsOnly ? "友達だけ" : "みんな"))
            }
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 15).frame(minHeight: 44)
            .background(Capsule().fill(Color.black.opacity(0.6)))
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("公開範囲：\(friendsOnly ? "友達だけ" : "みんな")")
    }

    private func sticker(_ t: String) -> some View {
        Text(t).font(.system(size: 14)).multilineTextAlignment(.leading)
            .padding(.horizontal, 17).padding(.vertical, 11)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.73)))
            .frame(maxWidth: 340)
            .padding(.bottom, 18)
    }

    // MARK: - 下（.capturebar）

    @ViewBuilder private var captureBar: some View {
        if raw == nil {
            VStack(spacing: 12) {
                HStack(spacing: 0) {
                    segment("today", "今日の1枚")
                    segment("story", "ストーリー")
                }
                .padding(3).background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.well))
                HStack {
                    Color.clear.frame(width: 44, height: 44)
                    Spacer()
                    Button(action: shoot) {
                        Circle().fill(Color.white).padding(4)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                            .frame(width: 76, height: 76)
                    }
                    .buttonStyle(ShutterStyle())
                    .disabled(capturing || (today && todayDone))
                    .accessibilityLabel("シャッター")
                    Spacer()
                    IconButton(name: "swap", size: 27, label: "カメラ切り替え") { cam.flip() }
                }
            }
        } else {
            VStack(spacing: 10) {
                Button { editingLooks = true } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "camera.filters")
                        Text("フィルター").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(edit.look.map { "\($0.name)  \(edit.percent)%" } ?? "なし")
                            .font(.subheadline).foregroundStyle(edit.isOriginal ? Theme.quiet : Theme.acc)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.quiet)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(Theme.well, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(PressStyle())
                HStack(spacing: 8) {
                    Btn("撮り直す", kind: .minor) { retake() }
                    Btn(today ? "次へ" : "シェアする") {
                        if today { confirm = true } else { Task { await post() } }
                    }
                    .disabled(posting || checking)
                }
            }
        }
    }

    private func segment(_ m: String, _ t: String) -> some View {
        Button { switchMode(m) } label: {
            Text(t).font(.system(size: 13, weight: .semibold))
                .foregroundColor(mode == m ? .white : Color(hex: 0x999999))
                .frame(minWidth: 93, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(mode == m ? Theme.segment : .clear))
        }
        .accessibilityLabel(t + (mode == m ? "、選択中" : ""))
    }

    // MARK: - シート

    private var confirmSheet: some View {
        SheetBox(title: "今日の1枚を投稿しますか？") {
            Hint("投稿は1日1回。あとから写真を変更できません。\n公開範囲　" + (friendsOnly ? "友達だけ" : "みんな") + (hasText ? "\n名札や住所などの文字が写っていないか確認してください。" : ""))
            Btn(posting ? "投稿中…" : "投稿する") { Task { await post() } }.padding(.top, 10).disabled(posting)
            Btn("写真に戻る", kind: .bare) { confirm = false }
        }
        .fitSheet()
    }

    private var failedSheet: some View {
        SheetBox(title: "投稿できませんでした") {
            Hint("写真はこのままです。通信を確認して、もう一度お試しください。")
            Btn("再送する") { failed = false; Task { await post() } }.padding(.top, 10)
            Btn("写真に戻る", kind: .bare) { failed = false }
        }
        .fitSheet()
    }

    private var deniedView: some View {
        VStack(spacing: 0) {
            NavLine("許可が必要です") { dismiss() }
            VStack(alignment: .leading, spacing: 14) {
                Spacer(minLength: 0)
                Art(icon: "lock")
                H2("カメラが使えません")
                Hint("設定でカメラを許可してください。")
                Spacer(minLength: 0)
                Btn("設定を開く") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                Btn("閉じる", kind: .bare) { dismiss() }
            }
            .padding(.horizontal, 21).padding(.bottom, 16)
        }
    }

    // MARK: - 動き

    private func switchMode(_ m: String) {
        guard !capturing else { return }
        if m == "today" && todayDone { toast("今日の1枚は投稿済みです"); return }
        withAnimation(.easeOut(duration: 0.2)) { mode = m }
    }

    private func retake() {
        withAnimation(.easeOut(duration: 0.2)) { raw = nil; shown = nil; checking = false; shotID = UUID(); edit = PhotoEdit(); person = false; hasText = false; poll = nil }
    }

    private func shoot() {
        guard !capturing && raw == nil && !posting else { return }
        capturing = true
        withAnimation(.easeOut(duration: 0.06)) { flash = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation { flash = false } }
        let b = box
        #if targetEnvironment(simulator)
        let take: (@escaping (UIImage?) -> Void) -> Void = { $0(nil) }
        #else
        let take = cam.shoot
        #endif
        take { shot in
            capturing = false
            var img = shot
            #if targetEnvironment(simulator)
            // シミュレーターにはカメラがないので、確認用の無地の画像（配布版には入らない）
            if img == nil { img = UIGraphicsImageRenderer(size: CGSize(width: 1500, height: 2000)).image { c in UIColor.darkGray.setFill(); c.fill(CGRect(x: 0, y: 0, width: 1500, height: 2000)) } }
            #endif
            guard let img else { toast("撮れませんでした"); return }
            // 画面に見えていた範囲（縦長の枠に合わせて左右が切れている）に合わせて切り出す
            let photoAspect = img.size.width / img.size.height
            let boxAspect = b.height > 0 ? b.width / b.height : 0.6
            let visible = boxAspect < photoAspect ? boxAspect / photoAspect : 1
            let cut = img.cropped(aspect: boxAspect, visible: visible, width: 1080)
            withAnimation(.easeOut(duration: 0.2)) { raw = cut; shown = cut; edit = PhotoEdit() }
            checking = true
            let id = UUID(); shotID = id
            Task { @MainActor in
                let r = await PhotoCheck.check(cut)
                // 撮り直した後に古い写真の結果が来ても使わない
                guard shotID == id else { return }
                person = r.person; hasText = r.text
                if r.person { friendsOnly = true }   // 人物が写った写真は友達だけ
                checking = false
            }
        }
    }

    private func post() async {
        guard let img = shown, !posting, !checking else { return }
        posting = true
        let e = await app.upload(image: img, kind: mode, scope: friendsOnly ? "friends" : "all", person: person, poll: today ? nil : poll)
        posting = false
        confirm = false
        if let e {
            if e.contains("つながらない") || e == "上げられなかった" { failed = true } else { toast(e) }
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if today {
            toast("今日の1枚を投稿しました")
            dismiss()
            // 空のホームから撮影した場合は、同じ位置で自分の写真を見せる。
            if nav.tab != .home || !nav.path.isEmpty || app.home?.showsJournal != true { nav.me() }
        } else {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { nav.story = StoryStart(uid: app.uid, own: true) }
        }
    }
}

/// シャッター：押すと中の白が縮む
struct ShutterStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !reduceMotion ? 0.92 : 1).animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// 13 投票の編集：写真・選択肢2つ（18文字まで）・「写真にのせる」「投票をやめる」
struct PollEditor: View {
    let image: UIImage?
    let initial: (String, String)?
    let done: ((String, String)?) -> Void
    @State private var a = ""
    @State private var b = ""

    var body: some View {
        VStack(spacing: 0) {
            NavLine("二択の投票") { done(initial) }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Art(icon: "poll") { if let i = image { Image(uiImage: i).resizable().scaledToFill() } }
                    LabeledField(label: "選択肢 1", text: $a)
                    LabeledField(label: "選択肢 2", text: $b)
                }
                .padding(.horizontal, 21).padding(.top, 20)
            }
            VStack(spacing: 0) {
                Btn("写真にのせる") {
                    let x = a.trimmingCharacters(in: .whitespaces), y = b.trimmingCharacters(in: .whitespaces)
                    if x.isEmpty || y.isEmpty || x == y { toast("違う選択肢を2つ入力してください"); return }
                    if NG.bad(x) || NG.bad(y) { toast("使えない言葉が入っています"); return }
                    done((x, y))
                }
                Btn("投票をやめる", kind: .bare) { done(nil) }
            }
            .padding(.horizontal, 21).padding(.bottom, 16)
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(Theme.text)
        .swipeBack { done(initial) }
        .onAppear { a = initial?.0 ?? ""; b = initial?.1 ?? "" }
        .onChange(of: a) { _, v in if v.count > 18 { a = String(v.prefix(18)) } }
        .onChange(of: b) { _, v in if v.count > 18 { b = String(v.prefix(18)) } }
    }
}
