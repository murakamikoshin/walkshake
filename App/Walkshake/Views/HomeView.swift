import SwiftUI
import CoreLocation

/// 01 ホーム／06 翌朝／40 最初のすれ違いの前／41 オフライン
/// すれ違いも投稿もない日は自分の写真、それ以外はストーリー欄とフィード。
struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    private var feed: [Post] { (app.home?.feed ?? []).filter { $0.kind == "today" } }
    /// 今日すれ違った人（投稿の有無に関係なく全員・重複なし）
    private var met: [Person] { app.home?.people ?? [] }
    /// ストーリー欄：見られるストーリーがある人だけ（友達が先）
    private var storyPeople: [Person] { met.filter(\.hasStory).sorted { ($0.friend ? 1 : 0) > ($1.friend ? 1 : 0) } }

    var body: some View {
        TimelineView(.everyMinute) { context in
            content(at: context.date)
                .onChange(of: Day.today(context.date)) { _, _ in
                    Task { await app.refreshAll() }
                }
        }
    }

    private func content(at date: Date) -> some View {
        ZStack(alignment: .bottom) {
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    LocationNotice()
                    if let home = app.home, home.showsJournal {
                        JournalView(journal: HomeJournal(date: date, me: app.me))
                    } else if app.home == nil {
                        if app.offline {
                            Nothing(icon: "swap", title: "接続できません", hint: "通信環境を確認してください。") {
                                Btn("再読み込み") { Task { await app.refreshAll() } }
                            }
                        } else {
                            ProgressView().tint(Theme.text).frame(maxWidth: .infinity, minHeight: 240)
                        }
                    } else {
                        Tray(people: storyPeople)
                        if !met.isEmpty { TodayCount(count: met.count) }
                        if feed.isEmpty {
                            // すれ違いはあるが、今日の1枚がまだ誰からも届いていない
                            Nothing(icon: "near", title: "\(met.count)人とすれ違いました", hint: "今日の1枚が投稿されると、ここに並びます。") {
                                Btn("すれ違った人を見る", kind: .minor) { nav.select(.encounters) }
                                if app.me?.currentPost(at: date) == nil { Btn("今日の1枚を撮る") { nav.take(app) } }
                            }
                        } else {
                            ForEach(Array(feed.enumerated()), id: \.element.id) { k, p in
                                PostCard(post: p)
                                if k == 4 && feed.count > 5 { AdCard() }
                            }
                            Color.clear.frame(height: 24)
                        }
                    }
                }
            }
            .refreshable { await app.refreshAll() }

            // .overlaycam：未投稿で、写真が並んでいるときだけ
            if app.me?.currentPost(at: date) == nil && !feed.isEmpty {
                Button { nav.take(app) } label: {
                    Icon(name: "camera", size: 27).foregroundColor(Color(hex: 0x121212))
                        .frame(width: 60, height: 60).background(Circle().fill(Color.white))
                        .shadow(color: .black.opacity(0.4), radius: 10, y: 5)
                }
                .buttonStyle(PressStyle())
                .padding(.bottom, 17)
                .accessibilityLabel("今日の1枚を撮る")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: app.me?.currentPost(at: date) == nil)
    }
}

/// 位置情報がオフのときの帯（.notice）
struct LocationNotice: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        if !app.paused, let t = text {
            HStack(spacing: 10) {
                Text(t).font(.system(size: 13))
                Spacer()
                Button("設定を確認") { nav.push(.permission) }.font(.system(size: 13, weight: .semibold)).frame(minHeight: 36)
            }
            .padding(.horizontal, 17).padding(.vertical, 12)
            .background(Theme.notice)
            .foregroundColor(Theme.text)
        }
    }
    private var text: String? {
        switch app.locationStatus {
        case .denied, .restricted: return "位置情報がオフです。"
        case .authorizedWhenInUse: return "位置情報が「使用中のみ」です。"
        default: return nil
        }
    }
}

