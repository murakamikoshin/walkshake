import SwiftUI
import AuthenticationServices
import CryptoKit
import UIKit
import CoreLocation
import CoreBluetooth
import UserNotifications

/// 31 はじめる（30 ログイン方法の追加も同じ形）：下寄せでロゴ（幅76%）・一言・Apple／Google／メール
/// デザイン案の背景写真は紹介動画用の素材なので入れていない（黒地）
struct WelcomeBody: View {
    @EnvironmentObject var app: AppModel
    var subtitle = "すれ違いから、はじまるSNS。"
    let done: (AppModel.EmailResult, String?) -> Void
    @State private var email = false
    @State private var busy = false

    var body: some View {
        VStack(spacing: 11) {
            Spacer(minLength: 0)
            Logo(width: UIScreen.main.bounds.width * 0.76 - 44).padding(.bottom, 5)
            Text(subtitle).font(.system(size: 16, weight: .semibold)).multilineTextAlignment(.center).padding(.bottom, 30)
            SignInWithAppleButton(.continue) { req in
                req.requestedScopes = [.fullName, .email]
            } onCompletion: { r in
                guard case .success(let a) = r, let c = a.credential as? ASAuthorizationAppleIDCredential,
                      let t = c.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                    if case .failure(let e) = r, (e as? ASAuthorizationError)?.code != .canceled { toast("Appleでログインできませんでした") }
                    return
                }
                let nm = [c.fullName?.familyName, c.fullName?.givenName].compactMap { $0 }.joined()
                run(name: nm.isEmpty ? nil : nm) { await app.signIn(provider: "apple", idToken: t) }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 49)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Btn(kind: .outline, action: {
                guard GoogleLogin.clientID != nil else { toast("Googleでのログインは準備中です"); return }
                Task {
                    guard let g = await GoogleLogin.start() else { return }
                    run(name: g.1) { await app.signIn(provider: "google", idToken: g.0) }
                }
            }) { Text("Googleで続ける") }
            Btn(kind: .minor, action: { email = true }) { Icon(name: "mail", size: 19); Text("メールで続ける") }
            if busy { ProgressView().tint(Theme.text).padding(.top, 4) }
        }
        .padding(.horizontal, 22).padding(.top, 28).padding(.bottom, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(Theme.text)
        .disabled(busy)
        .navigationDestination(isPresented: $email) { EmailFlow { r in email = false; done(r, nil) } }
    }

    private func run(name: String?, _ f: @escaping () async -> AppModel.EmailResult) {
        busy = true
        Task {
            let r = await f()
            busy = false
            if case .failed(let m) = r { toast(m) } else { done(r, name) }
        }
    }
}

/// 32 メール認証 → 33 確認コード
struct EmailFlow: View {
    @EnvironmentObject var app: AppModel
    let done: (AppModel.EmailResult) -> Void
    @State private var email = ""
    @State private var code = ""
    @State private var sent = false
    @State private var busy = false
    @FocusState private var focus: Bool

    var body: some View {
        Group {
            if !sent {
                PageScreen(title: "メールで続ける") {
                    H2("確認コードを送る")
                    Hint("ログインと、機種変更のときに使います。ほかの人には表示されません。")
                    FieldBox(text: $email, placeholder: "メールアドレス", keyboard: .emailAddress, ascii: true)
                        .textContentType(.emailAddress).focused($focus).submitLabel(.send).onSubmit(send)
                } bottom: {
                    Btn(busy ? "送信中…" : "コードを送る") { send() }.disabled(busy || !email.contains("@"))
                }
            } else {
                PageScreen(title: "確認コード", onBack: { withAnimation { sent = false } }) {
                    H2("6桁のコードを入力")
                    Hint("\(email) 宛てに送りました。")
                    FieldBox(text: $code, placeholder: "000000", keyboard: .numberPad, center: true)
                        .textContentType(.oneTimeCode).focused($focus)
                        .onChange(of: code) { _, v in
                            code = String(v.filter(\.isNumber).prefix(6))
                            if code.count == 6 { verify() }
                        }
                    Btn("送り直す", kind: .bare) { send() }
                } bottom: {
                    Btn(busy ? "確認中…" : "確かめる") { verify() }.disabled(busy || code.count < 6)
                }
            }
        }
        .onAppear { focus = true }
    }

    private func send() {
        let e = email.trimmingCharacters(in: .whitespaces).lowercased()
        busy = true
        Task {
            if let m = await app.emailStart(e) { toast(m) } else { withAnimation { sent = true }; code = ""; focus = true; toast("コードを送りました") }
            busy = false
        }
    }

