import SwiftUI
import UIKit

/// 並び順から「新しい人」を推定せず、一覧と同じ今日の人数だけを知らせる。
struct RevealView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        if let home = app.todayHome, !home.people.isEmpty {
            VStack {
                HStack(spacing: 0) {
                    Button {
                        app.revealDone()
                        if nav.path.last != .encountersList { nav.push(.encountersList) }
                    } label: {
                        HStack(spacing: 10) {
                            CrossingMark().foregroundStyle(Theme.acc).frame(width: 24, height: 20)
                            Text("今日のすれ違い").font(.subheadline.weight(.semibold))
                            Spacer(minLength: 0)
                            Text("\(home.people.count)人").font(.headline.monospacedDigit())
                            Icon(name: "right", size: 13)
                        }.padding(.leading, 16).frame(minHeight: 52).contentShape(Rectangle())
                    }
                    .accessibilityHint("すれ違った人の一覧を開きます")
                    IconButton(name: "close", size: 16, label: "閉じる") { app.revealDone() }
                }
                .background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line))
                .shadow(color: .black.opacity(0.26), radius: 12, y: 4)
                .padding(.horizontal, 16).padding(.top, 54)
                Spacer()
            }
            .task(id: home.people.count) {
                do { try await Task.sleep(for: .seconds(voiceOver ? 10 : 4)) } catch { return }
                app.revealDone()
            }
        }
    }
}

/// 共有する情報は当日の集計だけ。写真・招待リンクの選択は画面を離れるか、
/// 本人・日本の日付・表紙・IDのいずれかが変わると破棄する。
struct ShareSheetView: View {
    @EnvironmentObject private var app: AppModel

    var body: some View {
        if let home = app.todayHome {
            let identity = ShareIdentity(app, day: home.day)
            DailyCardEditor(identity: identity, counts: DailyCounts(home))
                .id(identity)
        } else {
            PageScreen(title: "すれ違いカード") {
                Hint("今日のすれ違いを取得すると、カードを作れます。")
                Btn("再読み込み") { Task { await app.refreshAll() } }
            }
        }
    }
}

private struct ShareIdentity: Hashable {
    let account: String
    let day: String
    let cover: String?
    let handle: String

    @MainActor init(_ app: AppModel, day: String) {
        account = app.uid
        self.day = day
        let me = app.me?.profile.uid == app.uid ? app.me : nil
        cover = me?.currentPost()?.id
        handle = me?.profile.handle ?? ""
    }
}

private struct DailyCounts: Equatable {
    let total: Int
    let again: Int

    init(_ home: HomeData) {
        total = home.people.count
        again = home.people.filter { $0.times >= 2 }.count
    }
}

private struct CardInput: Equatable {
    let counts: DailyCounts
    let day: String
    let photoID: String?
}

private struct DailyCardEditor: View {
    @EnvironmentObject private var app: AppModel
    let identity: ShareIdentity
    let counts: DailyCounts
    @State private var includePhoto = false
    @State private var includeInvite = false
    @State private var output: (input: CardInput, bitmap: UIImage)?
    @State private var error: String?
    @State private var activity: CardActivity?

    private var input: CardInput {
        CardInput(counts: counts, day: identity.day, photoID: includePhoto ? identity.cover : nil)
    }
    private var bitmap: UIImage? { output?.input == input ? output?.bitmap : nil }

    var body: some View {
        GeometryReader { bounds in
            PageScreen(title: "すれ違いカード") {
                let width = min(276, max(158, (bounds.size.height - 336) * 9 / 16))
                preview.frame(width: width, height: width * 16 / 9)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line))
                    .frame(maxWidth: .infinity)
                controls
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.red) }
            } bottom: {
                Btn(action: share) {
                    Icon(name: "share", size: 20)
                    Text("シェアする")
                }.disabled(bitmap == nil)
            }
        }
        .task(id: input) { await render(input) }
        .sheet(item: $activity) { $0 }
    }

    @ViewBuilder private var preview: some View {
        if let bitmap {
            Image(uiImage: bitmap).resizable().scaledToFit()
                .accessibilityLabel("\(identity.day)、すれ違い\(counts.total)人、初めて\(counts.total - counts.again)人、再会\(counts.again)人")
        } else if error != nil {
            Button("再試行") { Task { await render(input) } }.frame(minHeight: 44)
        } else {
            ProgressView("作成中…").tint(Theme.acc)
        }
    }

    @ViewBuilder private var controls: some View {
        if identity.cover != nil || !identity.handle.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                if identity.cover != nil {
                    Toggle("自分の今日の写真を使う", isOn: $includePhoto).frame(minHeight: 44)
                }
                if !identity.handle.isEmpty {
                    Toggle("招待リンクを添える", isOn: $includeInvite).frame(minHeight: 44)
                }
            }
            .tint(Theme.toggleOn).font(.subheadline.weight(.medium))
            .padding(.horizontal, 15).padding(.vertical, 4)
            .background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
        }
        if includePhoto {
            Small("アプリ内の公開範囲にかかわらず、背景の写真も共有されます。")
        }
        if includeInvite {
            Small("招待リンクからあなたのID（@\(identity.handle)）が分かります。")
        }
        if !includePhoto && !includeInvite {
            Small("共有するのは日付と人数だけです。名前や場所は入りません。")
        }
    }

    @MainActor private func current(_ request: CardInput) -> Bool {
        guard let home = app.todayHome else { return false }
        return identity == ShareIdentity(app, day: home.day)
            && request.counts == DailyCounts(home) && request == input
    }

    @MainActor private func share() {
        guard current(input), let bitmap else { return }
        let invite = includeInvite && !identity.handle.isEmpty ? API.inviteURL(identity.handle) : nil
        activity = CardActivity(image: bitmap, invite: invite)
    }

    /// プレビュー用に描き直さず、共有する画像そのものを表示する。
    @MainActor private func render(_ request: CardInput) async {
        guard current(request), !Task.isCancelled else { return }
        output = nil
        error = nil
        var photo: UIImage?
        if let id = request.photoID {
            let data = try? await API.imageData(id)
            guard current(request), !Task.isCancelled else { return }
            guard let data, let image = UIImage(data: data) else {
                error = "写真を読み込めません。再試行するか、写真をオフにしてください。"
                return
            }
            photo = image
        }
        let card = DailyPoster(day: request.day, counts: request.counts, photo: photo)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.uiImage else {
            error = "カードを作れませんでした。もう一度お試しください。"
            return
        }
        output = (request, image)
    }
}