/// .rail：あなた（＋）・近くの人と・すれ違った人（友達は緑の枠、見た人は暗い枠）
struct Tray: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    let people: [Person]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                Button { nav.take(app, story: true) } label: {
                    item(label: "あなた") {
                        Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 62)
                            .frame(width: 66, height: 66)
                            .overlay(alignment: .bottomTrailing) {
                                Text("+").font(.system(size: 18, weight: .bold)).foregroundColor(Color(hex: 0x101011))
                                    .frame(width: 20, height: 20).background(Circle().fill(Color.white))
                                    .overlay(Circle().stroke(Color.black, lineWidth: 3))
                                    .offset(x: 1, y: 1)
                            }
                    }
                }
                .accessibilityLabel("ストーリーを撮る")
                Button { nav.push(.near) } label: {
                    item(label: "近くの人と") {
                        RoundedRectangle(cornerRadius: 66 * 0.3, style: .continuous).fill(Theme.well).frame(width: 66, height: 66)
                            .overlay(Icon(name: "near", size: 27))
                    }
                }
                .accessibilityLabel("近くの人と")
                ForEach(people) { p in
                    let seen = isSeen(p)
                    Button { nav.story = StoryStart(uid: p.uid) } label: {
                        item(label: p.name) {
                            Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 56)
                                .frame(width: 66, height: 66)
                                .overlay(RoundedRectangle(cornerRadius: 66 * 0.3, style: .continuous)
                                    .strokeBorder(seen ? Theme.ringRead : (p.friend ? Theme.acc : Theme.text), lineWidth: 2))
                        }
                    }
                    .accessibilityLabel("\(p.name)\(p.friend ? "、友達" : "")のストーリー\(seen ? "、見た" : "")")
                }
            }
            .buttonStyle(PressStyle())
            .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 14)
        }
    }

    private func isSeen(_ p: Person) -> Bool {
        p.stories.isEmpty ? app.seenStories.contains("p:" + p.uid + Day.today()) : p.stories.allSatisfy { app.seenStories.contains($0.id) }
    }

    private func item<C: View>(label: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 6) {
            c()
            Text(label).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.tail)
        }
        .frame(width: 66)
        .foregroundColor(Theme.text)
    }
}

/// .nothing：真ん中にアイコン42・見出し・説明・ボタン
struct Nothing<Buttons: View>: View {
    let icon: String
    let title: String
    let hint: String
    @ViewBuilder let buttons: () -> Buttons
    var body: some View {
        VStack(spacing: 16) {
            Icon(name: icon, size: 42)
            Text(title).font(.h3)
            Hint(hint).multilineTextAlignment(.center).frame(maxWidth: 280)
            VStack(spacing: 16) { buttons() }
        }
        .frame(maxWidth: .infinity).frame(minHeight: 330)
        .padding(32)
        .foregroundColor(Theme.text)
    }
}

/// .post：上に線・アイコン36・名前と補足・…／4:5の写真（ダブルタップでいいね）／いいね・リアクション・コメント・今日だけ
struct PostCard: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    let post: Post
    @State private var burst = false
    @State private var menu = false
    @State private var react = false
    @State private var comment = false
    @State private var limit = false
    @State private var singleTap: DispatchWorkItem?

    private var sub: String {
        var t: [String] = []
        if post.friend { t.append("友達") } else if post.times >= 2 { t.append(post.times <= 3 ? "\(post.times)回目" : "4回目+") }
        t.append(post.date.ago)
        return t.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.postLine).frame(height: 1)
            HStack(spacing: 10) {
                Avatar(uid: post.uid, name: post.name, iconv: post.iconv, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(post.name).font(.system(size: 14, weight: .bold)).lineLimit(1)
                    Text(sub).font(.system(size: 12)).foregroundColor(Theme.quiet).lineLimit(1)
                }
                Spacer(minLength: 0)
                IconButton(name: "dots", label: "投稿のメニュー") { menu = true }
            }
            .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 7).frame(minHeight: 56)

            PostImage(id: post.id, aspect: 4.0 / 5.0)
                .overlay { Burst(on: $burst) }
                .onTapGesture(count: 2) {
                    singleTap?.cancel()
                    if !post.liked { app.setLike(post, true) }
                    haptic(.medium)
                    burst = true
                }
                .onTapGesture {
                    // 1回のタップは写真を大きく（ダブルタップと区別するため少し待つ）
                    let w = DispatchWorkItem { nav.photo = PhotoZoom(id: post.id) }
                    singleTap = w
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.27, execute: w)
                }
                .accessibilityLabel("\(post.name)の今日の1枚。押すと大きく表示")
                .accessibilityAddTraits(.isButton)

            HStack(spacing: 0) {
                IconButton(name: post.liked ? "heart.fill" : "heart", size: 25, label: post.liked ? "いいねを外す" : "いいね", tint: post.liked ? Theme.red : Theme.text) {
                    app.setLike(post, !post.liked); haptic()
                }
                Button { react = true } label: {
                    Group {
                        if let r = post.reaction { Text(r).font(.system(size: 22)) } else { Icon(name: "reaction", size: 24) }
                    }
                    .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("リアクション")
                if post.canComment { IconButton(name: "chat", label: "コメント") { comment = true } }
                Spacer(minLength: 0)
                Button { if !post.friend { limit = true } } label: {
                    HStack(spacing: 5) {
                        Icon(name: post.friend ? "group" : "moon", size: 15)
                        Text(post.friend ? "友達" : "今日だけ").font(.system(size: 12))
                    }
                    .foregroundColor(Theme.time).frame(minHeight: 44).padding(.trailing, 9)
                }
                .buttonStyle(PressStyle())
            }
            .padding(.horizontal, 8).padding(.vertical, 1).frame(minHeight: 49)
            .foregroundColor(Theme.text)
        }
        .padding(.bottom, 7)
        .sheet(isPresented: $menu) { PostMenuSheet(uid: post.uid, name: post.name, postID: post.id) }
        .sheet(isPresented: $react) { ReactionSheet(current: post.reaction) { e in app.react(post, e); haptic() } }
        .sheet(isPresented: $comment) { CommentSheet(post: post) }
        .sheet(isPresented: $limit) { LimitSheet() }
    }
}

