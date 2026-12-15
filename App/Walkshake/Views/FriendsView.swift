import SwiftUI
import PhotosUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import UIKit

/// 17 プロフィール編集：アイコン84・「写真を変更」・名前・ID（30日に1回）・都道府県・保存
struct ProfileEditView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var handle = ""
    @State private var pref = "東京"
    @State private var icon: UIImage?
    @State private var removeIcon = false
    @State private var chooser = false
    @State private var library = false
    @State private var shooting = false
    @State private var pick: PhotosPickerItem?
    @State private var saving = false

    private var locked: Bool { (app.me?.handleChangeAt ?? 0) > Date().timeIntervalSince1970 }

    var body: some View {
        PageScreen(title: "プロフィールを編集") {
            VStack(spacing: 0) {
                Group {
                    if let i = icon { Image(uiImage: i).resizable().scaledToFill().frame(width: 84, height: 84).clipShape(Circle()) }
                    else if removeIcon { LetterIcon(name: name, size: 84) }
                    else { Avatar(uid: app.uid, name: name, iconv: app.me?.profile.iconv ?? 0, size: 84) }
                }
                Button("写真を変更") { chooser = true }.font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.bare).frame(minHeight: 49)
            }
            .frame(maxWidth: .infinity)
            LabeledField(label: "名前", text: $name)
            LabeledField(label: "ID", text: $handle, keyboard: .asciiCapable, ascii: true).disabled(locked).opacity(locked ? 0.6 : 1)
            Small(locked ? "次回のID変更は\(daysLeft)日後です。" : "IDの変更は30日に1回です。変更前の招待リンクとQRは使えなくなります。")
            SelectBox(label: "都道府県", value: $pref, options: prefectures) { $0 }
        } bottom: {
            Btn(saving ? "保存中…" : "保存") { save() }.disabled(saving)
        }
        .onAppear {
            name = app.name; handle = app.myHandle; pref = app.me?.profile.pref ?? "東京"
            if !prefectures.contains(pref) { pref = "東京" }
        }
        .onChange(of: handle) { _, v in handle = String(v.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(20)) }
        .onChange(of: name) { _, v in if v.count > 20 { name = String(v.prefix(20)) } }
        .sheet(isPresented: $chooser) {
            SheetBox(title: "プロフィール写真") {
                VStack(spacing: 0) {
                    Btn("写真を選ぶ", kind: .sheetMinor) { chooser = false; library = true }.padding(.top, 10)
                    Btn("撮る", kind: .sheetMinor) { chooser = false; shooting = true }.padding(.top, 10)
                    if (app.me?.profile.iconv ?? 0) > 0 || icon != nil { Btn("外す", kind: .bare) { icon = nil; removeIcon = true; chooser = false } }
                }
            }
            .fitSheet()
        }
        .photosPicker(isPresented: $library, selection: $pick, matching: .images)
        .onChange(of: pick) { _, item in
            Task {
                if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) {
                    icon = img.normalized().squared(400); removeIcon = false
                }
            }
        }
        .fullScreenCover(isPresented: $shooting) {
            SelfieCamera { img in
                shooting = false
                if let img { icon = img.normalized().squared(400); removeIcon = false }
            }
            .ignoresSafeArea()
        }
    }

    private var daysLeft: Int { max(1, Int(ceil(((app.me?.handleChangeAt ?? 0) - Date().timeIntervalSince1970) / 86400))) }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { toast("名前を入力してください"); return }
        if NG.bad(n) { toast("名前に使えない言葉が入っています"); return }
        guard handle.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) != nil else { toast("IDの長さと使える文字を確認してください"); return }
        saving = true
        var f: [String: Any] = ["name": n, "pref": pref]
        if !locked { f["handle"] = handle }
        if let i = icon, let b = i.jpegBase64(0.8) { f["icon"] = b } else if removeIcon { f["icon"] = "" }
        Task {
            if let e = await app.updateProfile(f) { toast(e); saving = false } else { toast("プロフィールを保存しました"); dismiss() }
        }
    }
}

/// 21 友達：IDで探す・自分のQR・QRを読む・友達を誘う／届いた申請（確認）／友達（管理）／申請中（取り消す）
struct FriendsView: View {
    var tabRoot = false
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var confirm: FriendAsk?
    @State private var manage = false

