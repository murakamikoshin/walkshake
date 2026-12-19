import SwiftUI
import UIKit
import CoreLocation
import CoreBluetooth
import UserNotifications

/// 29 設定：すれ違い／通知／アカウント／バージョン（5回押すとテスト用）
struct SettingsView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var taps = 0
    @State private var debug = false

    @State private var savingSearch = false

    var body: some View {
        PageScreen(title: "設定") {
            Toggle(isOn: Binding(get: { !app.paused }, set: { app.paused = !$0 })) {
                HStack(spacing: 12) {
                    CrossingMark().frame(width: 28, height: 24)
                        .foregroundStyle(app.paused ? Theme.quiet : Theme.acc).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("自動ですれ違う").font(.headline)
                        Small(app.paused ? "一時停止中" : "端末で許可した機能を使います")
                    }
                }
            }
            .tint(Theme.toggleOn)
            .padding(16).background(Theme.well, in: RoundedRectangle(cornerRadius: 18))

            BlockTitle("すれ違いと通知")
            Block {
                ItemRow(icon: "map", title: "端末の許可", sub: "位置情報・Bluetooth・通知") { nav.push(.permission) }
                SettingSwitch(title: "電車・車では記録しない", on: $app.noMoving)
                SettingSwitch(title: "省電力", on: $app.powerSave)
                ItemRow(icon: "bell", title: "通知の種類と時刻") { nav.push(.alerts) }
            }
            Small("省電力をオンにすると、移動中に位置情報を取得する回数が減ります。")
            BlockTitle("アカウント")
            Block {
                ItemRow(icon: "me", title: "プロフィールを編集") { nav.push(.edit) }
                ItemRow(icon: "lock", title: "ログイン方法を追加", sub: loginText) { nav.push(.link) }
                SettingSwitch(title: "IDで検索できる", on: Binding(
                    get: { app.me?.profile.searchable ?? false }, set: saveSearch))
                    .disabled(savingSearch || app.me == nil)
            }
            Small("ID検索をオフにしても、招待リンクやQRコードからは見つけられます。")
            Button { taps += 1; if taps >= 5 { app.debug = true; debug = true; taps = 0 } } label: {
                Text("Walkshake　\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minHeight: 44)
            }
            if app.debug {
                Button("テスト用") { debug = true }.font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minHeight: 44)
            }
        }
        .sheet(isPresented: $debug) { DebugView() }
    }

    private func saveSearch(_ enabled: Bool) {
        guard !savingSearch, app.me != nil else { return }
        savingSearch = true
        Task {
            defer { savingSearch = false }
            if let error = await app.updateProfile(["searchable": enabled]) { toast(error) }
        }
    }

    private var loginText: String {
        guard app.me != nil else { return "確認中…" }
        var t: [String] = []
        let l = app.me?.logins ?? []
        if l.contains("apple") { t.append("Apple") }
        if l.contains("google") { t.append("Google") }
        if app.me?.email != nil { t.append("メール") }
        return t.isEmpty ? "まだありません" : t.joined(separator: "・") + " 追加済み"
    }
}

/// テスト用（すれ違いの記録・ログ）
struct DebugView: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject var log = Log.shared
    var body: some View {
        NavigationStack {
            List {
                Toggle("Bluetooth", isOn: $app.bleOn)
                Button("今すぐ同期") { Task { await app.refreshAll() } }
                if let s = app.lastSync { Text("最後の同期 \(s.formatted(date: .omitted, time: .standard))").font(.footnote) }
                ForEach(app.encounters) { e in
                    HStack { Text(e.name); Spacer(); Text(e.methods.map(AppModel.label).joined(separator: "・")).font(.caption) }
                }
                ShareLink(item: log.text()) { Label("ログを送る", systemImage: "square.and.arrow.up") }
                Button("ログを消す", role: .destructive) { log.clear() }
                ForEach(log.lines.prefix(200)) { l in
                    HStack(alignment: .top, spacing: 8) {
                        Text(l.at.formatted(date: .omitted, time: .standard)).font(.system(size: 11, design: .monospaced)).foregroundColor(.secondary)
                        Text(l.text).font(.system(size: 12))
                    }
                }
                Button("テスト用を隠す") { app.debug = false }
            }
            .navigationTitle("テスト用").navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}

/// 許可を求めるときだけマネージャーを作る。記録の開始・再開はAppModelに任せる。
private final class BluetoothAccess: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var status = CBManager.authorization
    private var manager: CBCentralManager?

    func request() {
        guard CBManager.authorization == .notDetermined else { refresh(); return }
        manager = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) { refresh() }

    func refresh() {
        status = CBManager.authorization
        if status != .notDetermined { manager = nil }
    }
}

