import SwiftUI
import UIKit
import CoreBluetooth

/// 04 近くの人と：同じ画面を開いている人と、見つけたそばからすれ違う（自動で友達にはならない）
/// 45 近くの人の検出不可：ローカルネットワークやBluetoothが使えないとき
struct NearbyView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @State private var found: [(uid: String, name: String)] = []
    @State private var failed = false
    @State private var ping = false

    var body: some View {
        Group {
            if failed { deniedView } else { searchView }
        }
        .onAppear(perform: begin)
        .onDisappear {
            app.nearby.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private var searchView: some View {
        PageScreen(title: "近くの人と", scroll: false) {
            VStack(spacing: 0) {
                H2(found.isEmpty ? "近くの人を探しています" : "すれ違いました").multilineTextAlignment(.center)
                radar.padding(.vertical, 40)
                Text(found.isEmpty ? "Wi-Fi と Bluetooth" : found.map(\.name).joined(separator: "、"))
                    .font(.h3).multilineTextAlignment(.center)
                Hint("同じ画面を開いている人とすれ違います。自動で友達になることはありません。")
                    .multilineTextAlignment(.center).padding(.top, 8)
            }
            .frame(maxWidth: .infinity)
        } bottom: {
            if found.isEmpty { Btn("やめる") { dismiss() } } else { Btn("ホームへ") { nav.home() } }
        }
    }

    /// .radar：同心円＋広がる光。真ん中に自分（77）、見つかった人は右上に（59）
    private var radar: some View {
        let d = min(310, UIScreen.main.bounds.width * 0.8)
        return ZStack {
            ForEach(1..<4) { i in
                Circle().stroke(Color.white.opacity(0.16), lineWidth: 1).frame(width: d * CGFloat(i) / 3.4, height: d * CGFloat(i) / 3.4)
            }
            Circle().stroke(Color.white.opacity(0.16), lineWidth: 1).frame(width: d, height: d)
            Circle()
                .fill(RadialGradient(colors: [Color(hex: 0x9FFFC3, alpha: 0.16), .clear], center: .center, startRadius: 0, endRadius: d / 2))
                .frame(width: d, height: d)
                .scaleEffect(reduceMotion ? 1 : (ping ? 1.3 : 0.1)).opacity(!reduceMotion && ping ? 0 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 2).repeatForever(autoreverses: false), value: ping)
            Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 77)
            ForEach(Array(found.prefix(4).enumerated()), id: \.element.uid) { i, f in
                FoundFace(uid: f.uid, name: f.name, offset: Self.spot(i, d))
            }
        }
        .frame(width: d, height: d)
        .frame(maxWidth: .infinity)
    }

    static func spot(_ i: Int, _ d: CGFloat) -> CGSize {
        let xs: [CGFloat] = [0.28, -0.3, 0.3, -0.26]
        let ys: [CGFloat] = [-0.32, -0.22, 0.24, 0.3]
        return CGSize(width: d * xs[i], height: d * ys[i])
    }

    private var deniedView: some View {
        PageScreen(title: "許可が必要です", scroll: false) {
            Spacer(minLength: 0)
            Art(icon: "lock")
            H2("近くの人が見つかりません")
            Hint("設定でローカルネットワークとBluetoothを許可してください。")
            Spacer(minLength: 0)
        } bottom: {
            Btn("設定を開く") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
            Btn("閉じる", kind: .bare) { dismiss() }
        }
    }

    private func begin() {
        ping = true
        if CBManager.authorization == .denied || CBManager.authorization == .restricted { failed = true; return }
        UIApplication.shared.isIdleTimerDisabled = true
        app.nearby.onFound = { uid, name, secs in
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.easeOut(duration: 0.36)) { found.append((uid, name)) }
            app.metNearby(uid: uid, name: name, seconds: secs)
        }
        app.nearby.onFail = { withAnimation { failed = true } }
        app.nearby.start(uid: app.uid, name: app.name)
    }
}

/// 見つかった人（右上から順に置く）
struct FoundFace: View {
    let uid: String
    let name: String
    let offset: CGSize
    var body: some View {
        Avatar(uid: uid, name: name, size: 59)
            .overlay(Circle().stroke(Color.black, lineWidth: 3))
            .offset(offset)
            .transition(AnyTransition.scale(scale: 0.85).combined(with: .opacity))
    }
}

