import SwiftUI
import UIKit

/// 自分（インスタのプロフィールの形）：アイコンと数字3つ、名前・ID・県、「プロフィールを編集」「友達」「シェア」、
/// 自分のストーリー（ハイライトの位置）、今日、投稿のグリッド（3列・30日分）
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
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.horizontal, 16).padding(.top, 14)
                stories.padding(.top, 22)
                todayRow.padding(.horizontal, 16).padding(.top, 22)
                Rectangle().fill(Theme.line).frame(height: 0.5).padding(.top, 18)
                grid.padding(.top, 1)
            }
            .padding(.bottom, 40)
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
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 0) {
                Avatar(uid: app.uid, name: app.name, iconv: m?.profile.iconv ?? 0, size: 86)
                Spacer(minLength: 16)
                stat(m?.total ?? 0, "すれ違い") { zukan = true }
                stat(m?.prefs.count ?? 0, "都道府県") { zukan = true }
                stat(m?.countries ?? 1, "国・地域") { zukan = true }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name).font(.system(size: 15, weight: .semibold))
                Text([m?.profile.handle.map { "@" + $0 }, (m?.profile.pref).flatMap { $0.isEmpty ? nil : $0 }].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 13)).foregroundColor(Theme.mute)
            }
            milestone(m?.total ?? 0)
            HStack(spacing: 6) {
                SecondaryButton(title: "プロフィールを編集") { editing = true }
                SecondaryButton(title: "友達 \(m?.friends.count ?? 0)") { friends = true }
                    .overlay(alignment: .topTrailing) {
                        if let r = m?.requests.count, r > 0 { Circle().fill(Theme.heart).frame(width: 8, height: 8).offset(x: -8, y: 6) }
                    }
                Button { sharing = true } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 34).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.s2))
                }
                .foregroundColor(Theme.ink)
                .accessibilityLabel("シェア")
            }
        }
    }

    private func stat(_ n: Int, _ label: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 2) {
                Text(n.formatted()).font(.system(size: 17, weight: .semibold))
                Text(label).font(.system(size: 13)).foregroundColor(Theme.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .foregroundColor(Theme.ink)
    }

    /// 次の節目（100人・500人・1,000人…）までの細いバー
    private func milestone(_ n: Int) -> some View {
        let steps = [100, 500, 1000, 5000, 10000, 50000, 100000]
        let next = steps.first { $0 > n } ?? (n + 1)
        let prev = steps.last { $0 <= n } ?? 0
        return HStack(spacing: 10) {
            GeometryReader { g in
                Capsule().fill(Theme.s2).overlay(alignment: .leading) {
                    Capsule().fill(Theme.ink).frame(width: max(3, g.size.width * CGFloat(n - prev) / CGFloat(max(1, next - prev))))
                }
            }
            .frame(height: 3)
            Text("\(next.formatted())人まで あと\((next - n).formatted())").font(.system(size: 12)).foregroundColor(Theme.mute).fixedSize()
        }
    }

    /// 自分のストーリー（インスタのハイライトの位置）。先頭は「＋」で撮る
    private var stories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                Button { openCamera = "story" } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(Theme.s2, lineWidth: 1).frame(width: 64, height: 64)
                            .overlay(Image(systemName: "plus").font(.system(size: 22, weight: .light)))
                        Text("新規").font(.system(size: 12))
                    }
                }
                .foregroundColor(Theme.ink)
                .accessibilityLabel("ストーリーを撮る")
                ForEach(app.me?.stories ?? []) { s in
                    VStack(spacing: 6) {
                        Button { activity = s.id } label: {
                            PostImage(id: s.id, corner: 19).frame(width: 64, height: 64)
                        }
                        .contextMenu { Button(role: .destructive) { deleting = s.id } label: { Label("消す", systemImage: "trash") } }
                        Text(Date(timeIntervalSince1970: s.created).leftOf(hours: 24)).font(.system(size: 12)).foregroundColor(Theme.mute)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    /// 今日：人数・♡・今日の投稿
    private var todayRow: some View {
        let m = app.me
        return HStack(spacing: 14) {
            Group {
                if let t = m?.todayPost {
                    Button { activity = t.id } label: { PostImage(id: t.id, corner: 10, aspect: 4.0 / 5.0) }
                } else {
                    Button { openCamera = "today" } label: {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.s2, lineWidth: 1)
                            .overlay(Image(systemName: "camera").font(.system(size: 20, weight: .light)))
                    }
                    .foregroundColor(Theme.ink)
                    .accessibilityLabel("今日の投稿を撮る")
                }
            }
            .frame(width: 64, height: 80)
            VStack(alignment: .leading, spacing: 4) {
                Text("今日").font(.system(size: 13)).foregroundColor(Theme.mute)
                Text("\(m?.today ?? 0)人とすれ違った").font(.system(size: 17, weight: .semibold))
                HStack(spacing: 4) {
                    Image(systemName: "heart.fill").font(.system(size: 12)).foregroundColor(Theme.heart)
                    Text("\(m?.likesToday ?? 0)").font(.system(size: 13)).foregroundColor(Theme.mute)
                }
            }
            Spacer()
        }
    }

    /// 投稿のグリッド（インスタと同じ3列・すき間1pt）。30日分、日付を左下に小さく
    private var grid: some View {
        let days = (app.me?.calendar ?? []).sorted { $0.day > $1.day }
        return Group {
            if days.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "camera").font(.system(size: 30, weight: .ultraLight))
                    Text("まだ投稿がない").font(.system(size: 14, weight: .semibold))
                }
                .foregroundColor(Theme.mute).frame(maxWidth: .infinity).padding(.vertical, 50)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 1), count: 3), spacing: 1) {
                    ForEach(days, id: \.id) { d in
                        Button { activity = d.id } label: {
                            PostImage(id: d.id, aspect: 3.0 / 4.0)
                                .overlay(alignment: .bottomLeading) {
                                    Text(Self.short(d.day)).font(.system(size: 11, weight: .semibold)).foregroundColor(.white)
                                        .shadow(color: .black.opacity(0.7), radius: 3).padding(6)
                                }
                        }
                    }
                }
            }
        }
    }

    static func short(_ day: String) -> String {
        let p = day.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return day }
        return "\(m)/\(d)"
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
                            Text("\(a.likes)").font(.system(size: 17, weight: .semibold))
                            if !a.likers.isEmpty { Text(a.likers.joined(separator: "、")).font(.system(size: 13)).foregroundColor(Theme.mute).lineLimit(2) }
                        }
                        .padding(.horizontal, 20)
                        if let p = a.poll {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("投票 \(p.n)人").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.mute)
                                bar(p.a, p.pct[0]); bar(p.b, p.pct[1])
                            }
                            .padding(.horizontal, 20)
                        }
                        if !a.reactions.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("リアクション").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.mute)
                                ForEach(Array(a.reactions.enumerated()), id: \.offset) { _, r in
                                    HStack { Text(r.emoji).font(.system(size: 22)); Text(r.name ?? "すれ違った人").font(.system(size: 14, weight: .semibold)) }
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                        if !a.comments.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("コメント").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.mute)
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
            HStack { Text(label).font(.system(size: 14, weight: .bold)); Spacer(); Text("\(pct)%").font(.system(size: 14, weight: .semibold)) }.padding(.horizontal, 12)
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
                    Text("\(counts.count) / 47").font(.system(size: 34, weight: .bold)).padding(.horizontal, 20)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                        ForEach(prefectures, id: \.self) { p in
                            let n = counts[p] ?? 0
                            VStack(spacing: 2) {
                                Text(p).font(.system(size: 13, weight: .semibold))
                                Text(n > 0 ? "\(n)人" : "まだ").font(.system(size: 12, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity).frame(height: 54)
                            .background(RoundedRectangle(cornerRadius: 10).fill(p == mine ? Theme.ink : (n > 0 ? Theme.acc.opacity(0.85) : Theme.s1)))
                            .foregroundColor(p == mine || n > 0 ? .black : Theme.mute)
                        }
                    }
                    .padding(.horizontal, 20)
                    if !counts.isEmpty {
                        Text("多い順").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.mute).padding(.horizontal, 20)
                        ForEach(counts.sorted { $0.value > $1.value }, id: \.key) { k, v in
                            HStack { Text(k).font(.system(size: 15, weight: .bold)); Spacer(); Text("\(v)人").font(.system(size: 15, weight: .semibold)) }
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