    private func verify() {
        guard !busy, code.count == 6 else { return }
        busy = true
        Task {
            let r = await app.emailVerify(email.trimmingCharacters(in: .whitespaces).lowercased(), code: code)
            busy = false
            if case .failed(let m) = r { toast(m); code = "" } else { done(r) }
        }
    }
}

/// 初回体験：31 はじめる → 32・33 メール → 34 名前とID → 35 地域と年齢 → 36 位置情報 → 37 閉じている間 → 38 Bluetooth → 39 通知 → 40 ホーム
struct OnboardingFlow: View {
    @EnvironmentObject var app: AppModel
    enum Step: Hashable { case identity, age, location, always, bluetooth, notifications }
    @State private var path: [Step] = []
    @State private var name = ""
    @State private var handle = ""
    @State private var pref = "東京"
    @State private var year = 2001

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeBody { r, suggested in
                if case .loggedIn = r { path = [.location] } else {
                    if let n = suggested, name.isEmpty { name = String(n.prefix(20)) }
                    path = [.identity]
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Step.self) { s in
                switch s {
                case .identity: IdentityStep(name: $name, handle: $handle) { path.append(.age) }
                case .age: AgeStep(pref: $pref, year: $year, name: name, handle: handle) { path.append(.location) }
                case .location: PermissionPage(kind: .location) { path.append($0 ? .always : .bluetooth) }
                case .always: PermissionPage(kind: .always) { _ in path.append(.bluetooth) }
                case .bluetooth: PermissionPage(kind: .bluetooth) { _ in path.append(.notifications) }
                case .notifications: PermissionPage(kind: .notifications) { _ in app.finishOnboarding() }
                }
            }
        }
        .tint(Theme.text)
    }
}

/// 34 名前とID
struct IdentityStep: View {
    @Binding var name: String
    @Binding var handle: String
    let next: () -> Void
    var body: some View {
        PageScreen(title: "プロフィール") {
            H2("なんと呼びましょう？")
            LabeledField(label: "名前", text: $name)
            LabeledField(label: "ID", text: $handle, keyboard: .asciiCapable, ascii: true)
            Small("IDは英小文字・数字・ピリオド・下線で3〜20文字。友達があなたを探すときに使います。")
        } bottom: {
            Btn("次へ") {
                let n = name.trimmingCharacters(in: .whitespaces)
                if n.isEmpty { toast("名前を入力してください"); return }
                if NG.bad(n) { toast("名前に使えない言葉が入っています"); return }
                if handle.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) == nil { toast("IDの長さと使える文字を確認してください"); return }
                next()
            }
        }
        .onChange(of: handle) { _, v in handle = String(v.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(20)) }
        .onChange(of: name) { _, v in if v.count > 20 { name = String(v.prefix(20)) } }
    }
}

/// 35 地域と年齢（ここでサーバーに登録する）
struct AgeStep: View {
    @EnvironmentObject var app: AppModel
    @Binding var pref: String
    @Binding var year: Int
    let name: String
    let handle: String
    let next: () -> Void
    @State private var busy = false
    private let thisYear = Calendar.current.component(.year, from: Date())

    var body: some View {
        PageScreen(title: "地域と年齢") {
            H2("住んでいる都道府県と生年")
            SelectBox(label: "都道府県", value: $pref, options: prefectures) { $0 }
            SelectBox(label: "生まれた年", value: $year, options: Array((thisYear - 99...thisYear).reversed())) { String($0) }
            Hint("生年は非公開です。16歳から利用でき、18歳未満と成人はすれ違いません。都道府県はプロフィールと図鑑に表示されます。")
        } bottom: {
            Btn(busy ? "登録中…" : "次へ") {
                if thisYear - year < 16 { toast("16歳から利用できます"); return }
                busy = true
                Task {
                    let e = await app.register(name: name.trimmingCharacters(in: .whitespaces), handle: handle, pref: pref, birthyear: year)
                    busy = false
                    if let e { toast(e) } else { next() }
                }
            }
            .disabled(busy)
        }
    }
}

/// 36–39 許可の説明：絵（角丸26・アイコン56）・見出し・説明・許可・「今はしない」
struct PermissionPage: View {
    @EnvironmentObject var app: AppModel
    enum Kind { case location, always, bluetooth, notifications }
    let kind: Kind
    /// true＝許可された
    let next: (Bool) -> Void
    @State private var waiting = false
    @Environment(\.scenePhase) private var phase

