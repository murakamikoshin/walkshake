import SwiftUI

/// 画面の土台：上の行（ロゴ・停止中・お知らせ・設定）／中身（ホームか自分）／下のタブ（ホーム・＋・自分）
struct RootView: View {
    @EnvironmentObject var app: AppModel
    @StateObject private var nav = Nav()

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if !app.onboarded || !app.registered {
                OnboardingFlow()
                    .transition(.opacity)
            } else {
                NavigationStack(path: $nav.path) {
                    MainTabs()
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: Route.self) { r in destination(r) }
                }
                .tint(Theme.text)
                if app.showReveal && !(app.home?.people.isEmpty ?? true) {
                    RevealView().transition(.opacity).zIndex(10)
                }
            }
            ToastLayer().zIndex(20)
        }
        .environmentObject(nav)
        .foregroundColor(Theme.text)
        .animation(.easeOut(duration: 0.25), value: app.showReveal)
        .animation(.easeOut(duration: 0.3), value: app.onboarded && app.registered)
        .fullScreenCover(item: $nav.camera) { m in CameraView(start: m.id).environmentObject(nav) }
        .fullScreenCover(item: $nav.story) { s in StoryViewer(start: s).environmentObject(nav) }
        .fullScreenCover(item: $nav.photo) { p in PhotoViewer(id: p.id) }
        .onChange(of: app.pendingInvite) { _, v in if v != nil && app.registered { nav.push(.search) } }
        #if DEBUG
        .onAppear {
            // シミュレーターで画面を撮るときだけ（-debugScreen camera など）。配布版には入らない
            switch UserDefaults.standard.string(forKey: "debugScreen") {
            case "camera": nav.camera = CamMode(id: "today")
            case "story": nav.camera = CamMode(id: "story")
            case "me": nav.tab = 1
            case "settings": nav.push(.settings)
            default: break
            }
        }
        #endif
    }

    @ViewBuilder
    private func destination(_ r: Route) -> some View {
        switch r {
        case .notices: NoticesView()
        case .near: NearbyView()
        case .friends: FriendsView()
        case .search: SearchView()
        case .qr: MyQRView()
        case .scan: ScanView()
        case .settings: SettingsView()
        case .permission: PermissionStatusView()
        case .link: LinkLoginView()
        case .edit: ProfileEditView()
        case .places: ZukanView()
        case .share: ShareSheetView()
        case .ad: PageScreen(title: "スポンサー") { AdCard().padding(.horizontal, -21) }
        case .activity(let id): ActivityView(postID: id)
        case .encounters: EncountersView()
        }
    }
}

/// ホームと自分（タブ）
struct MainTabs: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    var body: some View {
        VStack(spacing: 0) {
            TopBar(me: nav.tab == 1)
            ZStack {
                if nav.tab == 0 { HomeView() } else { MeView() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            TabBar()
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}

/// 上の行：ロゴ／停止中／お知らせ（未読は赤い点）／設定（自分のときだけ）
struct TopBar: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var me = false

    var body: some View {
        HStack(spacing: 0) {
            Logo(width: 135).padding(.leading, 8)
            Spacer(minLength: 0)
            if app.paused {
                Button { app.paused = false; toast("すれ違いを再開しました") } label: {
                    Text("停止中").font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("すれ違いを停止中。押すと再開")
            }
            Button { nav.push(.notices) } label: {
                Icon(name: "bell").frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if app.unread > 0 {
                            Circle().fill(Theme.red).frame(width: 8, height: 8)
                                .overlay(Circle().stroke(Color.black, lineWidth: 2))
                                .offset(x: -9, y: 11)
                        }
                    }
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(app.unread > 0 ? "お知らせ、新着あり" : "お知らせ")
            if me { IconButton(name: "menu", label: "設定") { nav.push(.settings) } }
        }
        .padding(.horizontal, 9).frame(height: 52)
        .foregroundColor(Theme.text)
    }
}

/// 下のタブ：ホーム・＋・自分（高さ54・上に線）
struct TabBar: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    var body: some View {
        HStack(spacing: 0) {
            Button { nav.home() } label: {
                Icon(name: nav.tab == 0 ? "home.fill" : "home", size: 25).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("ホーム")
            Button { nav.take(app) } label: {
                Icon(name: "add", size: 25).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("撮る")
            Button { nav.me() } label: {
                Group {
                    if nav.tab == 1 { Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 27) }
                    else { Icon(name: "me", size: 25) }
                }
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("自分")
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
        .frame(height: 54)
        .background(Theme.bg.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.tabLine).frame(height: 1) }
    }
}
