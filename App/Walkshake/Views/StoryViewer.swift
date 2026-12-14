import SwiftUI
import UIKit

/// 03 ストーリー：角丸20の写真・上に進み具合・アイコンと名前と時間・「1 / 6」・閉じる。
/// 左32%で前、右で次、長押しで止まる。下は友達なら「コメントする」、いいね・リアクション・…。自分のは削除
struct StoryViewer: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let start: StoryStart

    enum Page: Equatable { case person(String), ad }
    @State private var pages: [Page] = []
    @State private var ready = false
    @State private var page = 0
    @State private var item = 0
    @State private var progress: Double = 0
    @State private var held = false
    @State private var sheetOpen = false
    @State private var menu = false
    @State private var react = false
    @State private var comment = false
    @State private var deleting = false
    @State private var burst = false

    private let perItem: Double = 5
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    /// 見られるストーリーがある人だけ・友達を先に（ホームのストーリー欄と同じ順）
    private var order: [Person] { (app.home?.people ?? []).filter(\.hasStory).sorted { ($0.friend ? 1 : 0) > ($1.friend ? 1 : 0) } }

    var body: some View {
        VStack(spacing: 0) {
            if start.own {
                if (app.me?.stories ?? []).isEmpty { Color.black.onAppear { dismiss() } } else { ownPage }
            } else if ready && pages.isEmpty {
                Color.black.onAppear { dismiss() }
            } else if pages.indices.contains(page) {
                switch pages[page] {
                case .ad: adPage
                case .person(let uid):
                    if let p = order.first(where: { $0.uid == uid }), !items(p).isEmpty { personPage(p) }
                    else { Color.black.onAppear { skipGone() } }   // 消された・期限が切れたストーリーは飛ばす
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(.white)
        .swipeBack()
        .onAppear(perform: setup)
        .onChange(of: app.home?.people.map(\.uid) ?? []) { _, _ in clampItem() }
        .onReceive(timer) { _ in
            guard !held, !reduceMotion, !menu, !react, !comment, !deleting else { return }
            progress += 0.05 / perItem
            if progress >= 1 { next() }
        }
    }

    private func setup() {
        guard !start.own else { return }
        let list = order
        let from = list.firstIndex { $0.uid == start.uid } ?? 0
        var out: [Page] = []
        for (n, p) in list[from...].enumerated() {
            // 5人ごとに広告（4人以下の日・最初の1人の前・再会の直後には出さない）
            if n > 0 && n % 5 == 0 && list.count > 4 && list[from + n - 1].times < 2 { out.append(.ad) }
            out.append(.person(p.uid))
        }
        pages = out
        ready = true
        markSeen()
    }

    // MARK: - 1人分

    /// その人のストーリーだけ（今日の1枚で代わりにしない）
    private func items(_ p: Person) -> [Post] { p.visibleStories }

    private func personPage(_ p: Person) -> some View {
        let list = items(p)
        let cur: Post? = list.indices.contains(item) ? list[item] : nil
        let n = (order.firstIndex { $0.uid == p.uid } ?? 0) + 1
        return VStack(spacing: 0) {
            storyBox(count: max(1, list.count), image: {
                if let c = cur { PostImage(id: c.id, aspect: nil) } else { Color(hex: 0x111111) }
            }, header: {
                Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 36)
                Text(p.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                if let c = cur { Text(c.date.ago).font(.system(size: 13)).foregroundColor(Color(hex: 0xEEEEEE)) }
                Spacer(minLength: 0)
                Text("\(n) / \(order.count)").font(.system(size: 15, weight: .semibold))
            }, overlay: {
                if let c = cur, let poll = c.poll { pollCard(c, poll) }
            })
            .overlay { Burst(on: $burst) }

            HStack(spacing: 0) {
                if p.friend, let c = cur {
                    Btn(kind: .outline, action: { comment = true }) { Text("コメントする") }.frame(width: 205)
                    Spacer(minLength: 0)
                    likeButton(c); reactButton(c)
                    IconButton(name: "dots", label: "その他") { menu = true }
                        .sheet(isPresented: $comment) { CommentSheet(post: c) }
                } else if let c = cur {
                    Small("すれ違った人")
                    Spacer(minLength: 0)
                    likeButton(c); reactButton(c)
                    IconButton(name: "dots", label: "その他") { menu = true }
                } else {
                    Spacer()
                    IconButton(name: "dots", label: "その他") { menu = true }
                }
            }
            .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 12)
            .sheet(isPresented: $menu) { PostMenuSheet(uid: p.uid, name: p.name, postID: cur?.id) { dismiss() } }
            .sheet(isPresented: $react) { if let c = cur { ReactionSheet(current: c.reaction) { e in app.react(c, e); haptic() } } }
        }
    }

    // MARK: - 自分のストーリー（自分タブから）

    private var ownPage: some View {
        let list = app.me?.stories ?? []
        let cur = list.indices.contains(item) ? list[item] : nil
        return VStack(spacing: 0) {
            storyBox(count: max(1, list.count), image: {
                if let c = cur { PostImage(id: c.id, aspect: nil) } else { Color(hex: 0x111111) }
            }, header: {
                Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 36)
                Text("あなた").font(.system(size: 15, weight: .bold))
                if let c = cur { Text(Date(timeIntervalSince1970: c.created).ago).font(.system(size: 13)).foregroundColor(Color(hex: 0xEEEEEE)) }
                Spacer(minLength: 0)
            }, overlay: {
                if let c = cur, let poll = c.poll {
                    VStack(spacing: 6) {
                        ForEach([poll.a, poll.b], id: \.self) { s in
                            Text(s).font(.system(size: 16, weight: .semibold)).foregroundColor(Color(hex: 0x161616))
                                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).padding(.horizontal, 16)
                                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.pollOption))
                        }
                    }
                    .padding(12).background(RoundedRectangle(cornerRadius: 18).fill(Color.white))
                    .frame(maxWidth: .infinity).padding(.horizontal, 44)
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 80)
                    .allowsHitTesting(false)
                }
            })
            HStack {
                Btn("ストーリーを削除", kind: .minor) { deleting = true }
            }
            .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 12)
        }
        .sheet(isPresented: $deleting) {
            SheetBox(title: "ストーリーを削除しますか？") {
                Btn("削除する", kind: .sheetMinorRed) {
                    if let c = cur { app.deletePost(c.id) }
                    deleting = false; dismiss()
                }
                .padding(.top, 10)
            }
            .fitSheet()
        }
    }

    // MARK: - 共通の枠（.story）

    private func storyBox<I: View, H: View, O: View>(count: Int, @ViewBuilder image: () -> I, @ViewBuilder header: () -> H, @ViewBuilder overlay: () -> O) -> some View {
        ZStack(alignment: .top) {
            image()
            LinearGradient(stops: [.init(color: .black.opacity(0.67), location: 0), .init(color: .clear, location: 0.28), .init(color: .clear, location: 0.66), .init(color: .black.opacity(0.6), location: 1)], startPoint: .top, endPoint: .bottom)
                .allowsHitTesting(false)
            // 左32%で前へ・右で次へ・長押しで一時停止・ダブルタップでいいね
            HStack(spacing: 0) {
                Color.clear.contentShape(Rectangle()).frame(width: UIScreen.main.bounds.width * 0.32).onTapGesture { prev() }
                Color.clear.contentShape(Rectangle())
                    .onTapGesture(count: 2) { doubleLike() }
                    .onTapGesture { next() }
            }
            .padding(.top, 80)
            .onLongPressGesture(minimumDuration: 0.3, maximumDistance: 40, pressing: { held = $0 }, perform: {})
            VStack(spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(0..<count, id: \.self) { i in
                        GeometryReader { g in
                            Capsule().fill(Color.white.opacity(0.33))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(Color.white).frame(width: g.size.width * (i < item ? 1 : (i == item ? (reduceMotion ? 1 : progress) : 0)))
                                }
                        }
                        .frame(height: 3)
                    }
                }
                .padding(.horizontal, 12).padding(.top, 10)
                HStack(spacing: 8) {
                    header()
                    IconButton(name: "close", label: "閉じる", tint: .white) { dismiss() }
                }
                .padding(.horizontal, 13).padding(.top, 5)
                Spacer(minLength: 0)
            }
            overlay()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(hex: 0x111111))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    /// .poll：白い角丸18の枠・左12%・下13%・幅76%
    private func pollCard(_ c: Post, _ poll: Poll) -> some View {
        GeometryReader { g in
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
            .frame(width: g.size.width * 0.76)
            .position(x: g.size.width / 2, y: g.size.height * 0.87 - 60)
            .animation(.easeOut(duration: 0.3), value: c.pollPct)
        }
    }

    private func likeButton(_ c: Post) -> some View {
        IconButton(name: c.liked ? "heart.fill" : "heart", size: 25, label: c.liked ? "いいねを外す" : "いいね", tint: c.liked ? Theme.red : .white) {
            app.setLike(c, !c.liked); haptic()
        }
    }

    private func reactButton(_ c: Post) -> some View {
        Button { react = true } label: {
            Group { if let r = c.reaction { Text(r).font(.system(size: 22)) } else { Icon(name: "reaction", size: 24) } }
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("リアクション")
    }

    private var adPage: some View {
        VStack(spacing: 0) {
            HStack { Spacer(); IconButton(name: "close", label: "閉じる") { dismiss() } }.padding(.horizontal, 9)
            Spacer()
            AdCard()
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture { next() }
    }

    // MARK: - 動き

    private func currentCount() -> Int {
        if start.own { return max(1, app.me?.stories.count ?? 0) }
        guard pages.indices.contains(page), case .person(let uid) = pages[page], let p = order.first(where: { $0.uid == uid }) else { return 1 }
        return max(1, items(p).count)
    }

    /// 見ている人のストーリーが消えたり減ったりしたとき
    private func clampItem() {
        guard !start.own, pages.indices.contains(page), case .person(let uid) = pages[page] else { return }
        guard let p = order.first(where: { $0.uid == uid }) else { skipGone(); return }
        let n = items(p).count
        if n == 0 { skipGone() } else if item >= n { item = n - 1 }
    }

    private func skipGone() {
        progress = 0
        if page + 1 < pages.count { page += 1; item = 0; markSeen() } else { dismiss() }
    }

    private func next() {
        progress = 0
        if item + 1 < currentCount() { withAnimation(.easeOut(duration: 0.15)) { item += 1 }; markSeen(); return }
        if !start.own && page + 1 < pages.count { withAnimation(.easeOut(duration: 0.2)) { page += 1; item = 0 }; markSeen() } else { dismiss() }
    }

    private func prev() {
        progress = 0
        if item > 0 { withAnimation(.easeOut(duration: 0.15)) { item -= 1 }; return }
        if !start.own && page > 0 { withAnimation(.easeOut(duration: 0.2)) { page -= 1; item = 0 } } else { dismiss() }
    }

    private func doubleLike() {
        guard !start.own, pages.indices.contains(page), case .person(let uid) = pages[page], let p = order.first(where: { $0.uid == uid }) else { return }
        let list = items(p)
        guard list.indices.contains(item) else { return }
        if !list[item].liked { app.setLike(list[item], true) }
        haptic(.medium); burst = true
    }

    private func markSeen() {
        guard !start.own, pages.indices.contains(page), case .person(let uid) = pages[page], let p = order.first(where: { $0.uid == uid }) else { return }
        let list = items(p)
        if list.indices.contains(item), list[item].kind == "story" { app.seenStories.insert(list[item].id) }
    }
}