    private var texts: (nav: String, icon: String, title: String, hint: String, ok: String, skip: String) {
        switch kind {
        case .location: return ("位置情報", "map", "同じ時間に、同じ場所で。", "近くにいた人とすれ違うために、おおよその範囲を使います。正確な場所は相手に表示されません。", "使用中の許可へ", "今はしない")
        case .always: return ("バックグラウンド", "moon", "ポケットに入れたまま。", "アプリを閉じている間にもすれ違うには、位置情報を「常に」にします。", "常に許可する", "使用中のみで続ける")
        case .bluetooth: return ("Bluetooth", "near", "すぐそばの人を見つける。", "近くの端末と一時的な合図を交換します。合図は15分ごとに変わります。", "Bluetoothの許可へ", "今はしない")
        case .notifications: return ("お知らせ", "bell", "今日のすれ違いを、夜に。", "すれ違った日のまとめや、1年前の写真、友達申請、コメント、参加イベントをお知らせします。種類とまとめの時刻は後から選べます。", "通知を許可する", "今はしない")
        }
    }

    var body: some View {
        let t = texts
        PageScreen(title: t.nav, scroll: false) {
            Art(icon: t.icon)
            H2(t.title)
            Hint(t.hint)
            Spacer(minLength: 0)
        } bottom: {
            Btn(t.ok) { allow() }.disabled(waiting)
            Btn(t.skip, kind: .bare) { next(false) }
        }
        .onChange(of: app.locationStatus) { _, s in
            guard waiting else { return }
            if kind == .location && s != .notDetermined { waiting = false; next(s == .authorizedWhenInUse || s == .authorizedAlways) }
            if kind == .always && s == .authorizedAlways { waiting = false; next(true) }
        }
        .onChange(of: phase) { _, p in
            // 「常に」の確認を閉じて戻ってきたら次へ（選ばれなくても進む）
            if kind == .always && waiting && p == .active {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if waiting { waiting = false; next(app.locationStatus == .authorizedAlways) } }
            }
        }
    }

    private func allow() {
        switch kind {
        case .location:
            if app.locationStatus == .notDetermined { waiting = true; app.loc.requestWhenInUse() } else { next(app.locationStatus != .denied) }
        case .always:
            waiting = true
            app.loc.requestAlways()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if waiting && phase == .active { waiting = false; next(app.locationStatus == .authorizedAlways) } }
        case .bluetooth:
            waiting = true
            app.ble.start()
            Task {
                for _ in 0..<120 where CBManager.authorization == .notDetermined { try? await Task.sleep(nanoseconds: 250_000_000) }
                waiting = false
                next(CBManager.authorization == .allowedAlways)
            }
        case .notifications:
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
                DispatchQueue.main.async { next(ok) }
            }
        }
    }
}

enum GoogleLogin {
    static var clientID: String? {
        let s = (Bundle.main.object(forInfoDictionaryKey: "GOOGLE_CLIENT_ID") as? String) ?? ""
        return s.hasSuffix(".apps.googleusercontent.com") ? s : nil
    }
    private static var scheme: String? {
        clientID.map { "com.googleusercontent.apps." + $0.replacingOccurrences(of: ".apps.googleusercontent.com", with: "") }
    }

    private final class Anchor: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }
    private static let anchor = Anchor()

    @MainActor
    static func start() async -> (String, String?)? {
        guard let cid = clientID, let scheme else { return nil }
        let verifier = (0..<64).map { _ in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~".randomElement()! }.map(String.init).joined()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let redirect = scheme + ":/oauth"
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            .init(name: "client_id", value: cid), .init(name: "redirect_uri", value: redirect),
            .init(name: "response_type", value: "code"), .init(name: "scope", value: "openid email profile"),
            .init(name: "code_challenge", value: challenge), .init(name: "code_challenge_method", value: "S256"),
            .init(name: "prompt", value: "select_account"),
        ]
        let callback: URL? = await withCheckedContinuation { cont in
            let s = ASWebAuthenticationSession(url: c.url!, callbackURLScheme: scheme) { url, _ in cont.resume(returning: url) }
            s.presentationContextProvider = anchor
            s.prefersEphemeralWebBrowserSession = false
            if !s.start() { cont.resume(returning: nil) }
        }
        guard let cb = callback, let code = URLComponents(url: cb, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else { return nil }
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let form = ["client_id": cid, "code": code, "code_verifier": verifier, "grant_type": "authorization_code", "redirect_uri": redirect]
        req.httpBody = form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }.joined(separator: "&").data(using: .utf8)
        guard let res = try? await URLSession.shared.data(for: req),
              let j = try? JSONSerialization.jsonObject(with: res.0) as? [String: Any], let idt = j["id_token"] as? String else { return nil }
        // 名前（初期値用）
        var name: String?
        let parts = idt.split(separator: ".")
        if parts.count > 1 {
            var p = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while p.count % 4 != 0 { p += "=" }
            if let pd = Data(base64Encoded: p), let cl = try? JSONSerialization.jsonObject(with: pd) as? [String: Any] { name = cl["name"] as? String }
        }
        return (idt, name)
    }
}
