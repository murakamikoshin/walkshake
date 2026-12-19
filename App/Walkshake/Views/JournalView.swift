import SwiftUI

/// 見られる写真がない日も、自分の記録は撮影・確認できる。
struct JournalView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    let journal: HomeJournal
    let date: Date
    let hasEncounters: Bool

    // 同じサービス日には、すれ違った人同士に同じ問いが出る。
    private var prompt: String {
        switch Day.cal.component(.weekday, from: date) {
        case 1: return "今日はどんな空？"
        case 2: return "今日、目に留まった色は？"
        case 3: return "足もとに何が見える？"
        case 4: return "今日の小さな発見は？"
        case 5: return "ふと見上げた景色は？"
        case 6: return "今日、心が弾んだ瞬間は？"
        default: return "今日の光はどんな色？"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(journal.dateLabel).font(.caption.weight(.semibold))
                    .shadow(color: .black.opacity(0.6), radius: 3)
                Spacer(minLength: 36)
                if journal.post != nil {
                    Button { nav.push(.record(Day.today(date))) } label: {
                        HStack(spacing: 8) {
                            Text("今日の記録").font(.title2.bold())
                            Icon(name: "right", size: 18)
                        }.frame(minHeight: 44)
                    }.accessibilityHint("自分の写真を開きます")
                } else {
                    Text(prompt).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("「すれ違い＋友達」で投稿すると、今日すれ違った人にも届きます。")
                        .font(.footnote).foregroundStyle(Theme.time)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { nav.take(app) } label: {
                    Label(journal.post == nil ? "1枚目を撮る" : "写真を追加", systemImage: "camera")
                        .font(.subheadline.bold()).foregroundStyle(.black).padding(.horizontal, 17)
                        .frame(minHeight: 44).background(.white, in: Capsule())
                }.padding(.top, 4)
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: 220, alignment: .bottomLeading)
            .background {
                if let post = journal.post {
                    PostImage(id: post.id, aspect: nil)
                        .overlay(LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.84)],
                                                startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                } else {
                    JournalSky(cover: journal.cover)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

            Button { nav.push(nextRoute) } label: {
                HStack(spacing: 12) {
                    Icon(name: hasEncounters ? "swap" : (app.paused ? "stop" : "near"), size: 21)
                        .foregroundStyle(app.paused && !hasEncounters ? Theme.quiet : Theme.acc)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(nextTitle).font(.subheadline.bold())
                        Text(nextHint).font(.footnote).foregroundStyle(Theme.quiet)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Icon(name: "right", size: 16).foregroundStyle(Theme.quiet)
                }
                .padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(PressStyle()).padding(.horizontal, 16).padding(.top, 8)
    }

    private var nextRoute: Route {
        hasEncounters ? .encountersList : (app.paused ? .settings : .near)
    }
    private var nextTitle: String {
        if hasEncounters { return "今日すれ違った人を見る" }
        return app.paused ? "すれ違いは一時停止中" : "近くの人と試す"
    }
    private var nextHint: String {
        if hasEncounters { return "今見られる写真はまだありません。" }
        return app.paused ? "設定から再開できます。" : "同じ画面を開いた人とすれ違えます。"
    }
}

/// 交差する2本の道。時刻で空の色を変え、実際の位置や移動は描かない。
private struct JournalSky: View {
    let cover: String
    private var sky: Color {
        switch cover {
        case "HomeMorning": return Color(hex: 0x26534D)
        case "HomeDay": return Color(hex: 0x244965)
        case "HomeEvening": return Color(hex: 0x68405B)
        default: return Color(hex: 0x343665)
        }
    }
    var body: some View {
        LinearGradient(colors: [sky, Color(hex: 0x101419), Theme.well], startPoint: .topTrailing, endPoint: .bottom)
            .overlay(alignment: .topTrailing) {
                Canvas { context, size in
                    let w = size.width, h = size.height
                    for rising in [false, true] {
                        let color = rising ? Theme.acc : Color(hex: 0xBBC1FF)
                        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                            CGPoint(x: w * x, y: h * (rising ? 1 - y : y))
                        }
                        var path = Path()
                        path.move(to: point(0, 0.18))
                        path.addCurve(to: point(1, 0.82), control1: point(0.58, 0.18), control2: point(0.42, 0.82))
                        context.stroke(path, with: .color(color.opacity(0.84)), lineWidth: 1.8)
                        let dot = path.trimmedPath(from: 0, to: rising ? 0.73 : 0.32).currentPoint ?? .zero
                        context.fill(Path(ellipseIn: CGRect(x: dot.x - 4, y: dot.y - 4, width: 8, height: 8)),
                                     with: .color(color))
                    }
                }
                .frame(width: 174, height: 84)
                .mask(LinearGradient(colors: [.clear, .white, .white, .white, .white], startPoint: .leading, endPoint: .trailing))
            }
            .accessibilityHidden(true)
    }
}

struct JournalMemories: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    let journal: HomeJournal
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let s = app.network.stats, s.week + s.previous > 0 {
                Text("すれ違いの思い出").font(.headline)
                Text("直近7日間").font(.caption).foregroundStyle(Theme.quiet)
                HStack {
                    metric("すれ違い", "\(s.week)人")
                    if let n = s.reunions { metric("再会", "\(n)人") }
                    if let n = s.newPrefs { metric("初めての都道府県", "\(n)件") }
                }.padding(.vertical, 14).background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
            }
            if let total = app.me?.total, total > 0 {
                Button {
                    nav.push(.places)
                } label: {
                    HStack {
                        Text("これまでにすれ違った人")
                        Spacer()
                        Text("\(total)人")
                        Icon(name: "right", size: 16)
                    }.frame(minHeight: 44).font(.subheadline)
                }
            }
            if !journal.memories.isEmpty {
                Text("あの日の写真").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)) {
                    ForEach(journal.memories) { memory in
                        Button {
                            nav.push(.record(memory.day))
                        } label: {
                            VStack(spacing: 7) {
                                PostImage(id: memory.id, corner: 14, aspect: 0.8)
                                Text(memory.label).font(.caption).foregroundStyle(Theme.quiet)
                            }
                        }.accessibilityLabel(memory.label + "の自分の記録を見る")
                    }
                }
            }
            if !app.myHandle.isEmpty {
                ShareLink(item: API.inviteURL(app.myHandle), message: Text("Walkshakeで友達になろう")) {
                    Label("友達を誘う", systemImage: "square.and.arrow.up").font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 46).background(Theme.well, in: Capsule())
                }
            }
        }.buttonStyle(PressStyle()).padding(.horizontal, 16).padding(.bottom, 24)
    }
    private func metric(_ label: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.title3.bold())
            Text(label).font(.caption).foregroundStyle(Theme.quiet)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}
