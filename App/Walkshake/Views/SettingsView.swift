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

    var body: some View {
        PageScreen(title: "設定") {
            BlockTitle("すれ違い")
            Block {
                SettingSwitch(title: "すれ違う", on: Binding(get: { !app.paused }, set: { app.paused = !$0 }))
                SettingSwitch(title: "電車・車では記録しない", on: $app.noMoving)
                SettingSwitch(title: "省電力", on: $app.powerSave)
            }
            .padding(.bottom, 8)
            BlockTitle("通知")
            Block {
                HStack {
                    Text("まとめの通知").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Menu {
                        Picker("まとめの通知", selection: $app.notifyHour) {
                            ForEach([7, 12, 18, 19, 20, 21, 22, 23], id: \.self) { h in Text("\(h)時").tag(h) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("\(app.notifyHour)時").font(.system(size: 14))
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(Theme.quiet).frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 55)
                SettingSwitch(title: "1年前の今日", on: $app.yearAgo)
            }
            .padding(.bottom, 8)
            BlockTitle("アカウント")
            Block {
                ItemRow(icon: "lock", title: "ログイン方法を追加", sub: loginText) { nav.push(.link) }
                SettingSwitch(title: "IDで検索できる", on: Binding(get: { app.me?.profile.searchable ?? false }, set: { v in Task { _ = await app.updateProfile(["searchable": v]) } }))
                ItemRow(icon: "map", title: "端末の許可") { nav.push(.permission) }
            }
            .padding(.bottom, 8)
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

    private var loginText: String {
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
                Toggle("すれ違ったら通知", isOn: $app.notifyDebug)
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

/// 43 端末の許可：位置情報・Bluetooth・通知の状態。押すとiPhoneの設定へ
struct PermissionStatusView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var notify = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        PageScreen(title: "端末の許可") {
            Block {
                row("位置情報", ok: app.locationStatus == .authorizedAlways, sub: locText)
                row("Bluetooth", ok: CBManager.authorization == .allowedAlways, sub: CBManager.authorization == .allowedAlways ? "許可" : "オフ")
                row("通知", ok: notify, sub: notify ? "許可" : "オフ")
            }
            Hint("変更はiPhoneの設定から行います。")
            Spacer().frame(height: 22)
            Btn("ホームに戻る") { nav.home() }
        }
        .task { await refreshNotify() }
        .onChange(of: phase) { _, p in if p == .active { Task { await refreshNotify() } } }
    }

    private func refreshNotify() async {
        let s = await UNUserNotificationCenter.current().notificationSettings()
        notify = s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
    }

    private var locText: String {
        switch app.locationStatus {
        case .authorizedAlways: return "常に許可"
        case .authorizedWhenInUse: return "使用中のみ"
        default: return "オフ"
        }
    }

    private func row(_ t: String, ok: Bool, sub: String) -> some View {
        ItemRow(icon: ok ? "check" : "stop", title: t, sub: sub) {
            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
        }
    }
}

/// 30 ログイン方法の追加：はじめると同じ形で「今のアカウントに追加」
struct LinkLoginView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            NavLine("ログイン方法を追加")
            WelcomeBody(subtitle: "今のアカウントに追加") { r, _ in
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
