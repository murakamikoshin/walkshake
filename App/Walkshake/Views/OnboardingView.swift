import SwiftUI
import CoreLocation

/// はじめて開いたとき：一言 → 名前 → ID → 県と生まれた年 → 許可を1つずつ（位置・家の場所・Bluetooth・通知。「今はしない」も選べる）
struct OnboardingView: View {
    @EnvironmentObject var app: AppModel
    @State private var step = 0
    @State private var name = ""
    @State private var handle = ""
    @State private var pref = "東京"
    @State private var year = 2000
    @State private var error: String?
    @State private var busy = false
    @State private var homeSet = false
    @FocusState private var focused: Bool

    private let thisYear = Calendar.current.component(.year, from: Date())

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch step {
            case 0:
                Spacer()
                Image("LaunchLogo").resizable().scaledToFit().frame(width: 120)
                Text("歩くだけで、\nすれ違った人が\nたまっていく。").font(.system(size: 34, weight: .black)).lineSpacing(4).padding(.top, 28)
                Spacer()
                PrimaryButton(title: "はじめる") { step = 1 }
            case 1:
                title("名前")
                field($name, "なぎ")
                Spacer()
                next(disabled: name.trimmingCharacters(in: .whitespaces).isEmpty) {
                    if NG.bad(name) { error = "名前に使えない言葉が入ってる"; return }
                    step = 2
                }
            case 2:
                title("ID")
                HStack(spacing: 4) {
                    Text("@").font(.system(size: 22, weight: .bold)).foregroundColor(Theme.mute)
                    TextField("", text: $handle, prompt: Text("nagi_23").foregroundColor(Theme.mute))
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                        .font(.system(size: 22, weight: .bold)).focused($focused)
                        .onChange(of: handle) { _, v in handle = String(v.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(20)) }
                }
                .padding(.horizontal, 16).frame(height: 58).background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.top, 20)
                Text("英小文字・数字・_ と .（3〜20文字）。友達はこのIDかQRでつながる").font(.system(size: 13)).foregroundColor(Theme.mute).padding(.top, 10)
                Spacer()
                next(disabled: handle.count < 3) { step = 3 }
            case 3:
                title("住んでいる県と生まれた年")
                HStack {
                    Picker("県", selection: $pref) { ForEach(prefectures, id: \.self) { Text($0).tag($0) } }
                        .pickerStyle(.wheel).frame(maxWidth: .infinity)
                    Picker("年", selection: $year) { ForEach((1940...(thisYear - 16)).reversed(), id: \.self) { Text(String($0) + "年").tag($0) } }
                        .pickerStyle(.wheel).frame(maxWidth: .infinity)
                }
                .padding(.top, 10)
                Text("県はプロフィールと図鑑に出る。生まれた年は出ない（16歳から使える。18歳未満は大人とすれ違わない）").font(.system(size: 13)).foregroundColor(Theme.mute)
                Spacer()
                next(disabled: busy) {
                    busy = true
                    Task {
                        error = await app.register(name: name.trimmingCharacters(in: .whitespaces), handle: handle, pref: pref, birthyear: year)
                        busy = false
                        if error == nil { step = 4 } else if error?.contains("ID") == true { step = 2 }
                    }
                }
            case 4:
                perm("location.fill", "位置情報", "「常に」にすると、閉じてる間もすれ違える。送るのはだいたいのマス目だけ") {
                    app.loc.requestPermission(); step = 5
                }
            case 5:
                if app.locationStatus == .authorizedAlways || app.locationStatus == .authorizedWhenInUse {
                    title("家の場所")
                    Text("家の近くではすれ違わない。場所は少しずらして、このiPhoneの中だけに保存する").font(.system(size: 15)).foregroundColor(Theme.mute).padding(.top, 12)
                    if homeSet { Label("決めた", systemImage: "checkmark.circle.fill").font(.system(size: 17, weight: .bold)).padding(.top, 24) }
                    if let e = error { Text(e).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.heart).padding(.top, 10) }
                    Spacer()
                    if homeSet {
                        PrimaryButton(title: "次へ") { error = nil; step = 6 }
                    } else {
                        PrimaryButton(title: "今いる所を家にする") {
                            if app.addZoneHere("自宅") { homeSet = true; error = nil } else { error = "今の場所を取れなかった。少し待ってもう一度" }
                        }
                        Button("今は家にいない（設定であとから決める）") { step = 6 }.font(.system(size: 14, weight: .bold)).foregroundColor(Theme.mute)
                            .frame(maxWidth: .infinity).padding(.top, 14)
                    }
                } else if app.locationStatus == .notDetermined {
                    Spacer()
                    ProgressView().tint(Theme.ink).frame(maxWidth: .infinity)
                    Spacer()
                    Button("次へ") { step = 6 }.font(.system(size: 15, weight: .bold)).foregroundColor(Theme.mute).frame(maxWidth: .infinity).frame(height: 48)
                } else {
                    Color.clear.onAppear { step = 6 }
                }
            case 6:
                perm("antenna.radiowaves.left.and.right", "Bluetooth", "近くにいる人を見つける") { app.ble.start(); step = 7 }
            default:
                perm("bell.fill", "通知", "夜に今日のまとめ、♡や友達の申請を知らせる") { app.requestNotifications(); app.finishOnboarding() }
            }
            if let e = error, step != 5 { Text(e).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.heart).padding(.top, 10) }
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
        .onChange(of: step) { _, s in error = nil; focused = (s == 1 || s == 2) }
        .onAppear { app.loc.nudge() }
        .animation(.easeOut(duration: 0.2), value: step)
    }

    private func title(_ t: String) -> some View {
        Text(t).font(.system(size: 28, weight: .black)).padding(.top, 40)
    }

    private func field(_ b: Binding<String>, _ ph: String) -> some View {
        TextField("", text: b, prompt: Text(ph).foregroundColor(Theme.mute))
            .font(.system(size: 22, weight: .bold)).padding(.horizontal, 16).frame(height: 58)
            .background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.top, 20)
            .focused($focused).submitLabel(.next)
            .onChange(of: b.wrappedValue) { _, v in if v.count > 20 { b.wrappedValue = String(v.prefix(20)) } }
    }

    private func next(disabled: Bool, _ action: @escaping () -> Void) -> some View {
        PrimaryButton(title: busy ? "…" : "次へ") { focused = false; error = nil; action() }
            .disabled(disabled).opacity(disabled ? 0.4 : 1)
    }

    /// 許可は1つずつ。「今はしない」も選べる
    private func perm(_ icon: String, _ t: String, _ sub: String, _ allow: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Image(systemName: icon).font(.system(size: 44, weight: .semibold))
            Text(t).font(.system(size: 30, weight: .black)).padding(.top, 20)
            Text(sub).font(.system(size: 16)).foregroundColor(Theme.mute).padding(.top, 10)
            Spacer()
            PrimaryButton(title: "許可する", action: allow)
            Button("今はしない") {
                if step >= 7 { app.finishOnboarding() } else { step += 1 }
            }
            .font(.system(size: 15, weight: .bold)).foregroundColor(Theme.mute).frame(maxWidth: .infinity).frame(height: 48).padding(.top, 6)
        }
    }
}
