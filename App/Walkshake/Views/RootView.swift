import SwiftUI

/// 画面の構成：下のタブは「ホーム・撮る・自分」の3つ。上はベル（お知らせ）、歯車（設定）は自分タブのときだけ
struct RootView: View {
    @EnvironmentObject var app: AppModel
    @State private var tab = 0
    @State private var camera: String?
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
                    TabBar(tab: $tab)
                }
                if app.showReveal && !(app.home?.people.isEmpty ?? true) {
                    RevealView().transition(.opacity).zIndex(10)
                }
            }
        }
        .foregroundColor(Theme.ink)
        .animation(.easeOut(duration: 0.25), value: app.showReveal)
        .fullScreenCover(item: Binding(get: { camera.map { CamMode(id: $0) } }, set: { camera = $0?.id })) { m in CameraView(start: m.id) }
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
            Button { camera = app.me?.todayPost == nil ? "today" : "story" } label: {
                Image(systemName: "plus.app").font(.system(size: 21, weight: .semibold)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("撮る")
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

struct CamMode: Identifiable { let id: String }

/// 下のタブ：ホーム／自分の2つだけ（撮るのは上の＋・ストーリーの自分のアイコン・「まだ撮ってない」の帯から。インスタと同じく常に大きいボタンは置かない）
struct TabBar: View {
    @Binding var tab: Int
    var body: some View {
        HStack(spacing: 0) {
            item(0, "house", "house.fill", "ホーム")
            item(1, "person", "person.fill", "自分")
        }
        .padding(.top, 6)
        .background(Theme.bg.overlay(alignment: .top) { Rectangle().fill(Theme.s2).frame(height: 0.5) })
    }

    private func item(_ i: Int, _ icon: String, _ on: String, _ label: String) -> some View {
        Button { tab = i } label: {
            Image(systemName: tab == i ? on : icon).font(.system(size: 22, weight: tab == i ? .semibold : .regular))
                .foregroundColor(tab == i ? Theme.ink : Theme.mute)
                .frame(maxWidth: .infinity).frame(height: 46)
        }
        .accessibilityLabel(label)
    }
}
