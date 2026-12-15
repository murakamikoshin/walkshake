import SwiftUI
import UserNotifications

struct AlertSettingsView: View {
    @EnvironmentObject private var app: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var status: UNAuthorizationStatus?
    var body: some View {
        PageScreen(title: "通知設定") {
            if status == .denied {
                Block {
                    ItemRow(icon: "bell", title: "iPhoneの通知はオフです", sub: "設定を開く") {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            } else if status == .notDetermined {
                Btn("iPhoneの通知を許可する") {
                    Task {
                        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                        await check()
                    }
                }
            }
            BlockTitle("振り返り")
            Block {
                option("今日のまとめ", "すれ違った日だけ", $app.alerts.summary)
                if app.alerts.summary {
                    HStack {
                        Text("まとめの時刻").font(.subheadline.weight(.semibold))
                        Spacer()
                        Picker("まとめの時刻", selection: $app.alerts.hour) {
                            ForEach(18...21, id: \.self) { h in Text("\(h)時").tag(h) }
                        }.labelsHidden().tint(Theme.text)
                    }.frame(minHeight: 55).padding(.horizontal, 14)
                }
                option("1年前の今日", "写真のある日だけ・9:30", $app.alerts.year)
            }
            BlockTitle("つながり")
            Block {
                SettingSwitch(title: "友達申請", on: $app.alerts.requests)
                SettingSwitch(title: "友達のコメント", on: $app.alerts.comments)
            }
            BlockTitle("イベント")
            Block {
                option("イベント開始前", "参加したイベントの30分前", $app.alerts.events)
                option("主催者からのお知らせ", "参加イベントの更新・中止", $app.alerts.announcements)
            }
            Hint("日本時間の22時〜翌8時は通知を休みます。ロック画面には、名前・場所・本文を表示しません。")
            Hint("申請・コメント・主催者からのお知らせは、バックグラウンド更新時に1日2回までまとめて通知します。")
            Hint("通知をオフにしても、アプリ内でお知らせを確認できます。")
        }.task(id: phase) { if phase == .active { await check() } }
    }
    private func option(_ title: String, _ detail: String, _ binding: Binding<Bool>) -> some View {
        Toggle(isOn: binding) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Theme.quiet)
            }
        }.tint(Theme.toggleOn).padding(.vertical, 12).padding(.horizontal, 14)
    }
    private func check() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        status = settings.authorizationStatus
        if status == .authorized || status == .provisional { app.reconcileAlerts() }
    }
}