    var body: some View {
        PageScreen(title: tabRoot ? "つながり" : "友達", tabRoot: tabRoot) {
            if tabRoot {
                Picker("つながり", selection: $manage) {
                    Text("今日の写真").tag(false)
                    Text("友達・フォロー").tag(true)
                }.pickerStyle(.segmented)
            }
            if tabRoot && !manage {
                TimelineView(.everyMinute) { context in
                    if let home = app.home, home.day == Day.today(context.date) {
                        let records = home.connectionRecords
                        if records.isEmpty {
                            Nothing(icon:"group", title:"友達とフォロー中の人の写真", hint:"今日すれ違った人の写真はホームで見られます。") {
                                Btn("友達・フォローを見る") { manage = true }
                            }
                        } else {
                            LazyVStack {
                                ForEach(records) { record in
                                    PostCard(record:record, viaConnection:true)
                                }
                            }
                        }
                    } else if app.offline {
                        Btn("再読み込み") { Task { await app.refreshAll() } }
                    } else { ProgressView().frame(maxWidth:.infinity) }
                }
            } else { management }
        }
        .refreshable { await app.refreshAll() }
        .sheet(item: $confirm) { c in FriendConfirmSheet(ask: c) }
    }

    @ViewBuilder private var management: some View {
            if tabRoot {
                Block {
                    ItemRow(icon: "near", title: "今日すれ違った人　"+String(app.home?.people.count ?? 0)) { nav.push(.encountersList) }
                    ItemRow(icon: "group", title: "フォロワー・フォロー中・公式") { nav.push(.connections(0)) }
                }
                BlockTitle("友達")
            }
            Block {
                ItemRow(icon: "search", title: "IDで探す") { nav.push(.search) }
                ItemRow(icon: "qr", title: "自分のQR") { nav.push(.qr) }
                ItemRow(icon: "scan", title: "QRを読む") { nav.push(.scan) }
                if !app.myHandle.isEmpty {
                    ShareLink(item: API.inviteURL(app.myHandle), message: Text("Walkshakeで友達になろう")) {
                        HStack(spacing: 10) {
                            Icon(name: "share", size: 21)
                            Text("友達を誘う").font(.system(size: 14, weight: .semibold))
                            Spacer(minLength: 0)
                            Icon(name: "right", size: 16)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 55).contentShape(Rectangle())
                    }
                    .foregroundColor(Theme.text)
                }
            }
            .padding(.bottom, 8)
            if let r = app.me?.requests, !r.isEmpty {
                BlockTitle("届いた申請")
                Block {
                    ForEach(r) { f in
                        PersonRow(uid: f.uid, name: f.name, iconv: f.iconv, sub: "友達申請") {
                            small("確認") { confirm = FriendAsk(user: f, kind: .accept) }
                        }
                    }
                }
                .padding(.bottom, 8)
            }
            BlockTitle("友達 \(app.me?.friends.count ?? 0)人")
            if let fr = app.me?.friends, !fr.isEmpty {
                Block {
                    ForEach(fr) { f in
                        PersonRow(uid: f.uid, name: f.name, iconv: f.iconv, sub: "友達") {
                            small("管理") { confirm = FriendAsk(user: f, kind: .remove) }
                        }
                    }
                }
                .padding(.bottom, 8)
            } else {
                Hint("IDかQRで友達になれます。すれ違っただけでは友達になりません。")
            }
            if let s = app.me?.sent, !s.isEmpty {
                BlockTitle("申請中")
                Block {
                    ForEach(s) { f in
                        PersonRow(uid: f.uid, name: f.name, iconv: f.iconv, sub: "返事を待っています") {
                            small("取り消す") { confirm = FriendAsk(user: f, kind: .withdraw) }
                        }
                    }
                }
            }
    }

    private func small(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(t, action: a).font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minWidth: 44, minHeight: 44)
    }
}

struct FriendAsk: Identifiable {
    enum Kind { case apply, accept, remove, withdraw }
    let id = UUID()
    let user: Friend
    let kind: Kind
}

