import SwiftUI

struct RootView: View {
    @EnvironmentObject var app: AppModel
    @State private var tab = 0
    @State private var toast: String?

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if !app.onboarded {
                OnboardingView()
            } else {
                VStack(spacing: 0) {
                    Group {
                        if tab == 0 { HomeView() } else { MeView() }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    TabBar(tab: $tab) { show("撮るは次の版で入る") }
                }
            }
            if let t = toast {
                VStack { Spacer(); Text(t).font(.system(size: 14, weight: .bold)).padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Theme.s2).foregroundColor(Theme.ink).clipShape(Capsule()).padding(.bottom, 120) }
                    .transition(.opacity)
            }
        }
        .foregroundColor(Theme.ink)
    }

    private func show(_ t: String) {
        withAnimation { toast = t }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { toast = nil } }
    }
}

/// 下のタブ：ホーム／撮る（真ん中の丸）／自分
struct TabBar: View {
    @Binding var tab: Int
    let onCamera: () -> Void
    var body: some View {
        HStack {
            item(0, "house.fill", "ホーム")
            Spacer()
            Button(action: onCamera) {
                ZStack {
                    Circle().fill(Theme.ink).frame(width: 66, height: 66)
                    Circle().stroke(Color.black, lineWidth: 3).frame(width: 30, height: 30)
                }
            }
            .accessibilityLabel("撮る")
            Spacer()
            item(1, "person.fill", "自分")
        }
        .padding(.horizontal, 44).padding(.top, 8).padding(.bottom, 4)
        .background(Theme.bg)
    }

    private func item(_ i: Int, _ icon: String, _ label: String) -> some View {
        Button { tab = i } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 20))
                Text(label).font(.system(size: 11, weight: .bold))
            }
            .foregroundColor(tab == i ? Theme.ink : Theme.mute)
            .frame(width: 64, height: 50)
        }
    }
}
