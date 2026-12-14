import SwiftUI
import UIKit

/// すれ違いを見る：横並びを押した人から1人ずつ。その人の写真だけ（ストーリーがなければ今日の1枚）。
/// バーはその人の分だけ、「1 / 33」で何人目か。タップで次・前、長押しで止まる。5人ごとに広告
struct StoryViewer: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let people: [Person]
    let start: Int

    enum Page: Equatable { case person(Int), ad }
    @State private var pages: [Page] = []
    @State private var page = 0
    @State private var photo = 0
    @State private var progress: Double = 0
    @State private var paused = false
    @State private var showReact = false
    @State private var commenting = false
    @State private var comment = ""
    @State private var commentNote: String?
    @State private var burst = false
    @FocusState private var commentFocus: Bool

    private let perPhoto: Double = 5
    private let timer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if pages.indices.contains(page) {
                switch pages[page] {
                case .ad: adPage
                case .person(let i): personPage(live(people[i]))
                }
            }
        }
        .foregroundColor(.white)
        .onAppear {
            var out: [Page] = []
            var shown = 0
            for i in start..<people.count {
                // 5人ごとに広告（最初の1人の前と、再会の直後には出さない。4人以下の日は出さない）
                if shown > 0 && shown % 5 == 0 && people.count > 4 && people[i - 1].times < 2 { out.append(.ad) }
                out.append(.person(i)); shown += 1
            }
            pages = out
            markSeen()
        }
        .onReceive(timer) { _ in
            guard !paused, !reduceMotion, !commentFocus, !showReact else { return }
            progress += 0.05 / perPhoto
            if progress >= 1 { next() }
        }
        .statusBarHidden()
    }

    // MARK: - 1人分

    /// ♡などを押したあとも最新の状態で出す
    private func live(_ p: Person) -> Person { app.home?.people.first { $0.uid == p.uid } ?? p }

    /// ストーリーだけを出す（今日の1枚は下の投稿の所だけ。ストーリーがない人はカードだけ）
    private func items(_ p: Person) -> [Post] { p.stories.filter { $0.kind == "story" } }

    @ViewBuilder
    private func personPage(_ p: Person) -> some View {
        let list = items(p)
        let cur: Post? = list.indices.contains(photo) ? list[photo] : nil
        VStack(spacing: 0) {
            // バー（その人の分だけ）
            HStack(spacing: 4) {
                ForEach(0..<max(1, list.count), id: \.self) { i in
                    GeometryReader { g in
                        Capsule().fill(Color.white.opacity(0.3))
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color.white).frame(width: g.size.width * (i < photo ? 1 : (i == photo ? progress : 0)))
                            }
                    }
                    .frame(height: 3)
                }
            }
            .padding(.horizontal, 10).padding(.top, 8)

            HStack(spacing: 10) {
                Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 34, friend: p.friend)
                Text(p.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                TimesChip(times: p.times)
                if let c = cur { Text(c.date.ago).font(.system(size: 13)).foregroundColor(.white.opacity(0.7)) }
                Spacer()
                Text("\(personNumber) / \(people.count - start)").font(.system(size: 12, weight: .bold)).foregroundColor(.white.opacity(0.7))
                PostMenu(uid: p.uid, name: p.name, postID: cur?.id) { dismiss() }
                Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44) }
                    .accessibilityLabel("閉じる")
            }
            .padding(.leading, 12).padding(.top, 6)

            Spacer(minLength: 0)
            ZStack(alignment: .bottom) {
                if let c = cur {
                    PostImage(id: c.id, corner: 14, aspect: c.kind == "story" ? 9.0 / 16.0 : 4.0 / 5.0)
                        .overlay {
                            Image(systemName: "heart.fill").font(.system(size: 96)).foregroundColor(.white)
                                .shadow(radius: 12).scaleEffect(burst ? 1 : 0.4).opacity(burst ? 0.95 : 0)
                        }
                } else {
                    VStack(spacing: 14) {
                        Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 120, friend: p.friend)
                        Text(p.name).font(.system(size: 22, weight: .semibold))
                        TimesChip(times: p.times)
                    }
                    .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                }
                // 左右タップで前・次、長押しで止める、ダブルタップで♡
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).onTapGesture { prev() }
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture(count: 2) { if let c = cur { like(c) } }
                        .onTapGesture { next() }
                }
                .onLongPressGesture(minimumDuration: 0.25, maximumDistance: 30, pressing: { paused = $0 }, perform: {})
                // 投票は写真の上に重ねる（インスタと同じ）
                if let c = cur, let poll = c.poll { pollView(c, poll).padding(.bottom, 24) }
            }
            .padding(.horizontal, 6)
            Spacer(minLength: 0)

            if let c = cur { actions(c, p) }
        }
        .sheet(isPresented: $showReact) {
            if let c = cur {
                ReactionBar(current: c.reaction) { e in app.react(c, e); showReact = false; haptic() }
                    .presentationDetents([.height(110)]).presentationBackground(Theme.bg)
            }
        }
    }

    private var personNumber: Int {
        guard pages.indices.contains(page), case .person(let i) = pages[page] else { return 0 }
        return i - start + 1
    }

    private func pollView(_ c: Post, _ poll: Poll) -> some View {
        HStack(spacing: 10) {
            ForEach(0..<2, id: \.self) { k in
                let label = k == 0 ? poll.a : poll.b
                Button {
                    guard c.vote < 0 else { return }
                    Task { await app.vote(c, k) }
                    haptic()
                } label: {
                    ZStack(alignment: .leading) {
                        if let pct = c.pollPct {
                            GeometryReader { g in Rectangle().fill(Color.white.opacity(c.vote == k ? 0.35 : 0.18)).frame(width: g.size.width * CGFloat(pct[k]) / 100) }
                        }
                        HStack {
                            Text(label).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                            Spacer()
                            if let pct = c.pollPct { Text("\(pct[k])%").font(.system(size: 15, weight: .semibold)) }
                        }
                        .padding(.horizontal, 14)
                    }
                    .frame(height: 48).background(Color.black.opacity(0.55)).clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(c.vote >= 0)
            }
        }
        .padding(.horizontal, 16)
    }

    private func actions(_ c: Post, _ p: Person) -> some View {
        VStack(spacing: 6) {
            if let n = commentNote { Text(n).font(.system(size: 13, weight: .bold)).foregroundColor(n == "送った" ? .white : Theme.heart) }
            HStack(spacing: 8) {
                if c.canComment {
                    // 友達だけ：コメント欄（上げた本人にだけ届く）
                    TextField("", text: $comment, prompt: Text("\(p.name)にコメント").foregroundColor(.white.opacity(0.5)))
                        .focused($commentFocus).submitLabel(.send).onSubmit { send(c) }
                        .padding(.horizontal, 16).frame(height: 46)
                        .overlay(Capsule().stroke(Color.white.opacity(0.4), lineWidth: 1))
                } else {
                    Spacer()
                }
                Button { like(c) } label: {
                    Image(systemName: c.liked ? "heart.fill" : "heart").font(.system(size: 26, weight: .semibold))
                        .foregroundColor(c.liked ? Theme.heart : .white).frame(width: 46, height: 46)
                }
                .accessibilityLabel("\(p.name)の投稿にいいね")
                Button { showReact = true } label: {
                    Group {
                        if let r = c.reaction { Text(r).font(.system(size: 26)) }
                        else { Image(systemName: "face.smiling").font(.system(size: 26, weight: .semibold)) }
                    }
                    .frame(width: 46, height: 46)
                }
                .accessibilityLabel("\(p.name)の投稿にリアクション")
            }
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
    }

    private var adPage: some View {
        VStack {
            HStack { Spacer(); Button { dismiss() } label: { Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).frame(width: 44, height: 44) } }
            Spacer()
            AdCard(tall: true)
            Spacer()
        }
        .contentShape(Rectangle())
        .onTapGesture { next() }
    }

    // MARK: - 動き

    private func like(_ c: Post) {
        if !c.liked { app.setLike(c, true) } else { app.setLike(c, false) }
        haptic(.medium)
        if !c.liked {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { burst = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { withAnimation { burst = false } }
        }
    }

    private func send(_ c: Post) {
        let t = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        Task {
            if let e = await app.comment(c, t) { commentNote = e } else { commentNote = "送った"; comment = "" }
            commentFocus = false
        }
    }

    private func currentCount() -> Int {
        guard pages.indices.contains(page), case .person(let i) = pages[page] else { return 1 }
        return max(1, items(live(people[i])).count)
    }

    private func next() {
        progress = 0
        if photo + 1 < currentCount() { photo += 1; markSeen(); return }
        if page + 1 < pages.count { page += 1; photo = 0; commentNote = nil; markSeen() } else { dismiss() }
    }

    private func prev() {
        progress = 0
        if photo > 0 { photo -= 1; return }
        if page > 0 { page -= 1; photo = 0; commentNote = nil }
    }

    private func markSeen() {
        guard pages.indices.contains(page), case .person(let i) = pages[page] else { return }
        let p = people[i]
        let list = items(p)
        if list.indices.contains(photo), p.stories.contains(where: { $0.id == list[photo].id }) { app.seenStories.insert(list[photo].id) }
        if p.stories.isEmpty { app.seenStories.insert("p:" + p.uid + Day.today()) }
    }
}
