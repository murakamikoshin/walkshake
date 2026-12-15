import SwiftUI

/// 位置・方角・距離には結びつかない、すれ違った順の固定席。
struct EncounterOrbit: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let people: [Person]
    let posted: Set<String>
    private let seats: [CGPoint] = [
        .init(x: 0.21, y: 0.33), .init(x: 0.77, y: 0.65), .init(x: 0.65, y: 0.19),
        .init(x: 0.33, y: 0.81), .init(x: 0.1, y: 0.69), .init(x: 0.9, y: 0.27),
    ]
    private var active: Bool {
        !reduceMotion && !app.paused && app.locationStatus != .denied && app.locationStatus != .restricted
    }
    private var visible: [Person] {
        Array(people.sorted { $0.first == $1.first ? $0.uid < $1.uid : $0.first < $1.first }.prefix(seats.count))
    }
    var body: some View {
        VStack(spacing: 0) {
            Button {
                nav.push(.encountersList)
            } label: {
                HStack(spacing: 6) {
                    Text("今日のすれ違い").font(.title3.bold())
                    Spacer()
                    Text("\(people.count)").font(.headline.monospacedDigit())
                    Text("人").font(.footnote).foregroundStyle(Theme.quiet)
                    Icon(name: "right", size: 14)
                }.frame(minHeight: 48).contentShape(Rectangle())
            }.padding(.horizontal, 18)
            GeometryReader { box in
                ZStack {
                    field
                    Button {
                        nav.me()
                    } label: {
                        Avatar(uid: app.uid, name: app.name, iconv: app.me?.profile.iconv ?? 0, size: 64)
                            .padding(4).overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                    }.accessibilityLabel("自分の記録を見る")
                    ForEach(Array(visible.enumerated()), id: \.element.id) { i, p in
                        person(p, hasPhoto: posted.contains(p.uid))
                            .position(x: seats[i].x * box.size.width, y: seats[i].y * box.size.height)
                    }
                }.frame(width: box.size.width, height: box.size.height)
            }.frame(height: 222)
            if people.isEmpty {
                Button {
                    nav.push(.near)
                } label: {
                    HStack(spacing: 6) {
                        Icon(name: "near", size: 17).foregroundColor(Theme.acc)
                        Text("近くの人と試す").font(.footnote.weight(.medium))
                    }.padding(.horizontal, 16).padding(.vertical, 9).background(Theme.well, in: Capsule()).frame(
                        minHeight: 44)
                }
            } else {
                Button {
                    nav.push(.encountersList)
                } label: {
                    HStack(spacing: 12) {
                        if !posted.isEmpty { Label("写真あり", systemImage: "circle").foregroundStyle(Theme.acc) }
                        if visible.contains(where: { $0.times > 1 }) {
                            Label("再会", systemImage: "arrow.counterclockwise")
                        }
                        if posted.isEmpty { Text("すれ違った人を見る").fontWeight(.medium) }
                        if people.count > seats.count { Text("ほか\(people.count - seats.count)人") }
                    }.font(.caption).foregroundStyle(Theme.bare).frame(minHeight: 44)
                }
            }
        }.buttonStyle(PressStyle()).padding(.bottom, 10)
    }

    private var field: some View {
        Rectangle().fill(
            RadialGradient(colors: [Color(hex: 0x064B35), .black], center: .center, startRadius: 0, endRadius: 188)
        )
        .overlay {
            ZStack {
                ForEach([56, 93, 133, 174, 220], id: \.self) { r in
                    Circle().stroke(Theme.acc.opacity(24 / Double(r)), lineWidth: 0.75)
                        .frame(width: CGFloat(2 * r), height: CGFloat(2 * r))
                }
                if active { Ripple() }
            }
        }
        .mask(
            LinearGradient(
                colors: [.clear, .black, .black, .black, .black, .clear], startPoint: .top, endPoint: .bottom)
        )
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func person(_ p: Person, hasPhoto: Bool) -> some View {
        Button {
            nav.push(hasPhoto ? .personRecord(p.uid) : .encountersList)
        } label: {
            Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 39)
                .padding(4).background(.black, in: Circle())
                .overlay(Circle().stroke(hasPhoto ? Theme.acc : Theme.outline, lineWidth: hasPhoto ? 2 : 1))
                .overlay(alignment: .bottomTrailing) {
                    if p.times > 1 {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.black).frame(width: 18, height: 18).background(.white, in: Circle())
                    }
                }
        }
        .accessibilityLabel(p.name + (p.times > 1 ? "、再会" : "") + (hasPhoto ? "、写真を見る" : "、一覧を見る"))
    }
}

private struct Ripple: View {
    @State private var expand = false
    var body: some View {
        Circle().stroke(Theme.acc, lineWidth: 0.7).frame(width: 80, height: 80)
            .scaleEffect(expand ? 3.3 : 1).opacity(expand ? 0 : 0.55)
            .onAppear { withAnimation(.easeOut(duration: 4.8).repeatForever(autoreverses: false)) { expand = true } }
    }
}

struct JournalView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    let journal: HomeJournal

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Spacer(minLength: 32)
            if journal.post != nil {
                Button {
                    nav.push(.record(app.recordDay))
                } label: {
                    Label("今日の記録", systemImage: "photo.on.rectangle").font(.title2.bold()).frame(minHeight: 44)
                }
            } else {
                Text("今日、すれ違う誰かへ。").font(.title2.bold())
                Text("「みんな」で、今日すれ違った人にも、これからすれ違う人にも届きます。")
                    .font(.footnote).fixedSize(horizontal: false, vertical: true)
            }
            Button {
                nav.take(app)
            } label: {
                Label(journal.post == nil ? "最初の1枚を撮る" : "写真を追加", systemImage: "camera")
                    .font(.subheadline.bold()).foregroundStyle(.black).padding(.horizontal, 17)
                    .frame(minHeight: 44).background(.white, in: Capsule())
            }
        }
        .padding(18).frame(maxWidth: .infinity, minHeight: 200, alignment: .bottomLeading)
        .background(
            LinearGradient(
                colors: [.clear, .black.opacity(0.5), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom)
        )
        .background {
            if let post = journal.post {
                PostImage(id: post.id, aspect: nil).accessibilityHidden(true)
            } else {
                Image(journal.cover).resizable().scaledToFill().accessibilityHidden(true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .buttonStyle(PressStyle()).padding(.horizontal, 16)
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
