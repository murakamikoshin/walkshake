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
                    TabBar(tab: $tab) { camera = app.me?.todayPost == nil ? "today" : "story" }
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
        HStack(spacing: 2) {
            Logo(size: 25)
            Spacer()
            if app.paused {
                Text("停止中").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.mute).padding(.trailing, 6)
            }
            Button { bell = true } label: {
                Image(systemName: "bell").font(.system(size: 22)).frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if app.unread > 0 { Circle().fill(Theme.heart).frame(width: 8, height: 8).offset(x: -10, y: 10) }
                    }
            }
            .accessibilityLabel(app.unread > 0 ? "お知らせ、\(app.unread)件の新着" : "お知らせ")
            if tab == 1 {
                Button { settings = true } label: { Image(systemName: "line.3.horizontal").font(.system(size: 22)).frame(width: 44, height: 44) }
                    .accessibilityLabel("設定")
            }
        }
        .foregroundColor(Theme.ink)
        .padding(.leading, 16).padding(.trailing, 6).frame(height: 50)
    }
}

struct CamMode: Identifiable { let id: String }

/// 下のタブ：インスタと同じく「ホーム・＋・自分」をすべて同じ大きさの線のアイコンで並べる。
/// ＋は今日まだ投稿してなければ投稿、もう投稿してればストーリーのカメラを開く
struct TabBar: View {
    @Binding var tab: Int
    let onCamera: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            item(0, "house", "house.fill", "ホーム")
            Button(action: onCamera) {
                Image(systemName: "plus.app").font(.system(size: 25))
                    .foregroundColor(Theme.ink).frame(maxWidth: .infinity).frame(height: 48)
            }
            .accessibilityLabel("撮る")
            item(1, "person.crop.circle", "person.crop.circle.fill", "自分")
        }
        .padding(.top, 2)
        .background(Theme.bg.overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) })
    }

    private func item(_ i: Int, _ icon: String, _ on: String, _ label: String) -> some View {
        Button { tab = i } label: {
            Image(systemName: tab == i ? on : icon).font(.system(size: 24))
                .foregroundColor(Theme.ink)
                .frame(maxWidth: .infinity).frame(height: 48)
        }
        .accessibilityLabel(label)
    }
}
