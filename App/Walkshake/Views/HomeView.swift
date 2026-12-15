import SwiftUI
import CoreLocation

struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    var body: some View {
        TimelineView(.everyMinute) { context in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    LocationNotice()
                    if let home = app.home, home.day == Day.today(context.date) {
                        let records = home.records
                        if records.isEmpty && home.people.isEmpty {
                            JournalView(journal: HomeJournal(date: context.date, me: app.me))
                        } else {
                            header(home.people)
                            if home.people.isEmpty { CityPeek().padding(.horizontal,16) }
                            if records.isEmpty {
                                Nothing(icon: "near", title: "みんなの写真を待っています",
                                        hint: "今日すれ違った人がこのあと追加する写真も、ここに届きます。") {
                                    Btn("今日の記録に写真を追加") { nav.take(app) }
                                }
                            }
                            ForEach(Array(records.enumerated()), id: \.element.id) { n, record in
                                PostCard(record: record).padding(.horizontal, 16)
                                if n == 4 && records.count > 5 { AdCard() }
                            }
                        }
                    } else if app.offline {
                        Nothing(icon: "swap", title: "接続できません", hint: "通信環境を確認してください。") {
                            Btn("再読み込み") { Task { await app.refreshAll() } }
                        }
                    } else {
                        ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 240)
                    }
                }
            }
            .refreshable { await app.refreshAll() }
        }
    }

    private func header(_ people: [Person]) -> some View {
        HStack {
            Text("今日の記録").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            Button { nav.push(.encountersList) } label: {
                HStack(spacing: 5) {
                    HStack(spacing: -7) {
                        ForEach(people.prefix(3)) { person in
                            Avatar(uid: person.uid, name: person.name, iconv: person.iconv, size: 24)
                                .clipShape(Circle()).overlay(Circle().stroke(.black, lineWidth: 1.5))
                        }
                    }
                    Text("\(people.count)人とすれ違った").font(.caption)
                    Icon(name: "right", size: 14)
                }
                .frame(minHeight: 44).foregroundStyle(Theme.quiet)
            }
            .accessibilityLabel("今日すれ違った\(people.count)人の一覧")
        }
        .padding(.horizontal, 16).frame(minHeight: 54)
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

/// いいね、投票、コメント、通報は開いている写真だけに対して行う。
struct PostCard: View {
    @EnvironmentObject var app: AppModel
    let record: DayRecord
    @State private var selection: String?
    @State private var burst = false
    @State private var menu = false
    @State private var react = false
    @State private var comment = false
    @State private var limit = false

    private var post: Post { record.photos.first { $0.id == selection } ?? record.photos[0] }
    private var sub: String {
        if post.friend { return "友達" }
        if post.times == 0 { return "フォロー中" }
        if post.times == 1 { return "初めてのすれ違い" }
        return post.times > 3 ? "4回以上のすれ違い" : "\(post.times)回目のすれ違い"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.postLine).frame(height: 1)
            HStack(spacing: 10) {
                Avatar(uid: post.uid, name: post.name, iconv: post.iconv, size: 36)
                    .padding(4)
                    .overlay(Circle()
                        .strokeBorder(app.hasNewPhotos(record) ? Theme.acc : .clear, lineWidth: 2))
                    .accessibilityLabel(app.hasNewPhotos(record) ? "写真の追加あり" : "プロフィール写真")
                VStack(alignment: .leading, spacing: 2) {
                    Text(post.name).font(.subheadline.bold()).lineLimit(1)
                    Text(sub).font(.caption).foregroundStyle(Theme.quiet)
                }
                Spacer(minLength: 0)
                if !post.friend { FollowButton(uid:post.uid) }
                IconButton(name: "dots", label: "この写真のメニュー") { menu = true }
            }
            .frame(minHeight: 65)

            RecordPager(ids: record.photos.map(\.id), selection: $selection) { id in
                guard let item = record.photos.first(where: { $0.id == id }) else { return }
                if !item.liked { app.setLike(item, true) }
                haptic(.medium)
                burst = true
            }
            .overlay { Burst(on: $burst) }
            .onChange(of: post.id, initial: true) { _, id in
                if id == record.latest.id { app.markRead(record) }
            }
            if let poll = post.poll { pollCard(post, poll).padding(.top, 10) }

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
                Button { limit = true } label: {
                    HStack(spacing: 5) {
                        Icon(name: post.friend ? "group" : "moon", size: 15)
                        Text("今日の24時まで").font(.system(size: 12))
                    }
                    .foregroundColor(Theme.time).frame(minHeight: 44).padding(.trailing, 9)
                }
                .buttonStyle(PressStyle())
            }
            .frame(minHeight: 52)
            .foregroundColor(Theme.text)
        }
        .padding(.bottom, 4)
        .sheet(isPresented: $menu) { PostMenuSheet(uid: post.uid, name: post.name, postID: post.id) }
        .sheet(isPresented: $react) { ReactionSheet(current: post.reaction) { e in app.react(post, e); haptic() } }
        .sheet(isPresented: $comment) { CommentSheet(post: post) }
        .sheet(isPresented: $limit) { LimitSheet() }
    }

    private func pollCard(_ c: Post, _ poll: Poll) -> some View {
            VStack(spacing: 6) {
                ForEach(0..<2, id: \.self) { k in
                    let label = k == 0 ? poll.a : poll.b
                    Button {
                        guard c.vote < 0 else { return }
                        haptic(); Task { await app.vote(c, k) }
                    } label: {
                        ZStack(alignment: .leading) {
                            if let pct = c.pollPct {
                                GeometryReader { b in Rectangle().fill(Theme.pollBar).frame(width: b.size.width * CGFloat(pct[k]) / 100) }
                                    .transition(.opacity)
                            }
                            HStack {
                                Text(label + (c.vote == k ? " ✓" : "")).lineLimit(1)
                                Spacer()
                                if let pct = c.pollPct { Text("\(pct[k])%") }
                            }
                            .font(.system(size: 16, weight: .semibold)).foregroundColor(Color(hex: 0x161616))
                            .padding(.horizontal, 16)
                        }
                        .frame(minHeight: 48)
                        .background(Theme.pollOption)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
            .animation(.easeOut(duration: 0.3), value: c.pollPct)
    }

}

/// 今日すれ違った人の一覧：アイコン（追加写真がある人は緑の枠）・名前・すれ違った回数。時刻や場所は出さない
struct EncountersView: View {
    var tabRoot = true
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        let list = app.home?.people ?? []
        let albums = Dictionary(uniqueKeysWithValues: (app.home?.records ?? []).map { ($0.id, $0) })
        PageScreen(title: "今日すれ違った人", tabRoot: tabRoot) {
            Text("\(list.count)人").font(.h3)
            if list.isEmpty {
                Art(icon: "near")
                Hint("今日すれ違った人がここに並びます。近くに友達がいたら、二人で試せます。")
                Btn("近くの人と") { nav.push(.near) }
            } else {
                Block {
                    ForEach(list) { p in
                        let album = albums[p.uid]
                        let available = album != nil
                        let updated = album.map { app.hasNewPhotos($0) } ?? false
                        HStack(spacing: 0) {
                        Button { if available { nav.push(.personRecord(p.uid)) } } label: {
                            HStack(spacing: 10) {
                                Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 38)
                                    .frame(width: 46, height: 46)
                                    .overlay(Circle()
                                        .strokeBorder(updated ? Theme.acc : (available ? Theme.ringRead : .clear), lineWidth: 2))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).font(.subheadline.bold()).lineLimit(1)
                                    Text(sub(p)).font(.footnote).foregroundColor(Theme.quiet)
                                }
                                Spacer(minLength: 0)
                                if let album {
                                    Text("\(album.photos.count)枚").font(.footnote)
                                        .foregroundStyle(updated ? Theme.acc : Theme.quiet)
                                    Icon(name: "right", size: 16).foregroundColor(Theme.quiet)
                                }
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 55).contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .foregroundColor(Theme.text)
                        .allowsHitTesting(available)
                        .accessibilityRemoveTraits(available ? [] : .isButton)
                        .accessibilityLabel("\(p.name)、\(sub(p))\(available ? "、今日の記録あり" : "")")
                        FollowButton(uid:p.uid).padding(.trailing,10)
                        }
                    }
                }
            }
        }
        .task { await app.loadNetwork() }
        .refreshable { await app.refreshAll(); await app.loadNetwork() }
    }

    private func sub(_ p: Person) -> String {
        var t: [String] = []
        if p.friend { t.append("友達") }
        if let artist = app.network.shared.first(where: { $0.uid == p.uid }) { t.append("共通の推し " + artist.name) }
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
            RecordImage(id: id, fit: true)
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
