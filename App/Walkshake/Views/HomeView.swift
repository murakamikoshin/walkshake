import SwiftUI
import CoreLocation

struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var filter = EncounterFilter.all

    var body: some View {
        TimelineView(.everyMinute) { context in
            let today = Day.today(context.date)
            let home = app.home.flatMap { $0.day == today ? $0 : nil }
            let records = home?.encounterRecords ?? []
            // 写真のある人だけを数える。既読になっても、見ている写真はフィードから消さない。
            let mixed = EncounterFilter.isMixed(times: records.map { $0.latest.times })
            let visible = mixed ? records.filter { filter.matches(times: $0.latest.times) } : records
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    LocationNotice()
                    if let home {
                        let journal = HomeJournal(date: context.date, me: app.me)
                        if app.offline {
                            Button { Task { await app.refreshAll() } } label: {
                                Label("オフライン · 再読み込み", systemImage: "arrow.clockwise")
                                    .font(.footnote).foregroundStyle(Theme.quiet).frame(minHeight: 44)
                            }.padding(.horizontal, 16)
                        }
                        if records.isEmpty {
                            JournalView(journal: journal, date: context.date, hasEncounters: !home.people.isEmpty)
                        } else {
                            if mixed {
                                EncounterFilterBar(selection: $filter).padding(.horizontal, 16)
                            } else {
                                HStack {
                                    Text("すれ違った人の写真").font(.headline).accessibilityAddTraits(.isHeader)
                                    Spacer()
                                    IconButton(name: "camera", label: journal.post == nil ? "写真を撮る" : "写真を追加") {
                                        nav.take(app)
                                    }
                                }.padding(.horizontal, 16)
                            }
                            ForEach(Array(visible.enumerated()), id: \.element.id) { n, record in
                                PostCard(record: record, openRecord: { nav.push(.personRecord(record.id)) })
                                    .padding(.horizontal, 16)
                                if n == 4 && visible.count > 5 { AdCard() }
                            }
                        }
                        CityPeek().padding(16)
                        JournalMemories(journal: journal)
                    } else if app.offline {
                        Nothing(icon: "swap", title: "接続できません", hint: "通信環境を確認してください。") {
                            Btn("再読み込み") { Task { await app.refreshAll() } }
                        }
                    } else {
                        ProgressView("今日の写真を読み込んでいます").tint(.white)
                            .frame(maxWidth: .infinity, minHeight: 240)
                    }
                }
            }
            .onChange(of: today) { _, _ in filter = .all }
            .onChange(of: app.uid) { _, _ in filter = .all }
            .onChange(of: mixed) { _, available in if !available { filter = .all } }
            .refreshable { await app.refreshAll() }
        }
    }
}

/// 「使用中のみ」は正常な選択。拒否・制限時だけ権限の確認を案内する。
struct LocationNotice: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        if !app.paused, app.locationStatus == .denied || app.locationStatus == .restricted {
            Button { nav.push(.permission) } label: {
                HStack(spacing: 8) {
                    Label("位置情報がオフです", systemImage: "location.slash")
                    Spacer(minLength: 0)
                    Text("設定を確認").fontWeight(.semibold)
                    Icon(name: "right", size: 13)
                }
                .font(.footnote).padding(.horizontal, 16).frame(minHeight: 44)
                .background(Theme.well).contentShape(Rectangle())
            }.buttonStyle(PressStyle())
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
    var viaConnection = false
    var openRecord: (() -> Void)? = nil
    @State private var selection: String?
    @State private var burst = false
    @State private var menu = false
    @State private var react = false
    @State private var comment = false
    @State private var limit = false

    private var post: Post { record.photos.first { $0.id == selection } ?? record.photos[0] }
    private var sub: String {
        if viaConnection || post.times == 0 { return post.friend ? "友達" : "フォロー中" }
        let encounter = post.times == 1 ? "初めてのすれ違い" : (post.times > 3 ? "再会 · 4回以上" : "再会 · \(post.times)回目")
        return post.friend ? "友達 · " + encounter : encounter
    }

    private var identity: some View {
        HStack(spacing: 10) {
            Avatar(uid: post.uid, name: post.name, iconv: post.iconv, size: 36)
                .padding(4)
                .overlay(Circle().strokeBorder(app.hasNewPhotos(record) ? Theme.acc : .clear, lineWidth: 2))
            VStack(alignment: .leading, spacing: 2) {
                Text(post.name).font(.subheadline.bold()).lineLimit(1)
                Text(sub).font(.caption).foregroundStyle(Theme.quiet)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(post.name + "、" + sub + (app.hasNewPhotos(record) ? "、写真の追加あり" : ""))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle().fill(Theme.postLine).frame(height: 0.5)
            HStack(spacing: 4) {
                if let openRecord {
                    Button(action: openRecord) { identity }
                        .buttonStyle(PressStyle()).accessibilityHint("今日の記録を開きます")
                } else { identity }
                Spacer(minLength: 0)
                if !post.friend { FollowButton(uid:post.uid) }
                IconButton(name: "dots", label: "この写真のメニュー") { menu = true }
            }
            .frame(minHeight: 60)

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
