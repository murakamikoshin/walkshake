import CoreBluetooth
import SwiftUI
import UIKit

/// 探す操作をしたときだけ端末同士で合図する。表示する相手はサーバーで確認した当日分に限る。
struct NearbyView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started: Date?
    @State private var candidates = Set<String>()
    @State private var failed = false
    @State private var ended = false
    @State private var previousIdleSetting = false

    private var people: [Person] {
        (app.todayHome?.people ?? []).filter { candidates.contains($0.uid) }
    }

    var body: some View {
        PageScreen(title: "近くの人と") {
            if app.paused {
                Label("すれ違いは停止中です", systemImage: "pause.circle").font(.headline)
                Hint("設定ですれ違いを再開すると、近くの人と試せます。")
            } else if failed {
                Label("探索を始められませんでした", systemImage: "exclamationmark.circle").font(.headline)
                Hint("Wi-FiとBluetoothをオンにして、設定でローカルネットワークとBluetoothの許可を確認してください。")
                Btn("iPhoneの設定を開く", kind: .minor) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            } else {
                signal
                if people.isEmpty {
                    Text(ended ? "今回の探索は終了しました" : (started == nil ? "一緒に「探す」をタップ" : "相手もこの画面を開いてね"))
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Hint("近くの人もこの画面を開き、Wi-FiとBluetoothをオンにして、同時に探してみてください。")
                } else {
                    Text("\(people.count)人とすれ違いました").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Block {
                        ForEach(people) { person in
                            PersonRow(uid: person.uid, name: person.name, iconv: person.iconv,
                                      sub: person.times > 1 ? "再会" : "初めてのすれ違い") {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.acc)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                }
                if app.offline {
                    Hint("通信を確認できません。再接続したら、もう一度探してください。")
                }
                Label {
                    Text("探索中は近くの端末と識別用のIDを交換します。すれ違いはすぐに記録され、友達の追加はあとから選べます。")
                } icon: {
                    Image(systemName: "hand.raised")
                }
                .font(.footnote).foregroundStyle(Theme.quiet).padding(.top, 4)
            }
        } bottom: {
            if app.paused {
                Btn("設定を開く") { nav.push(.settings) }
            } else if failed {
                Btn("もう一度試す") { begin() }
            } else {
                VStack(spacing: 10) {
                    if !people.isEmpty { Btn("今日のすれ違いを見る") { openList() } }
                    if started != nil {
                        Btn("探索をやめる", kind: .minor) { stop() }
                    } else {
                        Btn(ended ? "もう一度探す" : "探す", kind: people.isEmpty ? .primary : .minor) { begin() }
                    }
                }
            }
        }
        .onDisappear { stop() }
        .onChange(of: phase) { _, value in if value == .background { stop() } }
        .onChange(of: app.paused) { _, paused in if paused { reset() } }
        .onChange(of: app.recordDay) { _, _ in reset() }
        .onChange(of: app.uid) { _, _ in reset() }
        .onChange(of: nav.path) { _, path in if path.last != .near { stop() } }
        .onChange(of: people.count) { before, after in
            if started != nil, after > before {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                UIAccessibility.post(notification: .announcement, argument: "\(after)人とすれ違いました")
            }
        }
        .task(id: started) {
            guard let session = started else { return }
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            if started == session { stop() }
        }
    }

    private var signal: some View {
        HStack(spacing: 10) {
            CrossingMark().frame(width: 24, height: 20).foregroundStyle(Theme.acc).accessibilityHidden(true)
            Text(started != nil ? "探しています" : (ended ? "探索終了" : "近くの人とすれ違う"))
                .font(.subheadline.weight(.semibold))
            Spacer(minLength: 0)
            if let started {
                Text(timerInterval: started...started.addingTimeInterval(60), countsDown: true)
                    .monospacedDigit().multilineTextAlignment(.trailing).frame(maxWidth: 68)
                    .accessibilityLabel("残り時間")
            } else if !ended {
                Text("60秒").font(.footnote).foregroundStyle(Theme.quiet)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(Theme.well, in: RoundedRectangle(cornerRadius: 16))
    }

    private func begin() {
        guard started == nil, !app.paused, phase == .active else { return }
        guard CBManager.authorization != .denied, CBManager.authorization != .restricted else {
            failed = true
            return
        }
        failed = false
        ended = false
        candidates = []
        let account = app.uid
        let session = Date()
        started = session
        previousIdleSetting = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        app.nearby.onFound = { uid, _, seconds in
            guard started == session, app.uid == account, !app.paused, nav.path.last == .near,
                  !candidates.contains(uid) else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { _ = candidates.insert(uid) }
            app.metNearby(uid: uid, name: "Walkshake", seconds: seconds)
        }
        app.nearby.onFail = {
            guard started == session else { return }
            stop()
            failed = true
        }
        // 旧版とも合図できるよう名前の欄は残し、プロフィール名は送らない。
        app.nearby.start(uid: account, name: "Walkshake")
    }

    private func stop() {
        guard started != nil else { return }
        started = nil
        ended = true
        app.nearby.onFound = { _, _, _ in }
        app.nearby.onFail = {}
        app.nearby.stop()
        UIApplication.shared.isIdleTimerDisabled = previousIdleSetting
    }

    private func reset() {
        stop()
        candidates = []
        failed = false
        ended = false
    }

    private func openList() {
        stop()
        if nav.path.dropLast().last == .encountersList {
            dismiss()
        } else if nav.path.last == .near {
            nav.path = Array(nav.path.dropLast()) + [.encountersList]
        }
    }
}

/// 開いた時点での未読をまとめ、ほかの画面を見ている間は既読にしない。
struct NoticesView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.scenePhase) private var phase
    @State private var blocking: Notice?
    @State private var seenOnEntry: Double?

    var body: some View {
        let seen = seenOnEntry ?? app.noticesSeenAt
        let fresh = app.notices.filter { $0.t > seen }
        let read = app.notices.filter { $0.t <= seen }
        let day = Day.today()
        let today = read.filter { Day.today(Date(timeIntervalSince1970: $0.t)) == day }
        let older = read.filter { Day.today(Date(timeIntervalSince1970: $0.t)) != day }
        PageScreen(title: "お知らせ") {
            if app.notices.isEmpty {
                Label("まだお知らせはありません", systemImage: "bell").font(.headline)
                Hint("写真への反応や友達申請、参加したイベントの更新がここに届きます。")
                Btn("今日すれ違った人を見る", kind: .minor) { nav.push(.encountersList) }
            }
            if !fresh.isEmpty { section("新着", fresh, highlight: true) }
            if !today.isEmpty { section("今日", today) }
            if !older.isEmpty { section("それより前", older) }
        }
        .refreshable { await app.refreshAll() }
        .overlay(alignment: .topTrailing) {
            Button { nav.push(.alerts) } label: {
                Image(systemName: "slider.horizontal.3").font(.headline).frame(width: 44, height: 52)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).padding(.trailing, 9).accessibilityLabel("通知設定")
        }
        .onAppear { markRead() }
        .onChange(of: phase) { _, _ in markRead() }
        .onChange(of: app.notices) { _, _ in markRead() }
        .onChange(of: nav.path) { _, _ in markRead() }
        .sheet(item: $blocking) { n in
            SheetBox(title: "ブロックしますか？") {
                Hint("この人と今後すれ違わなくなります。相手には通知されません。")
                Btn("ブロックする", kind: .sheetMinorRed) {
                    if let other = n.other { app.block(other) }
                    blocking = nil
                    toast("ブロックしました")
                }.padding(.top, 10)
            }
            .fitSheet()
        }
    }

    private func markRead() {
        guard phase == .active, nav.path.last == .notices else { return }
        if seenOnEntry == nil { seenOnEntry = app.noticesSeenAt }
        if let latest = app.notices.map(\.t).max() {
            app.noticesSeenAt = max(app.noticesSeenAt, latest)
        }
    }

    private func section(_ title: String, _ list: [Notice], highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(title).font(.headline)
                if highlight {
                    Text("\(list.count)件").font(.caption.bold()).foregroundStyle(Theme.acc)
                }
            }.accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            Block {
                ForEach(list) { n in row(n) }
            }
        }.padding(.bottom, 6)
    }

    @ViewBuilder private func row(_ n: Notice) -> some View {
        let name = n.name ?? "すれ違った人"
        switch n.kind {
        case "event_news":
            if let id = n.post {
                ItemRow(icon: "bell", title: name, sub: "主催者からのお知らせ") { nav.push(.event(id)) }
            }
        case "event_cancel":
            Label(name + " は中止になりました", systemImage: "calendar.badge.minus")
                .font(.subheadline).padding(14).frame(maxWidth: .infinity, alignment: .leading)
        case "follow", "friend_ok", "friend_req":
            personLink(n, name: name, target: n.kind == "follow" ? .connections(0) : .friends)
        case "often":
            PersonRow(uid: n.other ?? "", name: name, iconv: n.iconv ?? 0, sub: "よくすれ違います") {
                IconButton(name: "dots", label: "メニュー") { blocking = n }
            }
        case "comment", "like", "react":
            if let post = n.post { personLink(n, name: name, target: .activity(post)) }
        default:
            PersonRow(uid: n.other ?? "", name: name, iconv: n.iconv ?? 0, sub: sub(n)) { EmptyView() }
        }
    }

    private func personLink(_ notice: Notice, name: String, target: Route) -> some View {
        Button { nav.push(target) } label: {
            PersonRow(uid: notice.other ?? "", name: name, iconv: notice.iconv ?? 0, sub: sub(notice)) {
                if notice.kind == "friend_req" {
                    Text("確認").font(.footnote.bold()).foregroundStyle(Theme.acc)
                }
                Icon(name: "right", size: 16)
            }.contentShape(Rectangle())
        }.buttonStyle(PressStyle())
    }

    private func sub(_ n: Notice) -> String {
        switch n.kind {
        case "like": return "あなたの写真にいいねしました"
        case "react": return "\(n.text ?? "")でリアクションしました"
        case "comment": return "あなたの写真にコメントしました"
        case "follow": return "フォローされました"
        case "friend_req": return "友達申請が届きました"
        case "friend_ok": return "友達になりました"
        default: return "お知らせ"
        }
    }
}
