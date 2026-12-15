import SwiftUI

struct FollowButton: View {
    @EnvironmentObject var app: AppModel
    let uid: String
    @State private var ask = false
    @State private var busy = false
    private var person: SocialAccount? { app.network.users.first { $0.uid == uid } }
    private var following: Bool { person?.following == 1 }
    var body: some View {
        Button(following ? "フォロー中" : (person?.follower == 1 ? "フォローを返す" : "フォロー")) {
            ask = true
        }.font(.caption.bold()).foregroundStyle(following ? Color.white : Theme.acc).padding(.horizontal, 10).frame(
            minHeight: 44
        ).disabled(busy)
            .confirmationDialog(following ? "フォローを解除しますか？" : "フォローしますか？", isPresented: $ask, titleVisibility: .visible)
        {
            Button(following ? "解除する" : "フォローする") { change(!following) }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text(following ? "友達の解除は「つながり」から別に行えます。" : "相互フォローになると友達になり、お互いの「友達だけ」の写真も見られます。")
        }
    }
    private func change(_ on: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await Community.request("follow", ["other": uid, "on": on])
                await app.loadNetwork()
                await app.refreshAll()
            } catch { toast(Community.message(error)) }
        }
    }
}

struct CommunityToggle: View {
    @EnvironmentObject var app: AppModel
    let heat: Bool
    @State private var busy = false
    var body: some View {
        let on = heat ? app.network.heat : app.network.fandom
        VStack(alignment: .leading, spacing: 6) {
            Toggle(
                heat ? "街の集計に参加" : "共通の推しを表示",
                isOn: Binding(
                    get: { on },
                    set: { value in
                        busy = true
                        Task {
                            defer { busy = false }
                            do {
                                _ = try await Community.request(heat ? "heat" : "fandom", ["on": value])
                                await app.loadNetwork()
                                if heat { await app.loadCity() }
                            } catch { toast(Community.message(error)) }
                        }
                    })
            ).tint(Theme.acc).disabled(busy)
            Text(
                heat
                    ? "すれ違い記録中に約1km単位で集計。30分ごとに1回、10人以上のエリアを15分以上遅らせて表示します。"
                    : "今日すれ違い、お互いにオンにした人とだけ、共にフォローしている公式アカウント名を表示します。"
            ).font(.footnote).foregroundStyle(Theme.quiet)
        }.padding(16).background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct ConnectionsView: View {
    @EnvironmentObject var app: AppModel
    @State var index: Int
    private var users: [SocialAccount] {
        if index == 0 { return app.network.followers }
        if index == 1 { return app.network.following }
        return app.network.users.filter { $0.official == 1 }
    }
    var body: some View {
        PageScreen(title: "つながり") {
            Picker("一覧", selection: $index) {
                Text("フォロワー").tag(0)
                Text("フォロー中").tag(1)
                Text("公式").tag(2)
            }.pickerStyle(.segmented)
            if users.isEmpty {
                Hint(["今日すれ違った人と、フォローでつながれます。", "すれ違った人や公式アカウントをフォローしてみよう。", "公開中の公式アカウントはありません。"][index])
            }
            ForEach(users) { user in
                HStack {
                    Avatar(uid: user.uid, name: user.name, iconv: user.iconv, size: 42)
                    VStack(alignment: .leading) {
                        HStack {
                            Text(user.name).bold().lineLimit(1)
                            if user.official == 1 {
                                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.acc)
                            }
                        }
                        Small("\(user.fans) フォロワー")
                    }
                    Spacer()
                    FollowButton(uid: user.uid)
                }
            }
            CommunityToggle(heat: false)
        }.task { await app.loadNetwork() }.refreshable { await app.loadNetwork() }
    }
}

struct EventBadges: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        let list = (app.city?.events ?? []).filter { $0.joined == 1 && $0.begins <= Date() }
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(list) { e in
                        Button {
                            nav.push(.event(e.id))
                        } label: {
                            Label(e.title, systemImage: e.badge).font(.caption.bold()).lineLimit(1).padding(
                                .horizontal, 12
                            ).frame(height: 40).background(Theme.acc.opacity(0.13), in: Capsule()).foregroundStyle(
                                Theme.acc)
                        }
                    }
                }
            }
        }
    }
}
