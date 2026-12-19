import SwiftUI

/// ホームの写真と今日の一覧で絞り込みの条件をそろえる。
struct EncounterFilterBar: View {
    @Binding var selection: EncounterFilter

    var body: some View {
        HStack(spacing: 0) {
            ForEach(EncounterFilter.allCases, id: \.self) { filter in
                let selected = selection == filter
                Button { selection = filter } label: {
                    Text(filter.rawValue)
                        .font(.subheadline.weight(selected ? .bold : .medium))
                        .foregroundStyle(selected ? Theme.text : Theme.quiet)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .overlay(alignment: .bottom) {
                            if selected { Capsule().fill(Theme.acc).frame(width: 26, height: 3) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// 今日の表示対象だけを使う。時刻・場所を表示せず、写真がない人も一覧に残す。
struct EncountersView: View {
    var tabRoot = true
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var filter = EncounterFilter.all

    var body: some View {
        let home = app.todayHome
        let people = home?.people ?? []
        let mixed = EncounterFilter.isMixed(times: people.map(\.times))
        PageScreen(title: "今日すれ違った人", tabRoot: tabRoot) {
            if let home {
                summary(people)
                controls
                if app.offline { retry }
                if people.isEmpty {
                    Hint(app.paused
                        ? "記録を再開すると、今日すれ違った人がここに並びます。"
                        : "今日すれ違った人がここに並びます。近くの友達と二人で「近くの人と」を開いて試せます。")
                } else {
                    if mixed { EncounterFilterBar(selection: $filter) }
                    rows(home, showing: mixed ? filter : .all)
                }
            } else {
                controls
                if app.offline {
                    retry
                } else {
                    ProgressView("今日のすれ違いを読み込み中")
                        .frame(maxWidth: .infinity, minHeight: 160)
                }
            }
        }
        .onChange(of: mixed) { _, value in if !value { filter = .all } }
        .onChange(of: home?.day) { _, _ in filter = .all }
        .onChange(of: app.uid) { _, _ in filter = .all }
        .task(id: app.uid) { await app.loadNetwork() }
        .refreshable { await app.refreshAll(); await app.loadNetwork() }
    }

    private func summary(_ people: [Person]) -> some View {
        let repeats = people.filter { EncounterFilter.reunion.matches(times: $0.times) }.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    CrossingMark().foregroundStyle(Theme.acc).frame(width: 29, height: 24)
                        .accessibilityHidden(true)
                    Text("\(people.count)人").font(.largeTitle.bold()).monospacedDigit()
                }
                if !people.isEmpty {
                    Text("初めて \(people.count - repeats)人  ·  再会 \(repeats)人")
                        .font(.subheadline).foregroundStyle(Theme.quiet)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            IconButton(name: "share", size: 20, label: "今日のシェアカードを見る") {
                nav.push(.share)
            }
            .background(Theme.well, in: Circle())
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Button {
                nav.push(app.paused ? .settings : .near)
            } label: {
                Label(app.paused ? "停止中・設定を開く" : "近くの人と",
                      systemImage: app.paused ? "pause.circle" : "person.2")
                    .font(.subheadline.bold()).padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Theme.well, in: Capsule())
            }
            .buttonStyle(PressStyle())
            Spacer(minLength: 0)
            Menu {
                Button("端末の許可") { nav.push(.permission) }
                Button("すれ違い設定") { nav.push(.settings) }
            } label: {
                Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
            }
            .accessibilityLabel("端末の許可とすれ違い設定")
        }
    }

    private var retry: some View {
        Button {
            Task { await app.refreshAll(); await app.loadNetwork() }
        } label: {
            Label("更新できませんでした。再読み込み", systemImage: "arrow.clockwise")
                .font(.subheadline).foregroundStyle(Theme.quiet).frame(minHeight: 44)
        }
    }

    private func rows(_ home: HomeData, showing selected: EncounterFilter) -> some View {
        let albums = Dictionary(uniqueKeysWithValues: home.encounterRecords.map { ($0.id, $0) })
        let visible = home.people.filter { selected.matches(times: $0.times) }
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 0))
        return LazyVStack(spacing: 0) {
            ForEach(visible) { person in
                layout {
                    if let album = albums[person.uid] {
                        Button { nav.push(.personRecord(person.uid)) } label: {
                            identity(person, album: album)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityHint("今日の写真を開く")
                    } else {
                        identity(person, album: nil)
                    }
                    FollowButton(uid: person.uid)
                }
                .padding(.vertical, 6)
                Divider().overlay(Theme.divider)
            }
        }
    }

    private func identity(_ person: Person, album: DayRecord?) -> some View {
        let updated = album.map { app.hasNewPhotos($0) } ?? false
        let count = album?.photos.count ?? 0
        return HStack(spacing: 10) {
            Avatar(uid: person.uid, name: person.name, iconv: person.iconv, size: 40)
                .padding(4)
                .overlay(Circle().strokeBorder(
                    updated ? Theme.acc : (album == nil ? .clear : Theme.ringRead), lineWidth: 2))
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(.subheadline.bold()).lineLimit(1)
                Text(subtitle(person)).font(.caption).foregroundStyle(Theme.quiet)
            }
            Spacer(minLength: 0)
            if count > 0 {
                Label("\(count)枚", systemImage: "photo")
                    .font(.caption.weight(updated ? .bold : .regular))
                    .foregroundStyle(updated ? Theme.acc : Theme.quiet)
                    .accessibilityLabel(updated ? "写真\(count)枚、追加あり" : "写真\(count)枚")
            }
        }
        .padding(.vertical, 6)
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func subtitle(_ p: Person) -> String {
        var parts = [p.times <= 1 ? "初めて" : (p.times <= 3 ? "\(p.times)回目" : "4回以上")]
        if p.friend { parts.append("友達") }
        if let artist = app.network.shared.first(where: { $0.uid == p.uid }) {
            parts.append("共通の推し " + artist.name)
        }
        return parts.joined(separator: " · ")
    }
}
