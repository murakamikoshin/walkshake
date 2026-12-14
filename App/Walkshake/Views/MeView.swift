import SwiftUI
import UIKit

/// 16 自分：アイコン78と数字3つ・名前・@ID · 県・節目までの線・「プロフィールを編集」「友達」「シェア」・
/// 新規とストーリー・今日の人数と「反応を見る」・3列のグリッド（4:5・すき間2）
struct MeView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav

    var body: some View {
        let m = app.me
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 14) {
                        Avatar(uid: app.uid, name: app.name, iconv: m?.profile.iconv ?? 0, size: 78)
                        stat(m?.total ?? 0, "すれ違い")
                        stat(m?.prefs.count ?? 0, "都道府県")
                        stat(m?.countries ?? 1, "国・地域")
                    }
                    .padding(.top, 13)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.name).font(.system(size: 15, weight: .bold))
                        Small([m?.profile.handle.map { "@" + $0 }, (m?.profile.pref).flatMap { $0.isEmpty ? nil : $0 }].compactMap { $0 }.joined(separator: " · "))
                    }
                    .padding(.top, 13).padding(.bottom, 9)
                    milestone(m?.total ?? 0)
                    HStack(spacing: 8) {
                        smallButton("プロフィールを編集") { nav.push(.edit) }.frame(maxWidth: .infinity)
                        smallButton("友達 \(m?.friends.count ?? 0)") { nav.select(.friends) }.frame(width: 84)
                            .overlay(alignment: .topTrailing) {
                                if (m?.requests.count ?? 0) > 0 { Circle().fill(Theme.red).frame(width: 8, height: 8).offset(x: -6, y: 6) }
                            }
                        IconButton(name: "share", size: 21, label: "シェア") { nav.push(.share) }
                    }
                    .padding(.top, 14).padding(.bottom, 10)
                }
                .padding(.horizontal, 16)

                // .rail：新規・自分のストーリー
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        Button { nav.take(app, story: true) } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 66 * 0.3, style: .continuous).fill(Theme.well).frame(width: 66, height: 66)
                                    .overlay(Icon(name: "plus"))
                                Text("新規").font(.system(size: 12, weight: .medium))
                            }
                            .frame(width: 66)
                        }
                        .accessibilityLabel("ストーリーを撮る")
                        if let st = m?.stories, !st.isEmpty {
                            Button { nav.story = StoryStart(uid: app.uid, own: true) } label: {
                                VStack(spacing: 6) {
                                    PostImage(id: st[0].id, corner: 65 * 0.3).frame(width: 65, height: 65)
                                    Text(Date(timeIntervalSince1970: st[0].created).leftOf(hours: 24)).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                }
                                .frame(width: 66)
                            }
                            .accessibilityLabel("自分のストーリー")
                        }
                    }
                    .buttonStyle(PressStyle())
                    .foregroundColor(Theme.text)
                    .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 14)
                }

                HStack(spacing: 10) {
                    Text("今日").font(.system(size: 15, weight: .bold))
                    Small("\(m?.today ?? 0)人とすれ違った")
                    Spacer(minLength: 0)
                    if let t = m?.currentPost() {
                        Button("反応を見る") { nav.push(.activity(t.id)) }.font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minHeight: 44)
                    } else {
                        Button("今日の1枚を撮る") { nav.take(app) }.font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 13)

                grid(m?.calendar ?? [])
            }
        }
        .refreshable { await app.refreshAll() }
    }

    private func stat(_ n: Int, _ label: String) -> some View {
        Button { nav.push(.places) } label: {
            VStack(spacing: 0) {
                Text(n.formatted()).font(.system(size: 19, weight: .bold)).kerning(-0.6)
                Text(label).font(.system(size: 12, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .lineLimit(1)
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
    }

    private func smallButton(_ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            Text(t).font(.system(size: 13, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 42)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.minor))
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
    }

    /// 次の節目（100・500・1,000…）までの細い線（.slim）
    private func milestone(_ n: Int) -> some View {
        let steps = [100, 500, 1000, 5000, 10000, 50000, 100000]
        let next = steps.first { $0 > n } ?? (n + 1)
        return HStack(spacing: 10) {
            GeometryReader { g in
                Capsule().fill(Theme.slimTrack).overlay(alignment: .leading) {
                    Capsule().fill(Color(hex: 0xEEEEEE)).frame(width: g.size.width * CGFloat(n) / CGFloat(max(1, next)))
                }
            }
            .frame(height: 3)
            Small("\(next.formatted())人まで あと\((next - n).formatted())人").fixedSize()
        }
    }

    private func grid(_ days: [CalDay]) -> some View {
        let list = days.sorted { $0.day > $1.day }
        let today = Day.today()
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
            ForEach(list, id: \.id) { d in
                Button { nav.push(.activity(d.id)) } label: {
                    PostImage(id: d.id, aspect: 4.0 / 5.0)
                        .overlay(alignment: .bottomLeading) {
                            Text(d.day == today ? "今日" : Self.short(d.day))
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 9).padding(.top, 18).padding(.bottom, 6)
                                .background(LinearGradient(colors: [.clear, .black.opacity(0.73)], startPoint: .top, endPoint: .bottom))
                        }
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("投稿の反応を開く")
            }
        }
    }

    static func short(_ day: String) -> String {
        let p = day.split(separator: "-")
        guard p.count == 3, let m = Int(p[1]), let d = Int(p[2]) else { return day }
        return "\(m) / \(d)"
    }
}

/// 18 投稿への反応：写真（幅72%・角丸18）・いいねの数とリアクションの数・お互いにいいね・コメント
struct ActivityView: View {
    @EnvironmentObject var app: AppModel
    let postID: String
    @State private var a: Activity?
    @State private var loaded = false

    var body: some View {
        PageScreen(title: "投稿への反応") {
            PostImage(id: postID, corner: 18, aspect: 4.0 / 5.0)
                .frame(width: UIScreen.main.bounds.width * 0.72 * 0.9)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 6)
            if let a {
                HStack(spacing: 10) {
                    Icon(name: "heart.fill", size: 21)
                    Text("いいね \(a.likes)件").font(.system(size: 15, weight: .bold))
                    Spacer()
                    Small("リアクション \(a.reactions.count)件")
                }
                Spacer().frame(height: 8)
                if !a.likers.isEmpty {
                    Text("お互いにいいね").font(.system(size: 15, weight: .bold))
                    Block {
                        ForEach(a.likers, id: \.self) { n in
                            HStack(spacing: 10) { LetterIcon(name: n, size: 38); Text(n).font(.system(size: 14, weight: .semibold)); Spacer() }
                                .padding(.horizontal, 14).frame(minHeight: 55)
                        }
                    }
                }
                if !a.reactions.isEmpty {
                    Text("リアクション").font(.system(size: 15, weight: .bold))
                    Block {
                        ForEach(Array(a.reactions.enumerated()), id: \.offset) { _, r in
                            HStack(spacing: 10) { Text(r.emoji).font(.system(size: 24)); Text(r.name ?? "すれ違った人").font(.system(size: 14, weight: .semibold)); Spacer() }
                                .padding(.horizontal, 14).frame(minHeight: 55)
                        }
                    }
                }
                if let p = a.poll {
                    Text("投票　\(p.n)人").font(.system(size: 15, weight: .bold))
                    Block {
                        ForEach(0..<2, id: \.self) { k in
                            HStack { Text(k == 0 ? p.a : p.b).font(.system(size: 14, weight: .semibold)); Spacer(); Text("\(p.pct[k])%").font(.system(size: 14, weight: .semibold)) }
                                .padding(.horizontal, 14).frame(minHeight: 55)
                        }
                    }
                }
                if !a.comments.isEmpty {
                    Text("コメント").font(.system(size: 15, weight: .bold))
                    Block {
                        ForEach(a.comments) { c in
                            HStack(alignment: .top, spacing: 10) {
                                LetterIcon(name: c.name, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).font(.system(size: 14, weight: .bold))
                                    Text(c.text).font(.system(size: 15))
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                        }
                    }
                }
            } else if loaded {
                Hint("読み込めませんでした。")
            } else {
                ProgressView().tint(Theme.text).frame(maxWidth: .infinity)
            }
        }
        .task {
            a = await API.get("v1/activity", ["post": postID], as: Activity.self)
            loaded = true
        }
    }
}

/// 19 都道府県の図鑑：「6 / 47」・6列のマス（すれ違った県は薄い緑）・多い順
struct ZukanView: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        let counts = Dictionary((app.me?.prefs ?? []).map { ($0.pref, $0.n) }, uniquingKeysWith: +)
        PageScreen(title: "都道府県の図鑑") {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(counts.count) ").font(.system(size: 74, weight: .bold)).kerning(-4.4)
                Text("/ 47").font(.system(size: 25, weight: .medium)).foregroundColor(Theme.quiet)
            }
            Hint("すれ違った相手の登録地域")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 6), spacing: 4) {
                ForEach(prefectures, id: \.self) { p in
                    let on = (counts[p] ?? 0) > 0
                    Text(p).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? Theme.placeOn : Theme.placeOff))
                        .foregroundColor(on ? .black : Color(hex: 0xAAAAAA))
                        .accessibilityLabel("\(p)、\(on ? "\(counts[p] ?? 0)人" : "まだ")")
                }
            }
            .padding(.top, 4).padding(.bottom, 12)
            if !counts.isEmpty {
                Text("多い順").font(.h3)
                Block {
                    ForEach(counts.sorted { $0.value > $1.value }, id: \.key) { k, v in
                        Text("\(k)　\(v)人").font(.system(size: 14, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 55, alignment: .leading).padding(.horizontal, 14)
                    }
                }
            }
        }
    }
}
