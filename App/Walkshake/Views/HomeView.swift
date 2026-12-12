import SwiftUI

/// ホーム（今日のこと）
/// 上：今日すれ違った人の横並び（先頭は「近くの人と」。友達が先頭で緑の枠、まだ見てない人は白の枠、見た人は薄く）
/// 下：今日の1枚を投稿のように縦に並べる（友達は毎日、すれ違った人は今日すれ違えたときだけ）。5投稿ごとに広告
struct HomeView: View {
    @EnvironmentObject var app: AppModel
    /// 開くカメラ："today"（投稿）か "story"
    @Binding var openCamera: String?
    @State private var showNearby = false
    @State private var story: StoryStart?
    @State private var showInvite = false

    struct StoryStart: Identifiable { let id = UUID(); let index: Int }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                PermissionBanner()
                if app.me?.todayPost == nil {
                    notTaken
                }
                if !app.introDismissed {
                    HStack(alignment: .top) {
                        Text("写真はすれ違ってから24時間だけ見られる").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button { app.introDismissed = true } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)) }
                            .accessibilityLabel("閉じる")
                    }
                    .padding(14).background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 14)).padding(.horizontal, 16).padding(.top, 8)
                }
                if app.offline && app.home == nil {
                    Text("つながらない。電波のいい所で引っ張って更新").font(.system(size: 13)).foregroundColor(Theme.mute).padding(16)
                }
                tray
                Divider().overlay(Theme.s2)
                let feed = (app.home?.feed ?? []).filter { $0.kind == "today" }
                if feed.isEmpty && (app.home?.people.isEmpty ?? true) {
                    empty
                } else {
                    ForEach(Array(feed.enumerated()), id: \.element.id) { i, p in
                        PostCard(post: p)
                        if (i + 1) % 5 == 0 && i + 1 < feed.count { AdCard() }
                    }
                    Text("今日の分はここまで").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.mute)
                        .frame(maxWidth: .infinity).padding(.vertical, 36)
                }
            }
        }
        .refreshable { await app.refreshAll() }
        .fullScreenCover(isPresented: $showNearby) { NearbyView() }
        .fullScreenCover(item: $story) { s in StoryViewer(people: app.home?.people ?? [], start: s.index) }
        .sheet(isPresented: $showInvite) { FriendsView(startAdding: true) }
    }

    private var notTaken: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("今日の投稿、まだしてない").font(.system(size: 15, weight: .bold))
            }
            Spacer()
            Button { openCamera = "today" } label: {
                Text("撮る").font(.system(size: 14, weight: .heavy)).padding(.horizontal, 18).frame(height: 36)
                    .background(Theme.ink).foregroundColor(.black).clipShape(Capsule())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private var tray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                // 自分（インスタの「ストーリーズ」と同じ位置）：押すとストーリーを撮る
                Button { openCamera = "story" } label: {
                    VStack(spacing: 6) {
                        Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 64)
                            .padding(4)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "plus").font(.system(size: 12, weight: .black)).foregroundColor(.black)
                                    .frame(width: 22, height: 22).background(Circle().fill(Theme.ink))
                                    .overlay(Circle().stroke(Theme.bg, lineWidth: 3))
                            }
                        Text("ストーリー").font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(Theme.ink)
                }
                .accessibilityLabel("ストーリーを撮る")
                Button { showNearby = true } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.s1).frame(width: 64, height: 64)
                            .overlay(Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 24, weight: .semibold)))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color(white: 0.42), lineWidth: 2))
                            .padding(4)
                        Text("近くの人と").font(.system(size: 12, weight: .bold))
                    }
                    .foregroundColor(Theme.ink)
                }
                .accessibilityLabel("近くの人とすれ違う")
                ForEach(Array((app.home?.people ?? []).enumerated()), id: \.element.uid) { i, p in
                    let seen = p.stories.isEmpty ? app.seenStories.contains("p:" + p.uid + Day.today()) : p.stories.allSatisfy { app.seenStories.contains($0.id) }
                    Button { story = StoryStart(index: i) } label: {
                        VStack(spacing: 6) {
                            Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 64, friend: p.friend)
                                .opacity(seen ? 0.5 : 1)
                                .padding(4)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 23, style: .continuous)
                                        .stroke(p.friend ? Theme.acc.opacity(seen ? 0.45 : 1) : (seen ? Color(white: 0.3) : Theme.ink), lineWidth: p.friend ? 3 : (seen ? 1 : 2.5))
                                )
                                .overlay(alignment: .topTrailing) { TimesChip(times: p.times).offset(x: 6, y: -6) }
                            Text(p.name).font(.system(size: 12, weight: .bold)).lineLimit(1).frame(width: 72)
                                .foregroundColor(seen ? Theme.mute : Theme.ink)
                            if seen { Capsule().fill(Color(white: 0.3)).frame(width: 14, height: 2) }
                        }
                    }
                    .accessibilityLabel("\(p.name)\(p.friend ? "、友達" : "")、\(seen ? "見た" : "まだ見てない")")
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 10)
        }
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "figure.walk").font(.system(size: 34)).foregroundColor(Theme.mute)
            Text("まだ誰ともすれ違ってない").font(.system(size: 17, weight: .bold))
            HStack(spacing: 10) {
                Button { openCamera = "today" } label: {
                    Text("今日の投稿を撮る").font(.system(size: 14, weight: .heavy)).padding(.horizontal, 16).frame(height: 44)
                        .background(Theme.ink).foregroundColor(.black).clipShape(Capsule())
                }
                Button { showInvite = true } label: {
                    Text("友達を誘う").font(.system(size: 14, weight: .heavy)).padding(.horizontal, 16).frame(height: 44)
                        .background(Theme.s1).foregroundColor(Theme.ink).clipShape(Capsule())
                }
            }
        }
        .frame(maxWidth: .infinity).padding(.top, 60).padding(.bottom, 40)
    }
}

