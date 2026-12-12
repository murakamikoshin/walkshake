import SwiftUI

/// 画面の構成：下のタブは「ホーム・撮る・自分」の3つ。上はベル（お知らせ）、歯車（設定）は自分タブのときだけ
struct RootView: View {
    @EnvironmentObject var app: AppModel
    @State private var tab = 0
    @State private var camera = false
    @State private var bell = false
    @State private var settings = false
    @State private var invite = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if !app.onboarded || !app.registered {
                OnboardingView()
            } else {
                VStack(spacing: 0) {
                    topBar
                    Group {
                        if tab == 0 { HomeView(openCamera: $camera) } else { MeView(openCamera: $camera) }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    TabBar(tab: $tab) { camera = true }
                }
                if app.showReveal && !(app.home?.people.isEmpty ?? true) {
                    RevealView().transition(.opacity).zIndex(10)
                }
            }
        }
        .foregroundColor(Theme.ink)
        .animation(.easeOut(duration: 0.25), value: app.showReveal)
        .fullScreenCover(isPresented: $camera) { CameraView() }
        .sheet(isPresented: $bell) { NoticesView() }
        .sheet(isPresented: $settings) { SettingsView() }
        .sheet(isPresented: $invite) { FriendsView() }
        .onChange(of: app.pendingInvite) { _, v in if v != nil && app.registered { invite = true } }
    }

    private var topBar: some View {
        HStack {
            Logo()
            Spacer()
            if app.paused {
                Text("すれ違い停止中").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.mute).padding(.trailing, 6)
            }
            Button { bell = true } label: {
                Image(systemName: "bell").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if app.unread > 0 { Circle().fill(Theme.ink).frame(width: 9, height: 9).offset(x: -9, y: 9) }
                    }
            }
            .accessibilityLabel(app.unread > 0 ? "お知らせ、\(app.unread)件の新着" : "お知らせ")
            if tab == 1 {
                Button { settings = true } label: { Image(systemName: "gearshape").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44) }
                    .accessibilityLabel("設定")
            }
        }
        .foregroundColor(Theme.ink)
        .padding(.leading, 20).padding(.trailing, 8).frame(height: 52)
    }
}

/// 下のタブ：ホーム／撮る（真ん中の丸）／自分。下は透けない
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
                Text(label).font(.system(size: 12, weight: .bold))
            }
            .foregroundColor(tab == i ? Theme.ink : Theme.mute)
            .frame(width: 64, height: 50)
        }
    }
}