/// 申請・承認・やめる・取り消すの確認（相手の名前とIDを見せてから）
struct FriendConfirmSheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    let ask: FriendAsk

    private var texts: (String, String, String) {
        switch ask.kind {
        case .remove: return ("友達をやめますか？", "友達をやめる", "相手には通知されません。")
        case .withdraw: return ("申請を取り消しますか？", "取り消す", "相手には通知されません。")
        case .accept: return ("申請を承認しますか？", "友達になる", "すれ違わない日も、お互いの「今日の記録」が届きます。「友達だけ」の写真も含まれます。")
        case .apply: return ("友達申請を送りますか？", "申請する", "すれ違わない日も、お互いの「今日の記録」が届きます。「友達だけ」の写真も含まれます。")
        }
    }

    var body: some View {
        let (title, button, hint) = texts
        return SheetBox(title: title) {
            PersonRow(uid: ask.user.uid, name: ask.user.name, iconv: ask.user.iconv, sub: "@" + (ask.user.handle ?? "")) { EmptyView() }
                .padding(.horizontal, -14)
            Hint(hint)
            Btn(button) {
                Task {
                    let action: String
                    switch ask.kind { case .remove, .withdraw: action = "remove"; case .accept: action = "accept"; case .apply: action = "request" }
                    let r = await app.friend(ask.user.uid, action: action)
                    if r == "age" { toast("この人とは友達になれません") }
                    else {
                        switch ask.kind {
                        case .accept: toast("\(ask.user.name)と友達になりました")
                        case .apply: toast(r == "ok" ? "\(ask.user.name)と友達になりました" : "申請しました")
                        default: break
                        }
                    }
                    dismiss()
                }
            }
            .padding(.top, 10)
        }
        .fitSheet()
    }
}

/// 22 IDで探す：入力欄と「検索」、結果の行と「確認」
struct SearchView: View {
    @EnvironmentObject var app: AppModel
    @State private var query = ""
    @State private var found: FoundUser?
    @State private var searched = false
    @State private var confirm: FriendAsk?
    @FocusState private var focus: Bool

    var body: some View {
        PageScreen(title: "IDで探す") {
            HStack(spacing: 10) {
                FieldBox(text: $query, placeholder: "ID", keyboard: .asciiCapable, ascii: true)
                    .focused($focus).submitLabel(.search).onSubmit { search(query, link: false) }
                Button("検索") { search(query, link: false) }.font(.system(size: 15, weight: .semibold)).frame(minWidth: 44, minHeight: 44)
            }
            if let f = found, f.found, let uid = f.uid {
                if app.network.users.contains(where: { $0.uid == uid && $0.official == 1 }) { HStack { Label("公式",systemImage:"checkmark.seal.fill"); Spacer(); FollowButton(uid:uid) } }
                Block {
                    PersonRow(uid: uid, name: f.name ?? "", iconv: f.iconv ?? 0, sub: "@" + (f.handle ?? "")) {
                        Button(f.friend == true ? "友達" : (f.sent == true ? "申請中" : "確認")) {
                            guard f.friend != true, f.sent != true else { return }
                            confirm = FriendAsk(user: Friend(uid: uid, name: f.name ?? "", handle: f.handle, iconv: f.iconv ?? 0), kind: f.got == true ? .accept : .apply)
                        }
                        .font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minWidth: 44, minHeight: 44)
                    }
                }
                .padding(.top, 6)
            } else if searched {
                Hint("見つかりません。IDでの検索を許可した人だけが表示されます。").padding(.top, 6)
            }
        }
        .onAppear {
            if let h = app.pendingInvite { app.pendingInvite = nil; query = h; search(h, link: true) } else { focus = true }
        }
        .sheet(item: $confirm) { c in FriendConfirmSheet(ask: c) }
    }

    private func search(_ h: String, link: Bool) {
        let q = h.trimmingCharacters(in: .whitespaces)
        guard q.count >= 3 else { return }
        Task {
            found = await app.findUser(q, viaLink: link)
            searched = true
            if link, let id=found?.uid, app.network.users.contains(where: { $0.uid == id && $0.official==1 }) { return }
            if link, let f = found, f.found, let uid = f.uid, f.friend != true, f.sent != true {
                confirm = FriendAsk(user: Friend(uid: uid, name: f.name ?? "", handle: f.handle, iconv: f.iconv ?? 0), kind: f.got == true ? .accept : .apply)
            }
        }
    }
}

