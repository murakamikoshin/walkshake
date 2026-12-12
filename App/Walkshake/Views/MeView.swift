import SwiftUI
import UIKit

/// 自分（これまでのこと）：アイコンと数字3つ（すれ違い／都道府県／国・地域）、名前・ID・県、
/// 「プロフィールを編集」「友達 N人」、下は記録（今日の1枚・今日の人数・♡・ストーリー・30日のカレンダー）
struct MeView: View {
    @EnvironmentObject var app: AppModel
    @Binding var openCamera: String?
    @State private var editing = false
    @State private var friends = false
    @State private var zukan = false
    @State private var activity: String?
    @State private var sharing = false
    @State private var deleting: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                header
                Divider().overlay(Theme.s2).padding(.horizontal, 20)
                records
            }
            .padding(.top, 16).padding(.bottom, 40)
        }
        .refreshable { await app.refreshAll() }
        .sheet(isPresented: $editing) { ProfileEditView() }
        .sheet(isPresented: $friends) { FriendsView() }
        .sheet(isPresented: $zukan) { ZukanView() }
        .sheet(item: Binding(get: { activity.map { IDBox(id: $0) } }, set: { activity = $0?.id })) { b in ActivitySheet(postID: b.id) }
        .sheet(isPresented: $sharing) { ShareSheetView() }
        .confirmationDialog("このストーリーを消す？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("消す", role: .destructive) { if let d = deleting { app.deletePost(d) }; deleting = nil }
        }
    }

    struct IDBox: Identifiable { let id: String }

    private var header: some View {
        let m = app.me
        return VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Avatar(uid: app.uid, name: app.name, iconv: m?.profile.iconv ?? 0, size: 84)
                Spacer()
                stat(m?.total ?? 0, "すれ違い") { zukan = true }
                stat(m?.prefs.count ?? 0, "都道府県") { zukan = true }
                stat(m?.countries ?? 1, "国・地域") { zukan = true }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(app.name).font(.system(size: 22, weight: .heavy))
                HStack(spacing: 8) {
                    if let h = m?.profile.handle { Text("@\(h)").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.mute) }
                    if let p = m?.profile.pref, !p.isEmpty { Text(p).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.mute) }
                }
            }
            milestone(m?.total ?? 0)
            HStack(spacing: 8) {
                SecondaryButton(title: "プロフィールを編集") { editing = true }
                SecondaryButton(title: "友達 \(m?.friends.count ?? 0)人") { friends = true }
                    .overlay(alignment: .topTrailing) {
                        if let r = m?.requests.count, r > 0 { Circle().fill(Theme.ink).frame(width: 10, height: 10).offset(x: -10, y: 6) }
                    }
            }
        }
        .padding(.horizontal, 20)
    }

    private func stat(_ n: Int, _ label: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 4) {
                Text(n.formatted()).font(.system(size: 20, weight: .black))
                Text(label).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.mute)
            }
            .frame(minWidth: 64, minHeight: 44)
        }
        .foregroundColor(Theme.ink)
    }

    /// 次の節目（100人・500人・1,000人・5,000人…）までの細いバー
    private func milestone(_ n: Int) -> some View {
        let steps = [100, 500, 1000, 5000, 10000, 50000, 100000]
        let next = steps.first { $0 > n } ?? (n + 1)
        let prev = steps.last { $0 <= n } ?? 0
        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { g in
                Capsule().fill(Theme.s2).overlay(alignment: .leading) {
                    Capsule().fill(Theme.ink).frame(width: g.size.width * CGFloat(n - prev) / CGFloat(max(1, next - prev)))
                }
            }
            .frame(height: 4)
            Text("\(next.formatted())人まで あと\((next - n).formatted())人").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.mute)
        }
    }

    private var records: some View {
        let m = app.me
        return VStack(alignment: .leading, spacing: 20) {
            Text("記録").font(.system(size: 17, weight: .heavy)).padding(.horizontal, 20)
            // 今日の1枚
            HStack(alignment: .top, spacing: 14) {
                Group {
                    if let t = m?.todayPost {
                        Button { activity = t.id } label: { PostImage(id: t.id, corner: 16) }
                    } else {
                        Button { openCamera = "today" } label: {
                            RoundedRectangle(cornerRadius: 16).fill(Theme.s1)
                                .overlay(VStack(spacing: 6) { Image(systemName: "camera").font(.system(size: 22)); Text("今日の投稿").font(.system(size: 13, weight: .bold)) })
                        }
                        .foregroundColor(Theme.ink)
                    }
                }
                .frame(width: 130, height: 130)
                VStack(alignment: .leading, spacing: 10) {
                    Text("今日").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.mute)
                    Text("\(m?.today ?? 0)人とすれ違った").font(.system(size: 20, weight: .heavy))
                    HStack(spacing: 6) {
                        Image(systemName: "heart.fill").foregroundColor(Theme.heart)
                        Text("\(m?.likesToday ?? 0)").font(.system(size: 15, weight: .bold))
                    }
                    Button { sharing = true } label: {
                        Label("シェア", systemImage: "square.and.arrow.up").font(.system(size: 14, weight: .heavy))
                            .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(Theme.ink)).foregroundColor(.black)
                    }
                }
            }
            .padding(.horizontal, 20)

            // 自分のストーリー（あとN時間・消せる）
            if let st = m?.stories, !st.isEmpty {
                Text("ストーリー").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute).padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(st) { s in
                            VStack(alignment: .leading, spacing: 4) {
                                Button { activity = s.id } label: { PostImage(id: s.id, corner: 12).frame(width: 96, height: 96) }
                                    .contextMenu { Button(role: .destructive) { deleting = s.id } label: { Label("消す", systemImage: "trash") } }
                                HStack {
                                    Text(Date(timeIntervalSince1970: s.created).leftOf(hours: 24)).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.mute)
                                    Spacer()
                                    Button { deleting = s.id } label: { Image(systemName: "trash").font(.system(size: 12)) }
                                        .foregroundColor(Theme.mute).accessibilityLabel("ストーリーを消す")
                                }
                                .frame(width: 96)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }

            // 30日のカレンダー（今日の1枚がマスに並ぶ）
            Text("30日").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute).padding(.horizontal, 20)
            calendar(m?.calendar ?? [])
        }
    }

    private func calendar(_ days: [CalDay]) -> some View {
        let map = Dictionary(days.map { ($0.day, $0.id) }, uniquingKeysWith: { a, _ in a })
        let list = (0..<30).reversed().map { Day.today(Date().addingTimeInterval(-Double($0) * 86400)) }
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(list, id: \.self) { d in
                ZStack(alignment: .topLeading) {
                    if let id = map[d] {
                        Button { activity = id } label: { PostImage(id: id, corner: 8) }
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(Theme.s1).aspectRatio(1, contentMode: .fit)
                    }
                    Text(String(Int(d.suffix(2)) ?? 0)).font(.system(size: 12, weight: .heavy)).foregroundColor(Theme.ink)
                        .shadow(color: .black.opacity(0.8), radius: 2).padding(4)
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

/// 自分の投稿についた反応（本人にだけ見える）。♡は人数、名前はお互いに♡したときと友達だけ
struct ActivitySheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    let postID: String
    @State private var a: Activity?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PostImage(id: postID, corner: 18, aspect: 4.0 / 5.0).padding(.horizontal, 20)
                    if let a {
                        HStack(spacing: 8) {
                            Image(systemName: "heart.fill").foregroundColor(Theme.heart)
                            Text("\(a.likes)").font(.system(size: 17, weight: .heavy))
                            if !a.likers.isEmpty { Text(a.likers.joined(separator: "、")).font(.system(size: 13)).foregroundColor(Theme.mute).lineLimit(2) }
                        }
                        .padding(.horizontal, 20)
                        if let p = a.poll {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("投票 \(p.n)人").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute)
                                bar(p.a, p.pct[0]); bar(p.b, p.pct[1])
                            }
                            .padding(.horizontal, 20)
                        }
                        if !a.reactions.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("リアクション").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute)
                                ForEach(Array(a.reactions.enumerated()), id: \.offset) { _, r in
                                    HStack { Text(r.emoji).font(.system(size: 22)); Text(r.name ?? "すれ違った人").font(.system(size: 14, weight: .semibold)) }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        if !a.comments.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("コメント").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute)
                                ForEach(a.comments) { c in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.name).font(.system(size: 13, weight: .bold))
                                        Text(c.text).font(.system(size: 15))
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        if a.likes == 0 && a.reactions.isEmpty && a.comments.isEmpty && a.poll == nil {
                            Text("まだ反応はない").font(.system(size: 14)).foregroundColor(Theme.mute).padding(.horizontal, 20)
                        }
                    } else if loaded {
                        Text("読み込めなかった").foregroundColor(Theme.mute).padding(.horizontal, 20)
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Theme.bg)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
        }
        .foregroundColor(Theme.ink)
        .task {
            a = await API.get("v1/activity", ["post": postID], as: Activity.self)
            loaded = true
        }
    }

    private func bar(_ label: String, _ pct: Int) -> some View {
        ZStack(alignment: .leading) {
            GeometryReader { g in RoundedRectangle(cornerRadius: 10).fill(Theme.s2).frame(width: g.size.width * CGFloat(pct) / 100) }
            HStack { Text(label).font(.system(size: 14, weight: .bold)); Spacer(); Text("\(pct)%").font(.system(size: 14, weight: .heavy)) }.padding(.horizontal, 12)
        }
        .frame(height: 40).background(RoundedRectangle(cornerRadius: 10).fill(Theme.s1))
    }
}