/// 個人情報を含むリンクは、選択したときだけ画像と別の項目として渡す。
private struct CardActivity: UIViewControllerRepresentable, Identifiable {
    let id = UUID()
    let image: UIImage
    let invite: URL?

    func makeUIViewController(context: Context) -> UIActivityViewController {
        var items: [Any] = [image]
        if let invite { items.append(invite) }
        return UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// 360 × 640 pt を3倍で書き出す。交差する線の形は日付だけで決まり、位置や経路は使わない。
private struct DailyPoster: View {
    let day: String
    let counts: DailyCounts
    let photo: UIImage?
    private let lilac = Color(hex: 0xC1B0FF)
    private let ink = Color(hex: 0x0B1012)

    private var dateLabel: String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 ? "\(parts[0])年\(parts[1])月\(parts[2])日" : day
    }

    var body: some View {
        ZStack {
            backdrop
            crossings.offset(y: -85)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Logo(width: 124)
                    Spacer()
                    Text(dateLabel).font(.system(size: 14, weight: .medium))
                }
                Spacer()
                Text("今日のすれ違い").font(.system(size: 21, weight: .bold))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(counts.total.formatted()).font(.system(size: 114, weight: .bold, design: .rounded))
                        .tracking(-4).lineLimit(1).minimumScaleFactor(0.38)
                    Text("人").font(.system(size: 32, weight: .bold)).fixedSize()
                }.frame(height: 123)
                Rectangle().fill(.white.opacity(0.24)).frame(height: 1).padding(.vertical, 18)
                HStack {
                    figure("初めて", count: counts.total - counts.again, color: Theme.acc)
                    Spacer()
                    figure("再会", count: counts.again, color: lilac)
                }
            }
            .foregroundStyle(.white).padding(.horizontal, 26).padding(.vertical, 54)
        }
        .frame(width: 360, height: 640).clipped()
    }

    @ViewBuilder private var backdrop: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill().frame(width: 360, height: 640).clipped()
                .overlay(LinearGradient(
                    colors: [.black.opacity(0.76), .black.opacity(0.12), .black.opacity(0.74), .black.opacity(0.96)],
                    startPoint: .top, endPoint: .bottom))
        } else {
            ink.overlay(RadialGradient(
                colors: [Color(hex: 0x184538), ink], center: UnitPoint(x: 0.75, y: 0.3),
                startRadius: 0, endRadius: 250))
        }
    }

    private func figure(_ label: String, count: Int, color: Color) -> some View {
        HStack(spacing: 7) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(label).font(.system(size: 15, weight: .medium))
            Text("\(count)人").font(.system(size: 18, weight: .bold))
        }.lineLimit(1).minimumScaleFactor(0.65)
    }

    private var crossings: some View {
        let bend = CGFloat(((Int(day.suffix(2)) ?? 0) * 3) % 7 - 3) * 6
        let green = CGPoint(x: 315, y: 32 + bend)
        let purple = CGPoint(x: 45, y: 32 - bend)
        let rising = strand(end: green, mirrored: false)
        let falling = strand(end: purple, mirrored: true)
        let stroke = StrokeStyle(lineWidth: photo == nil ? 22 : 9, lineCap: .round)
        return ZStack {
            falling.stroke(lilac, style: stroke)
            rising.stroke(ink.opacity(0.8), lineWidth: stroke.lineWidth + 8)
            rising.stroke(Theme.acc, style: stroke)
            dot(Theme.acc, at: green)
            dot(lilac, at: purple)
        }
        .frame(width: 360, height: 204)
    }

    private func strand(end: CGPoint, mirrored: Bool) -> Path {
        Path { path in
            path.move(to: CGPoint(x: mirrored ? 395 : -35, y: 167))
            path.addCurve(to: end, control1: CGPoint(x: mirrored ? 168 : 192, y: 244),
                          control2: CGPoint(x: mirrored ? 192 : 168, y: end.y - 14))
        }
    }

    private func dot(_ color: Color, at point: CGPoint) -> some View {
        Circle().fill(color).overlay(Circle().stroke(ink, lineWidth: 5))
            .frame(width: photo == nil ? 38 : 24, height: photo == nil ? 38 : 24)
            .position(point)
    }
}
