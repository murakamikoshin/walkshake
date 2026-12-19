import SwiftUI
import UIKit
import UserNotifications

struct AlertSettingsView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var status: UNAuthorizationStatus?
    @State private var requesting = false

    var body: some View {
        PageScreen(title: "通知設定") {
            permission
            BlockTitle("すれ違いと写真")
            Block {
                option("今日のまとめ", "すれ違いがあった日だけ", $app.alerts.summary)
                if app.alerts.summary {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("まとめの時刻（日本時間）").font(.footnote).foregroundStyle(Theme.quiet)
                        Picker("まとめの時刻（日本時間）", selection: $app.alerts.hour) {
                            ForEach(18...21, id: \.self) { h in Text("\(h)時").tag(h) }
                        }.pickerStyle(.segmented)
                    }.padding(14)
                }
                option("1年前の今日", "写真がある日の朝9時30分", $app.alerts.year)
            }
            BlockTitle("つながり")
            Block {
                option("友達申請", nil, $app.alerts.requests)
                option("友達のコメント", nil, $app.alerts.comments)
            }
            BlockTitle("イベント")
            Block {
                option("イベント開始前", "参加予定のイベントの30分前", $app.alerts.events)
                option("主催者からのお知らせ", "参加イベントの更新・中止", $app.alerts.announcements)
            }
            VStack(alignment: .leading, spacing: 12) {
                Label("日本時間の22時から翌朝8時までは通知を休みます。", systemImage: "moon")
                Label("ロック画面に名前や場所、コメントの内容は表示しません。", systemImage: "lock")
                Label("友達申請、コメント、主催者からのお知らせは、バックグラウンド更新時に1日2回までまとめて届けます。",
                      systemImage: "bell")
            }.font(.footnote).foregroundStyle(Theme.quiet).padding(.top, 6)
        }
        .task(id: phase) { if phase == .active { await check() } }
    }

    @ViewBuilder private var permission: some View {
        if status == .denied {
            Block {
                ItemRow(icon: "bell", title: "iPhoneの通知はオフです", sub: "iPhoneの設定を開く") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            Hint("通知を許可するまでは、アプリ内の「お知らせ」で確認できます。")
        } else if status == .notDetermined {
            Hint("受け取りたい通知を選べます。許可しなくても、アプリ内の「お知らせ」は確認できます。")
            Btn("iPhoneの通知を許可する") {
                requesting = true
                Task {
                    defer { requesting = false }
                    do {
                        _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                    } catch {
                        toast("通知の許可を確認できませんでした")
                    }
                    await check()
                }
            }.disabled(requesting)
        }
    }

    private func option(_ title: String, _ detail: String?, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                if let detail { Text(detail).font(.caption).foregroundStyle(Theme.quiet) }
            }
        }
        .tint(Theme.toggleOn).padding(.vertical, 12).padding(.horizontal, 14).frame(minHeight: 55)
    }

    private func check() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard !Task.isCancelled else { return }
        status = settings.authorizationStatus
        if status == .authorized || status == .provisional { app.reconcileAlerts() }
    }
}