/// 今日のすれ違い人数（ホーム上部）。押すと今日すれ違った人の一覧
struct TodayCount: View {
    @EnvironmentObject var nav: Nav
    let count: Int
    var body: some View {
        Button { nav.select(.encounters) } label: {
            HStack(spacing: 10) {
                Text("今日").font(.system(size: 15, weight: .bold))
                Text("\(count)人とすれ違った").font(.system(size: 13)).foregroundColor(Theme.quiet)
                Spacer(minLength: 0)
                Icon(name: "right", size: 16).foregroundColor(Theme.quiet)
            }
            .padding(.horizontal, 16).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
        .padding(.bottom, 4)
        .accessibilityLabel("今日\(count)人とすれ違った。一覧を見る")
    }
}

/// 今日すれ違った人の一覧：アイコン（ストーリーがある人は枠）・名前・すれ違った回数。時刻や場所は出さない
struct EncountersView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        let list = (app.home?.people ?? []).sorted { ($0.friend ? 1 : 0, $0.hasStory ? 1 : 0) > ($1.friend ? 1 : 0, $1.hasStory ? 1 : 0) }
        PageScreen(title: "今日すれ違った人", tabRoot: true) {
            Text("\(list.count)人").font(.h3)
            if list.isEmpty {
                Art(icon: "near")
                Hint("今日すれ違った人がここに並びます。近くに友達がいたら、二人で試せます。")
                Btn("近くの人と") { nav.push(.near) }
            } else {
                Block {
                    ForEach(list) { p in
                        Button { if p.hasStory { nav.story = StoryStart(uid: p.uid) } } label: {
                            HStack(spacing: 10) {
                                Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 38)
                                    .frame(width: 46, height: 46)
                                    .overlay(RoundedRectangle(cornerRadius: 46 * 0.3, style: .continuous)
                                        .strokeBorder(p.hasStory ? (p.friend ? Theme.acc : Theme.text) : .clear, lineWidth: 2))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).font(.subheadline.bold()).lineLimit(1)
                                    Text(sub(p)).font(.footnote).foregroundColor(Theme.quiet)
                                }
                                Spacer(minLength: 0)
                                if p.hasStory { Icon(name: "right", size: 16).foregroundColor(Theme.quiet) }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 55).contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .foregroundColor(Theme.text)
                        .allowsHitTesting(p.hasStory)
                        .accessibilityRemoveTraits(p.hasStory ? [] : .isButton)
                        .accessibilityLabel("\(p.name)、\(sub(p))\(p.hasStory ? "、ストーリーあり" : "")")
                    }
                }
            }
        }
        .refreshable { await app.refreshAll() }
    }

    private func sub(_ p: Person) -> String {
        var t: [String] = []
        if p.friend { t.append("友達") }
        t.append(p.times <= 1 ? "初めて" : (p.times <= 3 ? "\(p.times)回目" : "4回目+"))
        return t.joined(separator: " · ")
    }
}

/// フィードの写真を大きく（ピンチで拡大・下にスワイプか×で閉じる）
struct PhotoViewer: View {
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var last: CGFloat = 1
    @State private var drag: CGSize = .zero

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.opacity(1 - min(0.6, abs(drag.height) / 400)).ignoresSafeArea()
            PostImage(id: id, aspect: 4.0 / 5.0)
                .scaleEffect(scale)
                .offset(drag)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .gesture(MagnificationGesture()
                    .onChanged { v in scale = max(1, min(4, last * v)) }
                    .onEnded { _ in last = scale; if scale < 1.05 { withAnimation(.easeOut(duration: 0.2)) { scale = 1; last = 1 } } })
                .simultaneousGesture(DragGesture(coordinateSpace: .global)
                    .onChanged { v in if scale == 1 { drag = v.translation } }
                    .onEnded { v in
                        if scale == 1 && (abs(v.translation.height) > 120 || BackSwipe.matches(v)) { dismiss() }
                        else { withAnimation(.spring(response: 0.3)) { drag = .zero } }
                    })
                .onTapGesture(count: 2) { withAnimation(.easeOut(duration: 0.2)) { scale = scale > 1 ? 1 : 2.5; last = scale } }
                .accessibilityLabel("写真")
            IconButton(name: "close", label: "閉じる", tint: .white) { dismiss() }
                .background(Circle().fill(Color.black.opacity(0.44)).frame(width: 44, height: 44))
                .padding(13)
        }
        .statusBarHidden()
    }
}
