import SwiftUI

/// 1枚なら余計な装飾を入れない。追加・削除後も表示中の写真のIDを保つ。
struct RecordPager: View {
    let ids: [String]
    @Binding var selection: String?
    var doubleTap: ((String) -> Void)? = nil
    @EnvironmentObject private var nav: Nav

    private var index: Int { ids.firstIndex(of: selection ?? "") ?? 0 }

    var body: some View {
        Theme.well.aspectRatio(4.0 / 5.0, contentMode: .fit)
            .overlay {
                if ids.count == 1, let first = ids.first {
                    picture(first)
                } else if !ids.isEmpty {
                    TabView(selection: Binding(get: { ids[index] }, set: { selection = $0 })) {
                        ForEach(ids, id: \.self) { id in picture(id).tag(id) }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            .overlay(alignment: .topTrailing) {
                if ids.count > 1 {
                    Text("\(index + 1) / \(ids.count)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.black.opacity(0.58), in: Capsule()).padding(13)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .bottom) {
                if ids.count > 1 {
                    let first = min(max(0, index - 3), max(0, ids.count - 7))
                    HStack(spacing: 5) {
                        ForEach(first..<min(first + 7, ids.count), id: \.self) { i in
                            Capsule().fill(.white.opacity(i == index ? 1 : 0.52))
                                .frame(width: i == index ? 15 : 6, height: 6)
                        }
                    }
                    .shadow(radius: 3).padding(.bottom, 15)
                    .accessibilityHidden(true).allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
    }

    private func picture(_ id: String) -> some View {
        PostImage(id: id, aspect: nil)
            .gesture(TapGesture(count: 2).exclusively(before: TapGesture()).onEnded { result in
                if case .first = result, let doubleTap { doubleTap(id) }
                else { nav.photo = PhotoZoom(id: id) }
            })
            .accessibilityLabel("写真を拡大")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { nav.photo = PhotoZoom(id: id) }
    }
}

/// すれ違い一覧から開く場合もホームと同じデータを参照し、日付が変わったら閉じる。
struct PersonRecordView: View {
    @EnvironmentObject private var app: AppModel
    let uid: String

    var body: some View {
        PageScreen(title: "今日の記録") {
            if let record = app.home?.records.first(where: { $0.id == uid }) {
                PostCard(record: record)
            } else {
                Hint("今見られる写真はありません。")
            }
        }
    }
}

struct MyRecordView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    let day: String
    @State private var selection: String?
    @State private var deleting: String?
    @State private var busy = false

    private var record: CalDay? { app.me?.record(on: day) }
    private var items: [MyToday] { record?.items ?? [] }
    private var current: MyToday? { items.first { $0.id == selection } ?? items.last }
    private var today: Bool { day == app.recordDay }

    var body: some View {
        VStack(spacing: 0) {
            NavLine(title: today ? "今日の記録" : "あの日の記録", onBack: nil) {
                if let photo = current {
                    Menu {
                        Button("この写真を削除", role: .destructive) { deleting = photo.id }
                    } label: { Icon(name: "dots").frame(width: 44, height: 44) }
                    .accessibilityLabel("写真のメニュー")
                }
            }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(dateLabel).font(.title3.bold())
                        Spacer()
                        if today {
                            Button { nav.take(app) } label: {
                                Label("写真を追加", systemImage: "camera")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(.black)
                                    .padding(.horizontal, 14).padding(.vertical, 10)
                                    .background(Theme.text, in: Capsule()).frame(minHeight: 44)
                            }
                            .buttonStyle(PressStyle())
                        }
                    }
                    if let photo = current {
                        RecordPager(ids: items.map(\.id), selection: Binding(
                            get: { current?.id }, set: { selection = $0 }
                        ))
                        strip(photo.id)
                        Divider().overlay(Theme.line)
                        HStack {
                            if let scope = photo.scope {
                                Icon(name: scope == "friends" ? "group" : "eye", size: 18)
                                Text(scope == "friends" ? "友達だけ" : (scope == "extended" ? "みんな＋フォロワー" : "みんな")).font(.subheadline)
                            }
                            Spacer()
                            Button { nav.push(.activity(photo.id)) } label: {
                                HStack(spacing: 5) {
                                    Text("反応を見る").font(.subheadline)
                                    Icon(name: "right", size: 16)
                                }.frame(minHeight: 44)
                            }
                        }
                    } else { Hint("写真はまだありません。") }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .refreshable { await app.refreshAll() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(Theme.bg.ignoresSafeArea())
        .swipeBack()
        .disabled(busy)
        .onChange(of: record?.id, initial: true) { _, cover in selection = cover }
        .confirmationDialog("選んだ写真だけを削除しますか？", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), titleVisibility: .visible, presenting: deleting) { id in
            Button("この写真を削除", role: .destructive) {
                let last = items.count == 1
                busy = true
                Task {
                    let success = await app.deletePost(id)
                    busy = false
                    if success {
                        if last { dismiss() } else { selection = nil }
                    } else { toast("削除できませんでした") }
                }
            }
            Button("キャンセル", role: .cancel) {}
        }
    }

    private var dateLabel: String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "ja_JP")
        format.timeZone = Day.cal.timeZone
        format.dateFormat = "yyyy-MM-dd"
        guard let date = format.date(from: day) else { return day }
        format.dateFormat = today ? "M月d日 EEEE" : "yyyy年M月d日"
        return format.string(from: date)
    }

    private func strip(_ selected: String) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(items) { photo in
                        Button { selection = photo.id } label: {
                            PostImage(id: photo.id, corner: 12, aspect: nil)
                                .frame(width: 57, height: 72)
                                .overlay(RoundedRectangle(cornerRadius: 14).inset(by: -3)
                                    .stroke(photo.id == selected ? Theme.acc : .clear, lineWidth: 2))
                        }
                        .id(photo.id)
                        .accessibilityLabel("写真を選択")
                        .accessibilityAddTraits(selected == photo.id ? .isSelected : [])
                    }
                    if today {
                        Button { nav.take(app) } label: {
                            Icon(name: "plus").frame(width: 57, height: 72)
                                .background(Theme.well, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .accessibilityLabel("写真を追加")
                    }
                }.padding(4)
            }
            .frame(height: 80)
            .onChange(of: selected, initial: true) { _, id in proxy.scrollTo(id, anchor: .center) }
        }
    }
}