/// 23 自分のQR：アイコン66・名前・QR（264・白・角丸20）・@ID・「QRを読む」
struct MyQRView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        PageScreen(title: "自分のQR", scroll: false) {
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 66)
                Text(app.name).font(.h3).padding(.top, 4)
                if let img = Self.qr(API.inviteURL(app.myHandle).absoluteString) {
                    Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
                        .padding(22).frame(width: 264, height: 264)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                        .padding(.vertical, 18)
                        .accessibilityLabel("自分のQRコード")
                }
                Text("@\(app.myHandle)").font(.system(size: 15, weight: .medium))
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
        } bottom: {
            Btn("QRを読む") { nav.push(.scan) }
        }
    }

    static func qr(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let o = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// 24 QRを読む：枠の中にカメラ・「友達のQRを枠に合わせる」
struct ScanView: View {
    @EnvironmentObject var app: AppModel
    @State private var confirm: FriendAsk?
    @State private var denied = AVCaptureDevice.authorizationStatus(for: .video) == .denied

    var body: some View {
        PageScreen(title: "QRを読む", scroll: false) {
            Art(icon: "scan", height: 250) {
                if !denied { QRScanView { code in handle(code) } }
            }
            H2("友達のQRを枠に合わせる")
            Hint(denied ? "設定でカメラを許可してください。" : "読み取ると、申請する前に相手の名前とIDを確認できます。")
            Spacer(minLength: 0)
        } bottom: {
            if denied { Btn("設定を開く") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } }
        }
        .sheet(item: $confirm) { c in FriendConfirmSheet(ask: c) }
    }

    private func handle(_ code: String) {
        guard confirm == nil else { return }
        var h: String?
        if code.hasPrefix("walkshake://u/") { h = String(code.dropFirst("walkshake://u/".count)) }
        else if let u = URL(string: code), u.path.hasPrefix("/u/") { h = u.lastPathComponent }
        guard let handle = h else { toast("Walkshakeのコードではありません"); return }
        Task {
            guard let f = await app.findUser(handle, viaLink: true), f.found, let uid = f.uid else { toast("見つかりません"); return }
            if f.friend == true { toast("すでに友達です"); return }
            if f.sent == true { toast("申請中です"); return }
            confirm = FriendAsk(user: Friend(uid: uid, name: f.name ?? "", handle: f.handle, iconv: f.iconv ?? 0), kind: f.got == true ? .accept : .apply)
        }
    }
}

/// QRを読むカメラ
struct QRScanView: UIViewRepresentable {
    let onCode: (String) -> Void
    func makeCoordinator() -> C { C(onCode) }
    func makeUIView(context: Context) -> V {
        let v = V()
        let s = context.coordinator.session
        if let dev = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: dev), s.canAddInput(input) {
            s.addInput(input)
            let out = AVCaptureMetadataOutput()
            if s.canAddOutput(out) {
                s.addOutput(out)
                out.setMetadataObjectsDelegate(context.coordinator, queue: .main)
                out.metadataObjectTypes = [.qr]
            }
        }
        v.preview.session = s
        v.preview.videoGravity = .resizeAspectFill
        DispatchQueue.global().async { s.startRunning() }
        return v
    }
    func updateUIView(_ v: V, context: Context) {}
    static func dismantleUIView(_ v: V, coordinator: C) { DispatchQueue.global().async { coordinator.session.stopRunning() } }

    final class V: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    final class C: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        let session = AVCaptureSession()
        let onCode: (String) -> Void
        private var last = ""
        init(_ f: @escaping (String) -> Void) { onCode = f }
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard let s = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue, s != last else { return }
            last = s
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCode(s)
        }
    }
}

/// アイコン用に撮る（内側のカメラから）
struct SelfieCamera: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void
    func makeCoordinator() -> C { C(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        if p.sourceType == .camera && UIImagePickerController.isCameraDeviceAvailable(.front) { p.cameraDevice = .front }
        p.allowsEditing = true
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    final class C: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(_ d: @escaping (UIImage?) -> Void) { done = d }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done((info[.editedImage] ?? info[.originalImage]) as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}