/// 初回と設定で同じ状態を表示。許可ダイアログの結果だけで画面遷移させない。
struct PermissionStatusView: View {
    var onboarding = false
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.scenePhase) private var phase
    @StateObject private var bluetooth = BluetoothAccess()
    @State private var notifications: UNAuthorizationStatus?
    @State private var requestedAlways = false

    var body: some View {
        PageScreen(title: "端末の許可", tabRoot: onboarding) {
            if onboarding {
                H2("すれ違いの準備")
                Hint("自動ですれ違うには、位置情報かBluetoothを許可します。どちらも後から設定できます。")
            } else if app.paused {
                Label("自動のすれ違いは一時停止中です", systemImage: "pause.circle")
                    .font(.subheadline)
            }

            Block {
                location
                if app.locationStatus == .authorizedWhenInUse {
                    option("moon", "アプリを閉じている間", "位置情報を「常に」にすると、画面を開いていない間もすれ違えます。", requestedAlways ? "設定を開く" : "常に許可する", enabled: false) {
                        if requestedAlways { openSettings() }
                        else { requestedAlways = true; app.loc.requestAlways() }
                    }
                }
                bluetoothOption
                notificationOption
            }
            Small("許可した機能の変更はiPhoneの設定で行えます。")
        } bottom: {
            if onboarding {
                Btn("ホームへ") { app.finishOnboarding() }
            } else {
                Btn("ホームに戻る", kind: .minor) { nav.home() }
            }
        }
        .task(id: phase) {
            if phase == .active {
                bluetooth.refresh()
                await refreshNotifications()
            }
        }
        .onChange(of: bluetooth.status) { _, status in
            if status == .allowedAlways && !onboarding { app.startEnginesIfReady() }
        }
    }

    private var location: some View {
        let status = app.locationStatus
        let allowed = status == .authorizedAlways || status == .authorizedWhenInUse
        let label = status == .authorizedAlways ? "常に許可" : (allowed ? "使用中のみ" : actionText(status == .notDetermined))
        return option("map", "位置情報", "同じ時間帯に近くにいた人を探します。正確な位置は相手に表示されません。", label, enabled: allowed) {
            if status == .notDetermined { app.loc.requestWhenInUse() }
            else { openSettings() }
        }
    }

    private var bluetoothOption: some View {
        let allowed = bluetooth.status == .allowedAlways
        let first = bluetooth.status == .notDetermined
        return option("near", "Bluetooth", "近くの端末と、15分ごとに変わる合図を交換します。", allowed ? "許可済み" : actionText(first), enabled: allowed) {
            if first { bluetooth.request() }
            else { openSettings() }
        }
    }

    @ViewBuilder private var notificationOption: some View {
        if let status = notifications {
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            let first = status == .notDetermined
            option("bell", "通知", "今日のすれ違いや友達からの反応をお知らせします。", allowed ? "許可済み" : actionText(first), enabled: allowed) {
                if first {
                    Task {
                        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                        await refreshNotifications()
                        app.reconcileAlerts()
                    }
                } else { openSettings(UIApplication.openNotificationSettingsURLString) }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 56)
        }
    }

    private func option(_ icon: String, _ title: String, _ detail: String, _ action: String, enabled: Bool,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(alignment: .top, spacing: 12) {
                Icon(name: icon, size: 21).padding(.top, 2)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.headline)
                    Text(detail).font(.footnote).foregroundStyle(Theme.quiet).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 5) {
                        if enabled { Image(systemName: "checkmark") }
                        Text(action)
                        Image(systemName: "chevron.right").font(.caption2)
                    }.font(.subheadline.bold()).foregroundStyle(Theme.acc)
                }
                Spacer(minLength: 0)
            }.padding(14).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityHint(enabled ? "iPhoneの設定を開く" : action)
    }

    private func actionText(_ first: Bool) -> String { first ? "許可する" : "オフ・設定を開く" }

    private func refreshNotifications() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notifications = settings.authorizationStatus
    }

    private func openSettings(_ path: String? = nil) {
        if let url = URL(string: path ?? UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

/// 登録済みアカウントに切り替わる可能性をログイン前に伝える。
struct LinkLoginView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            NavLine("ログイン方法を追加")
            WelcomeBody(linking: true) { r, _ in
                if case .loggedIn = r { toast("そのアカウントに切り替えました") } else { toast("ログイン方法を追加しました") }
                Task { await app.refreshAll() }
                dismiss()
            }
        }
        .background(Color.black.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .swipeBack()
    }
}
