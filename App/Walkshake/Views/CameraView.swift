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

/// 撮影は常に同じ入口。最初の投稿も追加も、写真単位で加工・投票・公開範囲を決める。
struct CameraView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @StateObject private var cam = Camera()

    @State private var targetDay = Day.today()
    @State private var raw: UIImage?
    @State private var edit = PhotoEdit()
    @State private var editingLooks = false
    @State private var shown: UIImage?
    @State private var friendsOnly = false
    @State private var extended = false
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

    private var existing: [MyToday] { app.me?.record(on: app.recordDay)?.items ?? [] }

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
                    if hasText {
                        sticker("名札や住所などの文字を確認してください。")
                    } else if person {
                        sticker("人が写っています。公開範囲は右上で選べます。")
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
        })
        .animation(.easeOut(duration: 0.25), value: raw == nil)
    }

    /// .scope：公開範囲（みんな／友達だけ）
    private var scopeButton: some View {
        Button {
            friendsOnly.toggle(); extended = false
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
                Text(existing.isEmpty ? "今日の記録" : "今日の記録に追加")
                    .font(.subheadline.weight(.semibold)).shadow(radius: 4)
                HStack {
                    Color.clear.frame(width: 44, height: 44)
                    Spacer()
                    Button(action: shoot) {
                        Circle().fill(Color.white).padding(4)
                            .overlay(Circle().stroke(Color.white, lineWidth: 3))
                            .frame(width: 76, height: 76)
                    }
                    .buttonStyle(ShutterStyle())
                    .disabled(capturing)
                    .accessibilityLabel("シャッター")
                    Spacer()
                    IconButton(name: "swap", size: 27, label: "カメラ切り替え") { cam.flip() }
                }
            }
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    editButton("camera.filters", edit.look.map { "\($0.name) \(edit.percent)%" } ?? "フィルター") {
                        editingLooks = true
                    }
                    editButton("chart.bar", poll == nil ? "投票" : "投票を編集") { editingPoll = true }
                }
                HStack(spacing: 10) {
                    if existing.isEmpty {
                        Icon(name: "camera", size: 23).frame(width: 44, height: 44)
                            .background(Theme.sheetWell, in: RoundedRectangle(cornerRadius: 12))
                    } else {
                        ZStack {
                            ForEach(Array(existing.suffix(2))) { item in
                                let top = item.id == existing.last?.id
                                PostImage(id: item.id, corner: 8, aspect: nil)
                                    .frame(width: 34, height: 44)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.sheet, lineWidth: 1))
                                    .rotationEffect(.degrees(top ? 6 : -9)).offset(x: top ? 5 : -6)
                                    .allowsHitTesting(false)
                            }
                        }.frame(width: 46)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("今日の記録").font(.subheadline.bold())
                        Text(existing.isEmpty ? "最初の1枚" : "\(existing.count + 1)枚目を追加")
                            .font(.caption).foregroundStyle(Theme.quiet)
                    }
                    Spacer(minLength: 0)
                    Button {
                        targetDay = Day.today()
                        confirm = true
                    } label: {
                        Text(existing.isEmpty ? "投稿する" : "追加する")
                            .font(.subheadline.bold()).foregroundStyle(.black)
                            .padding(.horizontal, 16).frame(minHeight: 44)
                            .background(Theme.text, in: Capsule())
                    }
                    .buttonStyle(PressStyle()).disabled(posting || checking)
                }
                .padding(14).background(Theme.sheet.opacity(0.96), in: RoundedRectangle(cornerRadius: 22))
            }
        }
    }

    private func editButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol)
                .font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 15).frame(minHeight: 44)
                .background(.black.opacity(0.64), in: Capsule())
        }
        .buttonStyle(PressStyle())
    }

    private var confirmSheet: some View {
        SheetBox(title: existing.isEmpty ? "今日の記録を始めますか？" : "今日の記録に追加しますか？") {
            Hint(friendsOnly ? "この写真は友達だけに届きます。" : "今日すれ違った人と友達が、日本時間の今日の24時まで見られます。")
            if !friendsOnly {
                Toggle("フォロワーにも公開",isOn:$extended).tint(Theme.acc).disabled(posting)
                if extended { Hint("今日すれ違っていないフォロワーにも、この写真を公開します。") }
            }
            if hasText { Hint("名札や住所などの文字が写っていないか確認してください。") }
            Btn(posting ? "投稿中…" : (existing.isEmpty ? "投稿する" : "追加する")) {
                Task { await post() }
            }.padding(.top, 10).disabled(posting || checking)
            Btn("写真に戻る", kind: .bare) { confirm = false }.disabled(posting)
        }
        .interactiveDismissDisabled(posting)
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

    private func retake() {
        extended = false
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
                checking = false
            }
        }
    }

    private func post() async {
        guard let img = shown, !posting, !checking else { return }
        posting = true
        let adding = !existing.isEmpty
        let e = await app.upload(image: img, shotID: shotID, day: targetDay,
                                 scope: friendsOnly ? "friends" : (extended ? "extended" : "all"), person: person, poll: poll)
        posting = false
        confirm = false
        if let e {
            if e.contains("つながらない") || e == "上げられなかった" { failed = true } else { toast(e) }
            return
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        toast(adding ? "今日の記録に追加しました" : "今日の記録を始めました")
        dismiss()
        if nav.tab == .home && nav.path.isEmpty && app.home?.showsJournal == true { return }
        if nav.path.last != .record(targetDay) { nav.push(.record(targetDay)) }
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
