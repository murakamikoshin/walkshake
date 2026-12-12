import SwiftUI

/// はじめて開いたとき：①アプリの一言 → ②名前 → ③許可（位置・Bluetooth・通知）
struct OnboardingView: View {
    @EnvironmentObject var app: AppModel
    @State private var step = 0
    @State private var name = ""
    @State private var asked: Set<String> = []
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if step == 0 {
                Spacer()
                Image("LaunchLogo").resizable().scaledToFit().frame(width: 120)
                Text("歩くだけで、\nすれ違った人が\nたまっていく。").font(.system(size: 34, weight: .black)).lineSpacing(4).padding(.top, 28)
                Spacer()
                PrimaryButton(title: "はじめる") { step = 1 }
            } else if step == 1 {
                Text("名前").font(.system(size: 28, weight: .black)).padding(.top, 40)
                TextField("", text: $name, prompt: Text("なぎ").foregroundColor(Theme.mute))
                    .font(.system(size: 22, weight: .bold)).padding(.horizontal, 16).frame(height: 58)
                    .background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.top, 20)
                    .focused($focused).submitLabel(.next)
                    .onChange(of: name) { _, v in if v.count > 20 { name = String(v.prefix(20)) } }
                Spacer()
                PrimaryButton(title: "次へ") { focused = false; step = 2 }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
            } else {
                Text("すれ違うために").font(.system(size: 28, weight: .black)).padding(.top, 40)
                VStack(spacing: 10) {
                    perm("location.fill", "位置情報", "「常に」にすると、閉じてる間もすれ違える", "loc") { app.loc.requestPermission() }
                    perm("antenna.radiowaves.left.and.right", "Bluetooth", "近くにいる人を見つける", "ble") { app.ble.start() }
                    perm("bell.fill", "通知", "すれ違ったら知らせる", "noti") { app.requestNotifications() }
                }
                .padding(.top, 24)
                Spacer()
                PrimaryButton(title: "始める") { app.finishOnboarding(name: name.trimmingCharacters(in: .whitespaces)) }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 20)
        .onAppear { if step == 1 { focused = true } }
        .onChange(of: step) { _, s in if s == 1 { focused = true } }
    }

    private func perm(_ icon: String, _ title: String, _ sub: String, _ key: String, _ action: @escaping () -> Void) -> some View {
        Button {
            asked.insert(key); action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 20)).frame(width: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 16, weight: .bold))
                    Text(sub).font(.system(size: 13)).foregroundColor(Theme.mute)
                }
                Spacer()
                Image(systemName: asked.contains(key) ? "checkmark.circle.fill" : "chevron.right").foregroundColor(asked.contains(key) ? Theme.ink : Theme.mute)
            }
            .padding(16).background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .foregroundColor(Theme.ink)
    }
}