/// 投稿1つ（今日の1枚）。アイコン・名前・N回目・時間・…、写真（ダブルタップで♡）、♡・リアクション・コメント（友達だけ）
struct PostCard: View {
    @EnvironmentObject var app: AppModel
    let post: Post
    @State private var burst = false
    @State private var showReact = false
    @State private var commenting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Avatar(uid: post.uid, name: post.name, iconv: post.iconv, size: 36, friend: post.friend)
                    .overlay(post.friend ? RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.acc, lineWidth: 2).padding(-3) : nil)
                Text(post.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                TimesChip(times: post.times)
                Text(post.date.ago).font(.system(size: 13)).foregroundColor(Theme.mute)
                Spacer()
                PostMenu(uid: post.uid, name: post.name, postID: post.id)
            }
            .padding(.leading, 16).padding(.trailing, 4).padding(.vertical, 6)

            PostImage(id: post.id, aspect: 4.0 / 5.0)
                .overlay {
                    Image(systemName: "heart.fill").font(.system(size: 96)).foregroundColor(.white)
                        .shadow(radius: 12).scaleEffect(burst ? 1 : 0.4).opacity(burst ? 0.95 : 0)
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if !post.liked { app.setLike(post, true) }
                    haptic(.medium)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { burst = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { withAnimation(.easeOut(duration: 0.25)) { burst = false } }
                }
                .accessibilityLabel("\(post.name)の投稿")

            HStack(spacing: 4) {
                Button { app.setLike(post, !post.liked); haptic() } label: {
                    Image(systemName: post.liked ? "heart.fill" : "heart").font(.system(size: 24, weight: .semibold))
                        .foregroundColor(post.liked ? Theme.heart : Theme.ink).frame(width: 44, height: 44)
                }
                .accessibilityLabel("\(post.name)の投稿にいいね")
                Button { showReact.toggle() } label: {
                    Group {
                        if let r = post.reaction { Text(r).font(.system(size: 24)) }
                        else { Image(systemName: "face.smiling").font(.system(size: 24, weight: .semibold)) }
                    }
                    .frame(width: 44, height: 44)
                }
                .accessibilityLabel("\(post.name)の投稿にリアクション")
                if post.canComment {
                    Button { commenting = true } label: {
                        Image(systemName: "bubble.right").font(.system(size: 22, weight: .semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("\(post.name)にコメント")
                }
                Spacer()
            }
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 8)
            if showReact {
                ReactionBar(current: post.reaction) { e in app.react(post, e); showReact = false; haptic() }
                    .padding(.horizontal, 12).padding(.bottom, 6)
                    .transition(.scale(scale: 0.8, anchor: .topLeading).combined(with: .opacity))
            }
        }
        .padding(.bottom, 14)
        .animation(.spring(response: 0.3), value: showReact)
        .sheet(isPresented: $commenting) { CommentSheet(post: post).presentationDetents([.height(220)]) }
    }
}

/// 友達へのコメント（上げた本人にだけ届く）
struct CommentSheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    let post: Post
    @State private var text = ""
    @State private var error: String?
    @State private var sending = false
    @FocusState private var focus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(post.name)にコメント").font(.system(size: 16, weight: .heavy))
            Text("\(post.name)にだけ届く").font(.system(size: 12)).foregroundColor(Theme.mute)
            HStack {
                TextField("", text: $text, prompt: Text("コメント").foregroundColor(Theme.mute))
                    .focused($focus).submitLabel(.send).onSubmit(send)
                    .padding(.horizontal, 14).frame(height: 46).background(Theme.s1).clipShape(Capsule())
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 16, weight: .heavy)).frame(width: 46, height: 46)
                        .background(Theme.ink).foregroundColor(.black).clipShape(Circle())
                }
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || sending)
                .accessibilityLabel("送る")
            }
            if let e = error { Text(e).font(.system(size: 13, weight: .bold)).foregroundColor(Theme.heart) }
            Spacer()
        }
        .padding(20)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundColor(Theme.ink)
        .onAppear { focus = true }
    }

    private func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        sending = true
        Task {
            if let e = await app.comment(post, t) { error = e } else { dismiss() }
            sending = false
        }
    }
}
