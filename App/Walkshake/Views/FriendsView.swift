import SwiftUI
import PhotosUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import UIKit

/// プロフィール編集：アイコン（写真）・名前・ID・県
struct ProfileEditView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var handle = ""
    @State private var pref = ""
    @State private var pick: PhotosPickerItem?
    @State private var icon: UIImage?
    @State private var removeIcon = false
    @State private var shooting = false
    private var handleLocked: Bool { (app.me?.handleChangeAt ?? 0) > Date().timeIntervalSince1970 }
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        VStack(spacing: 10) {
                            Group {
                                if let i = icon { Image(uiImage: i).resizable().scaledToFill().frame(width: 96, height: 96).clipShape(RoundedRectangle(cornerRadius: 29, style: .continuous)) }
                                else if removeIcon { LetterIcon(name: name, size: 96) }
                                else { Avatar(uid: app.uid, name: name, iconv: app.me?.profile.iconv ?? 0, size: 96) }
                            }
                            HStack(spacing: 16) {
                                PhotosPicker(selection: $pick, matching: .images) { Text("写真を選ぶ").font(.system(size: 14, weight: .bold)) }
                                Button("撮る") { shooting = true }.font(.system(size: 14, weight: .bold))
                                if (app.me?.profile.iconv ?? 0) > 0 || icon != nil {
                                    Button("外す") { icon = nil; removeIcon = true }.font(.system(size: 14, weight: .bold)).foregroundColor(Theme.mute)
                                }
                            }
                        }
                        Spacer()
                    }
                }
                .listRowBackground(Color.clear)
                Section("名前") { TextField("名前", text: $name) }
                Section {
                    HStack { Text("@").foregroundColor(Theme.mute); TextField("id", text: $handle).textInputAutocapitalization(.never).autocorrectionDisabled() }
                        .disabled(handleLocked)
                        .foregroundColor(handleLocked ? Theme.mute : Theme.ink)
                } header: { Text("ID") } footer: {
                    if let at = app.me?.handleChangeAt, handleLocked {
                        Text("あと\(max(1, Int(ceil((at - Date().timeIntervalSince1970) / 86400))))日で変えられる")
                    } else {
                        Text("IDは30日に1回だけ変えられる。変えると前の招待リンクとQRは使えなくなる")
                    }
                }
                Section("住んでいる県") {
                    Picker("県", selection: $pref) { ForEach(prefectures, id: \.self) { Text($0).tag($0) } }
                }
                if let e = error { Section { Text(e).foregroundColor(Theme.heart) } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("プロフィールを編集").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("やめる") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button(saving ? "保存中" : "保存") { save() }.disabled(saving).bold() }
            }
        }
        .onAppear {
            name = app.name; handle = app.myHandle; pref = app.me?.profile.pref ?? ""
            if !prefectures.contains(pref) { pref = "東京" }
        }
        .fullScreenCover(isPresented: $shooting) {
            SelfieCamera { img in
                shooting = false
                if let img { icon = img.normalized().squared(400); removeIcon = false }
            }
            .ignoresSafeArea()
        }
        .onChange(of: pick) { _, item in
            Task {
                if let d = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: d) {
                    icon = img.normalized().squared(400); removeIcon = false
                }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { error = "名前を入れて"; return }
        if NG.bad(n) { error = "名前に使えない言葉が入ってる"; return }
        saving = true
        var f: [String: Any] = ["name": n, "handle": handle.lowercased(), "pref": pref]
        if let i = icon, let b = i.jpegBase64(0.8) { f["icon"] = b } else if removeIcon { f["icon"] = "" }
        Task {
            if let e = await app.updateProfile(f) { error = e; saving = false } else { dismiss() }
        }
    }
}

