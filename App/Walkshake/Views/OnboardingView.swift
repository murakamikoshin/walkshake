import SwiftUI
import AuthenticationServices
import CryptoKit
import UIKit

/// 初回は写真の公開範囲、アカウントへの追加時は切り替え条件を先に伝える。
struct WelcomeBody: View {
    @EnvironmentObject var app: AppModel
    var linking = false
    let done: (AppModel.EmailResult, String?) -> Void
    @State private var email = false
    @State private var busy = false

    var body: some View {
        GeometryReader { box in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if !linking {
                        Logo(width: min(176, box.size.width * 0.56))
                        welcomeArt.frame(height: min(360, max(132, box.size.height * 0.37)))
                            .padding(.vertical, 8)
                        Text("今日すれ違った人と、\n写真を見せ合う。")
                            .font(.title.bold()).kerning(-1)
                            .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Hint("写真ごとに、見せる相手を選べます。公開はその日の24時まで（日本時間）。")
                    } else {
                        Label(app.name, systemImage: "person.crop.circle")
                            .font(.title2.bold())
                        Hint("別のアカウントに登録済みの方法で続けると、そのアカウントに切り替わります。新しいメールアドレスを登録すると、以前のアドレスは使えなくなります。")
                    }
                    Spacer(minLength: 14)
                    loginMethods
                    if busy { ProgressView().tint(Theme.text).frame(maxWidth: .infinity) }
                }
                .padding(.horizontal, 22).padding(.vertical, 24)
                .frame(minHeight: box.size.height, alignment: .topLeading)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundStyle(Theme.text)
        .disabled(busy)
        .navigationDestination(isPresented: $email) { EmailFlow { r in email = false; done(r, nil) } }
    }

    private var welcomeArt: some View {
        ZStack {
            LinearGradient(colors: [Theme.acc.opacity(0.19), Theme.well], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let photo = UIImage(named: HomeJournal(date: Date(), me: nil).cover) {
                Color.clear.overlay { Image(uiImage: photo).resizable().scaledToFill() }
                LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
            }
            CrossingMark().frame(width: 112, height: 88).foregroundStyle(Theme.acc)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder private var loginMethods: some View {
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
        .frame(maxWidth: .infinity, minHeight: 49, maxHeight: 49)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        if GoogleLogin.isConfigured {
            Btn("Googleで続ける", kind: .outline) {
                busy = true
                Task {
                    guard let g = await GoogleLogin.start() else { busy = false; return }
                    run(name: g.1) { await app.signIn(provider: "google", idToken: g.0) }
                }
            }
        }
        Btn(kind: .minor, action: { email = true }) { Icon(name: "mail", size: 19); Text("メールで続ける") }
    }

    private func run(name: String?, _ f: @escaping @MainActor () async -> AppModel.EmailResult) {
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
                        .textContentType(.emailAddress).focused($focus).submitLabel(.send).onSubmit(send).disabled(busy)
                } bottom: {
                    Btn(busy ? "送信中…" : "コードを送る") { send() }.disabled(busy || !email.contains("@"))
                }
            } else {
                PageScreen(title: "確認コード", onBack: { if !busy { withAnimation { sent = false; code = "" } } }) {
                    H2("6桁のコードを入力")
                    Hint("\(email) 宛てに送りました。")
                    FieldBox(text: $code, placeholder: "000000", keyboard: .numberPad, center: true)
                        .textContentType(.oneTimeCode).focused($focus).disabled(busy)
                        .onChange(of: code) { _, v in
                            code = String(v.filter(\.isNumber).prefix(6))
                            if code.count == 6 { verify() }
                        }
                    Btn("送り直す", kind: .bare) { send() }.disabled(busy)
                } bottom: {
                    Btn(busy ? "確認中…" : "確かめる") { verify() }.disabled(busy || code.count < 6)
                }
            }
        }
        .onAppear { focus = true }
    }

    private func send() {
        guard !busy, email.contains("@") else { return }
        let e = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        email = e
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

/// 本人確認 → 新規登録の場合のみプロフィール → 任意の許可を一画面にまとめて選択
struct OnboardingFlow: View {
    @EnvironmentObject var app: AppModel
    enum Step: Hashable { case identity, age, permissions }
    @State private var path: [Step] = []
    @State private var name = ""
    @State private var handle = ""
    @State private var pref = ""
    @State private var year = 0

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeBody { r, suggested in
                if case .loggedIn = r { path = [.permissions] } else {
                    if let n = suggested, name.isEmpty { name = String(n.prefix(20)) }
                    path = [.identity]
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Step.self) { s in
                switch s {
                case .identity: IdentityStep(name: $name, handle: $handle) { path.append(.age) }
                case .age: AgeStep(pref: $pref, year: $year, name: name, handle: handle) { path = [.permissions] }
                case .permissions: PermissionStatusView(onboarding: true)
                }
            }
        }
        .tint(Theme.text)
        .onAppear {
            if app.registered && !app.onboarded && path.isEmpty { path = [.permissions] }
        }
    }
}

/// 34 名前とID
struct IdentityStep: View {
    @Binding var name: String
    @Binding var handle: String
    let next: () -> Void
    var body: some View {
        PageScreen(title: "プロフィール") {
            Small("プロフィール  1 / 2")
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
    // サーバーと同じ西暦・UTCで生年を確認する。
    private var thisYear: Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.component(.year, from: Date())
    }

    var body: some View {
        PageScreen(title: "地域と年齢") {
            Small("プロフィール  2 / 2")
            H2("住んでいる都道府県と生年")
            SelectBox(label: "都道府県", value: $pref, options: [""] + prefectures) { $0.isEmpty ? "選んでください" : $0 }
            SelectBox(label: "生まれた年", value: $year, options: [0] + Array((1900...thisYear).reversed())) {
                $0 == 0 ? "選んでください" : String($0) + "年"
            }
            Hint("生年は非公開です。16歳から利用でき、18歳未満と成人はすれ違いません。都道府県はプロフィールと図鑑に表示されます。")
        } bottom: {
            Btn(busy ? "登録中…" : "次へ") {
                guard !busy, year >= 1900, prefectures.contains(pref) else { return }
                if thisYear - year < 16 { toast("16歳から利用できます"); return }
                busy = true
                Task {
                    let e = await app.register(name: name.trimmingCharacters(in: .whitespaces), handle: handle, pref: pref, birthyear: year)
                    busy = false
                    if let e { toast(e) } else { next() }
                }
            }
            .disabled(busy || pref.isEmpty || year == 0)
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

    static var isConfigured: Bool {
        guard let scheme, let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] else { return false }
        return urlTypes.contains { ($0["CFBundleURLSchemes"] as? [String])?.contains(scheme) == true }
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
