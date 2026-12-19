import SwiftUI

/// 画面の土台：上の行（ロゴ・停止中・お知らせ・設定）／中身／下の5つの操作
struct RootView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var app: AppModel
    @Environment(\.scenePhase) private var phase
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
                if app.showReveal && !(app.todayHome?.people.isEmpty ?? true) &&
                    nav.path.isEmpty && nav.tab == .home && nav.camera == nil && nav.photo == nil {
                    RevealView().transition(.opacity).zIndex(10)
                }
            }
            ToastLayer().zIndex(20)
        }
        .environmentObject(nav)
        .foregroundColor(Theme.text)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: app.showReveal)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: app.onboarded && app.registered)
        .fullScreenCover(item: $nav.camera) { _ in CameraView().environmentObject(nav).overlay { ToastLayer() } }
        .task(id: app.uid + String(app.registered)) {
            if app.registered { await app.loadNetwork() }
        }
        .task(id: [app.alertDestination ?? "", String(nav.camera == nil && nav.photo == nil),
                    String(app.registered && app.onboarded && phase == .active)]) {
            guard app.registered,app.onboarded,phase == .active,nav.camera == nil,nav.photo == nil,
                  let target = app.alertDestination else { return }
            app.alertDestination = nil
            nav.home()
            if target == "notices" { nav.push(.notices) }
            if target.hasPrefix("record/") { nav.push(.record(String(target.dropFirst(7)))) }
            if target.hasPrefix("event/") { nav.push(.event(String(target.dropFirst(6)))) }
        }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                if app.recordDay != Day.today() {
                    nav.photo = nil
                    if case .some(.personRecord(_)) = nav.path.last { nav.path.removeLast() }
                    app.newDay()
                }
                let now = Date()
                let next = Day.cal.date(byAdding: .day, value: 1, to: Day.cal.startOfDay(for: now))!
                do { try await Task.sleep(for: .seconds(max(0.05, next.timeIntervalSinceNow))) }
                catch { return }
            }
        }
        .fullScreenCover(item: $nav.photo) { p in PhotoViewer(id: p.id) }
        .onChange(of: app.home?.feed.map(\.id)) { old, current in
            if let id = nav.photo?.id, old?.contains(id) == true, current?.contains(id) != true {
                nav.photo = nil
            }
        }
        .onChange(of: app.uid) { _, _ in
            nav.photo = nil
            nav.camera = nil
            nav.home()
        }
        .onChange(of: nav.path) { _, path in
            if path.contains(.encountersList) { app.revealDone() }
        }
        .task(id: [app.pendingInvite ?? "", String(app.onboarded && app.registered),
                   String(nav.photo == nil && nav.camera == nil)]) {
            guard app.pendingInvite != nil, app.registered, app.onboarded,
                  nav.photo == nil, nav.camera == nil, nav.path.last != .search else { return }
            nav.push(.search)
        }
        #if DEBUG
        .onAppear {
            // シミュレーターで画面を撮るときだけ（-debugScreen camera など）。配布版には入らない
            switch UserDefaults.standard.string(forKey: "debugScreen") {
            case "camera", "story": nav.camera = CamMode()
            case "record": nav.push(.record(Day.today()))
            case "me": nav.tab = .me
            case "encounters": nav.push(.encountersList)
            case "share": nav.push(.share)
            case "map": nav.tab = .map
            case "notices": nav.push(.notices)
            case "friends": nav.tab = .friends
            case "settings": nav.push(.settings)
            default: break
            }
        }
        #endif
    }

    @ViewBuilder
    private func destination(_ r: Route) -> some View {
        switch r {
        case .connections(let index): ConnectionsView(index: index)
        case .event(let id): EventDetail(id:id)
        case .host: HostEvent()
        case .joinEvent: JoinEvent()
        case .encountersList: EncountersView(tabRoot:false)
        case .record(let day): MyRecordView(day: day)
        case .personRecord(let uid): PersonRecordView(uid: uid)
        case .alerts: AlertSettingsView()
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
        }
    }
}

/// 撮影はどのタブからも開ける。キャンセル時に元の画面を保つ。
struct MainTabs: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    var body: some View {
        VStack(spacing: 0) {
            if nav.tab == .home || nav.tab == .me {
                TopBar(me: nav.tab == .me)
            }
            Group {
                switch nav.tab {
                case .home: HomeView()
                case .map: CityMapView()
                case .friends: FriendsView(tabRoot: true)
                case .me: MeView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            TabBar()
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}

/// 常に同じ場所から今日の一覧へ。自分のタブではプロフィールの今日欄に置く。
struct TopBar: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var me = false

    var body: some View {
        HStack(spacing: 0) {
            Image("WalkshakeWordmark")
                .renderingMode(.original).resizable().scaledToFit()
                .frame(minWidth: 84, idealWidth: 132, maxWidth: 132)
                .padding(.leading, 8)
                .accessibilityLabel("Walkshake")
            Spacer(minLength: 6)
            if !me { TodayButton().layoutPriority(1) }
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

/// 選択中のタブは緑。中央はタブを切り替えない撮影アクション。
struct TabBar: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    var body: some View {
        HStack(spacing: 0) {
            tab(.home, "ホーム", icon: nav.tab == .home ? "home.fill" : "home")
            tab(.map, "マップ", icon: "map")
            Button { nav.take(app) } label: {
                VStack(spacing: 3) {
                    Icon(name: "camera", size: 22)
                        .foregroundColor(Theme.bg)
                        .frame(width: 46, height: 32)
                        .background(Theme.acc, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    Text("撮る").font(.caption2.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle())
            }
            .accessibilityLabel("撮る")
            .accessibilityHint(app.me?.currentPost() == nil ? "今日の記録を始める" : "今日の記録に写真を追加")
            tab(.friends, "つながり", icon: "group", badge: !(app.me?.requests.isEmpty ?? true))
            tab(.me, "自分", icon: "me")
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(minHeight: 60)
        .background(Theme.bg.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.tabLine).frame(height: 1) }
    }

    private func tab(_ destination: MainTab, _ title: String, icon: String, badge: Bool = false) -> some View {
        let selected = nav.tab == destination
        return Button { nav.select(destination) } label: {
            VStack(spacing: 4) {
                Group {
                    if selected && destination == .me {
                        Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 25)
                    } else {
                        if destination == .map { Image(systemName: selected ? "map.fill" : "map").font(.system(size:21)) } else { Icon(name: icon, size: 24) }
                    }
                }
                .frame(width: 28, height: 28)
                .overlay(alignment: .topTrailing) {
                    if badge { Circle().fill(Theme.red).frame(width: 7, height: 7) }
                }
                Text(title).font(.caption2.weight(selected ? .bold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundColor(selected ? Theme.acc : Theme.quiet)
            .frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle())
        }
        .accessibilityLabel(badge ? "\(title)、申請あり" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