/// 友達：一覧・申請・ID検索・QRコード（見せる／読む）・招待リンク
struct FriendsView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    var startAdding = false
    @State private var query = ""
    @State private var found: FoundUser?
    @State private var searched = false
    @State private var showQR = false
    @State private var scanning = false
    @State private var confirm: FoundUser?
    @State private var note: String?
    @State private var removing: Friend?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("IDで探す", text: $query).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.search)
                            .onSubmit { search(query, link: false) }
                        Button("探す") { search(query, link: false) }.disabled(query.count < 3)
                    }
                    if let f = found, f.found { foundRow(f) }
                    else if searched { Text("見つからない（相手が「IDで検索できる」をオンにしてないと出ない）").font(.system(size: 13)).foregroundColor(Theme.mute) }
                    HStack(spacing: 10) {
                        Button { showQR = true } label: { Label("自分のQR", systemImage: "qrcode") }.buttonStyle(.bordered)
                        Button { scanning = true } label: { Label("QRを読む", systemImage: "qrcode.viewfinder") }.buttonStyle(.bordered)
                        if !app.myHandle.isEmpty {
                            ShareLink(item: API.inviteURL(app.myHandle), message: Text("Walkshakeで友達になろう")) { Label("誘う", systemImage: "square.and.arrow.up") }
                                .buttonStyle(.bordered)
                        }
                    }
                    .font(.system(size: 13, weight: .bold)).tint(Theme.ink)
                }
                if let r = app.me?.requests, !r.isEmpty {
                    Section("申請") {
                        ForEach(r) { f in
                            HStack {
                                Avatar(uid: f.uid, name: f.name, iconv: f.iconv, size: 40)
                                VStack(alignment: .leading) { Text(f.name).bold(); if let h = f.handle { Text("@\(h)").font(.caption).foregroundColor(Theme.mute) } }
                                Spacer()
                                Button("OK") { confirm = FoundUser(found: true, uid: f.uid, name: f.name, handle: f.handle, iconv: f.iconv, friend: false, sent: false, got: true) }
                                    .buttonStyle(.borderedProminent).tint(Theme.ink).foregroundColor(.black)
                            }
                        }
                    }
                }
                Section("友達 \(app.me?.friends.count ?? 0)人") {
                    ForEach(app.me?.friends ?? []) { f in
                        HStack {
                            Avatar(uid: f.uid, name: f.name, iconv: f.iconv, size: 40, friend: true)
                            VStack(alignment: .leading) { Text(f.name).bold(); if let h = f.handle { Text("@\(h)").font(.caption).foregroundColor(Theme.mute) } }
                        }
                        .swipeActions { Button("やめる", role: .destructive) { removing = f } }
                    }
                    if let s = app.me?.sent, !s.isEmpty {
                        ForEach(s) { f in
                            HStack { Avatar(uid: f.uid, name: f.name, iconv: f.iconv, size: 40); Text(f.name); Spacer(); Text("申請中").font(.caption).foregroundColor(Theme.mute) }
                        }
                    }
                }
                if let n = note { Section { Text(n).foregroundColor(Theme.mute) } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("友達").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
        }
        .foregroundColor(Theme.ink)
        .sheet(isPresented: $showQR) { MyQRView() }
        .fullScreenCover(isPresented: $scanning) {
            QRScanner { code in
                scanning = false
                if let h = Self.handle(from: code) { search(h, link: true) } else { note = "Walkshakeのコードじゃない" }
            }
        }
        .alert("友達になると、この人にあなたの顔と毎日の投稿が見える", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button(confirm?.got == true ? "友達になる" : "申請する") {
                guard let c = confirm, let u = c.uid else { return }
                Task {
                    let r = await app.friend(u, action: c.got == true ? "accept" : "request")
                    note = r == "ok" ? "\(c.name ?? "")と友達になった" : (r == "age" ? "この人とは友達になれない" : "申請した")
                    found = nil; query = ""; searched = false
                }
            }
            Button("やめる", role: .cancel) {}
        }
        .confirmationDialog("\(removing?.name ?? "")と友達をやめる？相手には伝わらない", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("友達をやめる", role: .destructive) { if let r = removing { Task { _ = await app.friend(r.uid, action: "remove") } }; removing = nil }
        }
        .onAppear {
            if let h = app.pendingInvite { app.pendingInvite = nil; search(h, link: true) }
        }
    }

    static func handle(from code: String) -> String? {
        if code.hasPrefix("walkshake://u/") { return String(code.dropFirst("walkshake://u/".count)) }
        if let u = URL(string: code), u.path.hasPrefix("/u/") { return u.lastPathComponent }
        return nil
    }

    private func foundRow(_ f: FoundUser) -> some View {
        HStack {
            Avatar(uid: f.uid ?? "", name: f.name ?? "", iconv: f.iconv ?? 0, size: 44, friend: f.friend == true)
            VStack(alignment: .leading) { Text(f.name ?? "").bold(); Text("@\(f.handle ?? "")").font(.caption).foregroundColor(Theme.mute) }
            Spacer()
            if f.friend == true { Text("友達").foregroundColor(Theme.mute) }
            else if f.sent == true { Text("申請中").foregroundColor(Theme.mute) }
            else {
                Button(f.got == true ? "OK" : "申請") { confirm = f }
                    .buttonStyle(.borderedProminent).tint(Theme.ink).foregroundColor(.black)
            }
        }
    }

    private func search(_ h: String, link: Bool) {
        Task {
            found = await app.findUser(h, viaLink: link)
            searched = true
            if link, let f = found, f.found, f.friend != true, f.sent != true { confirm = f }
        }
    }
}

/// 自分のQRコード（読むと友達の申請）
struct MyQRView: View {
    @EnvironmentObject var app: AppModel
    var body: some View {
        VStack(spacing: 18) {
            Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 64)
            Text(app.name).font(.system(size: 20, weight: .semibold))
            if let img = Self.qr(API.inviteURL(app.myHandle).absoluteString) {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(width: 240, height: 240)
                    .padding(16).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 20))
            }
            Text("@\(app.myHandle)").font(.system(size: 15, weight: .bold)).foregroundColor(Theme.mute)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundColor(Theme.ink)
        .presentationDetents([.medium, .large])
    }

    static func qr(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let o = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// QRを読む
struct QRScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> VC { let v = VC(); v.onCode = onCode; return v }
    func updateUIViewController(_ vc: VC, context: Context) {}

    final class VC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        var onCode: (String) -> Void = { _ in }
        private let session = AVCaptureSession()
        private var done = false

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            if let dev = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) {
                session.addInput(input)
                let out = AVCaptureMetadataOutput()
                if session.canAddOutput(out) {
                    session.addOutput(out)
                    out.setMetadataObjectsDelegate(self, queue: .main)
                    out.metadataObjectTypes = [.qr]
                }
                let l = AVCaptureVideoPreviewLayer(session: session)
                l.videoGravity = .resizeAspectFill; l.frame = view.bounds
                view.layer.addSublayer(l)
            }
            let close = UIButton(type: .system)
            close.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 20, weight: .bold)), for: .normal)
            close.tintColor = .white
            close.frame = CGRect(x: 12, y: 54, width: 44, height: 44)
            close.addAction(UIAction { [weak self] _ in self?.dismiss(animated: true) }, for: .touchUpInside)
            view.addSubview(close)
            DispatchQueue.global().async { self.session.startRunning() }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            DispatchQueue.global().async { self.session.stopRunning() }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !done, let s = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue else { return }
            done = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCode(s)
        }
    }
}

/// アイコン用に撮る（内側のカメラから。正方形に切り出す）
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
