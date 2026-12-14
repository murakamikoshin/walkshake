import SwiftUI
import AuthenticationServices
import CryptoKit
import UIKit

/// 登録・ログイン：Apple／Google／メール（Xと同じ並び）。
/// 登録済みのアカウントならそのアカウントに入る（機種変更・入れ直し）。新しければこの端末のアカウントにつなぐ
struct LoginButtons: View {
    @EnvironmentObject var app: AppModel
    /// 結果と、Apple・Googleから分かった名前（初めての人の名前の初期値に使う）
    let done: (AppModel.EmailResult, String?) -> Void
    @State private var emailSheet = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 10) {
            SignInWithAppleButton(.continue) { req in
                req.requestedScopes = [.fullName, .email]
            } onCompletion: { r in
                guard case .success(let a) = r, let c = a.credential as? ASAuthorizationAppleIDCredential,
                      let t = c.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                    if case .failure(let e) = r, (e as? ASAuthorizationError)?.code != .canceled { error = "Appleでログインできなかった" }
                    return
                }
                let nm = [c.fullName?.familyName, c.fullName?.givenName].compactMap { $0 }.joined()
                run(name: nm.isEmpty ? nil : nm) { await app.signIn(provider: "apple", idToken: t) }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 52).clipShape(Capsule())

            if GoogleLogin.clientID != nil {
                Button {
                    Task {
                        guard let g = await GoogleLogin.start() else { return }
                        run(name: g.1) { await app.signIn(provider: "google", idToken: g.0) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("G").font(.system(size: 19, weight: .bold))
                        Text("Googleで続ける").font(.system(size: 17, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity).frame(height: 52).background(Capsule().fill(Theme.ink)).foregroundColor(.black)
                }
            }

            Button { emailSheet = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "envelope").font(.system(size: 16, weight: .semibold))
                    Text("メールで続ける").font(.system(size: 17, weight: .semibold))
                }
                .frame(maxWidth: .infinity).frame(height: 52)
                .overlay(Capsule().stroke(Theme.ink.opacity(0.5), lineWidth: 1.5))
            }
            .foregroundColor(Theme.ink)

            if busy { ProgressView().tint(Theme.ink).padding(.top, 6) }
            if let e = error { Text(e).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.heart) }
        }
        .disabled(busy)
        .sheet(isPresented: $emailSheet) {
            EmailLoginView { r in emailSheet = false; done(r, nil) }
        }
    }

    private func run(name: String?, _ f: @escaping () async -> AppModel.EmailResult) {
        busy = true; error = nil
        Task {
            let r = await f()
            busy = false
            if case .failed(let m) = r { error = m } else { done(r, name) }
        }
    }
}

/// メールアドレス → 確認コード（6桁）
struct EmailLoginView: View {
    @EnvironmentObject var app: AppModel
    let done: (AppModel.EmailResult) -> Void
    @State private var email = ""
    @State private var code = ""
    @State private var sent = false
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(sent ? "確認コード" : "メールアドレス").font(.system(size: 26, weight: .bold)).padding(.top, 30)
            if sent {
                Text("\(email) に6桁のコードを送った").font(.system(size: 14)).foregroundColor(Theme.mute)
                TextField("", text: $code, prompt: Text("123456").foregroundColor(Theme.mute))
                    .keyboardType(.numberPad).textContentType(.oneTimeCode).focused($focus)
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 16).frame(height: 62).background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16))
                    .onChange(of: code) { _, v in
                        code = String(v.filter(\.isNumber).prefix(6))
                        if code.count == 6 { verify() }
                    }
                Button("送り直す") { send() }.font(.system(size: 14, weight: .bold)).foregroundColor(Theme.mute)
            } else {
                TextField("", text: $email, prompt: Text("you@example.com").foregroundColor(Theme.mute))
                    .keyboardType(.emailAddress).textContentType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focus).submitLabel(.send).onSubmit(send)
                    .font(.system(size: 20, weight: .bold))
                    .padding(.horizontal, 16).frame(height: 58).background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16))
                Text("ログインと、機種変更のときに使う。ほかの人には見えない").font(.system(size: 13)).foregroundColor(Theme.mute)
            }
            if let e = error { Text(e).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.heart) }
            Spacer()
            PrimaryButton(title: busy ? "…" : (sent ? "確かめる" : "コードを送る")) { sent ? verify() : send() }
                .disabled(busy || (sent ? code.count < 6 : !email.contains("@")))
                .opacity(busy || (sent ? code.count < 6 : !email.contains("@")) ? 0.4 : 1)
        }
        .padding(24)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundColor(Theme.ink)
        .onAppear { focus = true }
    }

    private func send() {
        let e = email.trimmingCharacters(in: .whitespaces).lowercased()
        busy = true; error = nil
        Task {
            if let m = await app.emailStart(e) { error = m } else { sent = true; code = ""; focus = true }
            busy = false
        }
    }

    private func verify() {
        guard !busy else { return }
        busy = true; error = nil
        Task {
            let r = await app.emailVerify(email.trimmingCharacters(in: .whitespaces).lowercased(), code: code)
            busy = false
            if case .failed(let m) = r { error = m; code = "" } else { done(r) }
        }
    }
}

/// Googleでログイン（SDKを使わず、Safariの画面でログインしてもらってIDトークンを受け取る）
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