/// 図鑑（自分の国）：すれ違った人の県。多い順に並べ、まだの県は最後に
struct ZukanView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                let counts = Dictionary((app.me?.prefs ?? []).map { ($0.pref, $0.n) }, uniquingKeysWith: +)
                let mine = app.me?.profile.pref ?? ""
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(counts.count) / 47").font(.system(size: 34, weight: .black)).padding(.horizontal, 20)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(prefectures, id: \.self) { p in
                            let n = counts[p] ?? 0
                            VStack(spacing: 2) {
                                Text(p).font(.system(size: 13, weight: .heavy))
                                Text(n > 0 ? "\(n)人" : "まだ").font(.system(size: 12, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity).frame(height: 54)
                            .background(RoundedRectangle(cornerRadius: 10).fill(p == mine ? Theme.ink : (n > 0 ? Theme.acc.opacity(0.85) : Theme.s1)))
                            .foregroundColor(p == mine || n > 0 ? .black : Theme.mute)
                        }
                    }
                    .padding(.horizontal, 20)
                    if !counts.isEmpty {
                        Text("多い順").font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute).padding(.horizontal, 20)
                        ForEach(counts.sorted { $0.value > $1.value }, id: \.key) { k, v in
                            HStack { Text(k).font(.system(size: 15, weight: .bold)); Spacer(); Text("\(v)人").font(.system(size: 15, weight: .heavy)) }
                                .padding(.horizontal, 20)
                        }
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Theme.bg)
            .navigationTitle("図鑑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
        }
        .foregroundColor(Theme.ink)
    }
}