/// 05 お知らせ：今日／昨日に分けて、申請・お互いのいいね・コメントなど
struct NoticesView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.scenePhase) private var phase
    @State private var blocking: Notice?

    var body: some View {
        let today = app.notices.filter { Day.cal.isDateInToday(Date(timeIntervalSince1970: $0.t)) }
        let older = app.notices.filter { !Day.cal.isDateInToday(Date(timeIntervalSince1970: $0.t)) }
        PageScreen(title: "お知らせ") {
            if app.notices.isEmpty {
                Hint("まだお知らせはありません。")
            }
            if !today.isEmpty { section("今日", today) }
            if !older.isEmpty { section("それより前", older) }
            Block {
                ItemRow(icon:"bell",title:"通知設定") { nav.push(.alerts) }
            }
        }
        .refreshable { await app.refreshAll() }
        .overlay(alignment:.topTrailing) {
            Button("設定") { nav.push(.alerts) }.font(.subheadline)
                .frame(minWidth:54,minHeight:52).padding(.trailing,9)
                .accessibilityLabel("通知設定")
        }
        .onAppear { markRead() }
        .onChange(of: phase) { _,_ in markRead() }
        .onChange(of: app.notices) { _,_ in markRead() }
        .sheet(item: $blocking) { n in
            SheetBox(title: "ブロックしますか？") {
                Hint("この人と今後すれ違わなくなります。相手には通知されません。")
                Btn("ブロックする", kind: .sheetMinorRed) { if let o = n.other { app.block(o) }; blocking = nil; toast("ブロックしました") }.padding(.top, 10)
            }
            .fitSheet()
        }
    }

    private func markRead() {
        guard phase == .active, nav.path.last == .notices else { return }
        if let latest = app.notices.map(\.t).max() {
            app.noticesSeenAt = max(app.noticesSeenAt,latest)
        }
    }

    private func section(_ title: String, _ list: [Notice]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            BlockTitle(title)
            Block {
                ForEach(list) { n in row(n) }
            }
            .padding(.bottom, 14)
        }
    }

    @ViewBuilder private func row(_ n: Notice) -> some View {
        let name = n.name ?? "すれ違った人"
        switch n.kind {
        case "event_news":
            ItemRow(icon:"bell",title:name,sub:"主催者からのお知らせ") {
                if let id = n.post { nav.push(.event(id)) }
            }
        case "event_cancel":
            Label(name + " は中止になりました",systemImage:"calendar.badge.minus")
                .font(.subheadline).padding(14)
        case "follow","friend_ok":
            Button { nav.push(n.kind == "follow" ? .connections(0) : .friends) } label: {
                PersonRow(uid:n.other ?? "",name:name,iconv:n.iconv ?? 0,sub:sub(n)) { Icon(name:"right",size:16) }
            }.buttonStyle(PressStyle())
        case "friend_req":
            PersonRow(uid: n.other ?? "", name: name, iconv: n.iconv ?? 0, sub: "友達申請が届きました") {
                Button("見る") { nav.push(.friends) }.font(.system(size: 14, weight: .semibold)).frame(minWidth: 44, minHeight: 44)
            }
        case "often":
            PersonRow(uid: n.other ?? "", name: name, iconv: n.iconv ?? 0, sub: "よくすれ違います") {
                IconButton(name: "dots", label: "メニュー") { blocking = n }
            }
        case "comment", "like", "react":
            Button { if let p = n.post { nav.push(.activity(p)) } } label: {
                PersonRow(uid: n.other ?? "", name: name, iconv: n.iconv ?? 0, sub: sub(n)) { Icon(name: "right", size: 16).frame(width: 44, height: 44) }
            }
            .buttonStyle(PressStyle())
        default:
            PersonRow(uid: n.other ?? "", name: name, iconv: n.iconv ?? 0, sub: sub(n)) { EmptyView() }
        }
    }

    private func sub(_ n: Notice) -> String {
        switch n.kind {
        case "like": return "あなたの写真にいいねしました"
        case "react": return "\(n.text ?? "")でリアクションしました"
        case "comment": return "あなたの写真にコメントしました"
        case "follow": return "フォローされました"
        case "friend_ok": return "友達になりました"
        default: return "お知らせ"
        }
    }
}
