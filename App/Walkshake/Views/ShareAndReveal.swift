import SwiftUI
import UIKit

/// 02 すれ違いのまとめ：新しくすれ違った人のアイコン（60・重ねる）・「新しいすれ違い」・人数（74）が数え上がる・これまで。
/// 下に「シェア」と「写真を見る」。タップで数え終わる。動きを減らす設定では数えない
struct RevealView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var count = 0
    @State private var shown = 0
    @State private var finished = false

    private var newOnes: [Person] { Array((app.home?.people ?? []).dropFirst(min(app.revealedCount, app.home?.people.count ?? 0))) }

    var body: some View {
        let list = newOnes
        VStack(alignment: .leading, spacing: 14) {
            Spacer()
            HStack(spacing: -12) {
                ForEach(Array(list.prefix(6).enumerated()), id: \.element.uid) { i, p in
                    Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 60)
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.black, lineWidth: 3))
                        .zIndex(Double(10 - i))
                        .opacity(i < shown ? 1 : 0)
                        .scaleEffect(i < shown ? 1 : 0.6)
                }
            }
            .padding(.leading, 10)
            H2("新しいすれ違い")
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("\(count)").font(.system(size: 74, weight: .bold)).kerning(-4.4).contentTransition(.numericText())
                Text("　人").font(.system(size: 15, weight: .medium))
            }
            Text("これまで \((app.me?.total ?? 0).formatted())人").font(.system(size: 15)).foregroundColor(Theme.quiet)
            Spacer()
            HStack(spacing: 8) {
                Btn("シェア", kind: .minor) { app.revealDone(); nav.push(.share) }
                Btn("写真を見る") { app.revealDone() }
            }
        }
        .padding(.horizontal, 21).padding(.top, 20).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .foregroundColor(Theme.text)
        .contentShape(Rectangle())
        .onTapGesture { finish(list.count) }
        .task { await run(list.count) }
    }

    private func finish(_ n: Int) {
        finished = true
        withAnimation(.easeOut(duration: 0.2)) { count = n; shown = n }
    }

    private func run(_ n: Int) async {
        if reduceMotion { finish(n); return }
        for i in 1...max(1, n) {
            if finished { return }
            try? await Task.sleep(nanoseconds: 185_000_000)
            if finished { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { count = min(i, n); shown = min(i, n) }
            haptic(i <= newOnes.count && newOnes[i - 1].times >= 2 ? .medium : .light)
        }
        finished = true
    }
}

/// 20 シェアカード：9:16・角丸23・自分の今日の1枚の上にロゴ・日付・今日の人数・これまで
struct ShareSheetView: View {
    @EnvironmentObject var app: AppModel
    @State private var photo: UIImage?
    @State private var image: UIImage?

    var body: some View {
        PageScreen(title: "シェアカード", scroll: false) {
            Spacer(minLength: 0)
            ShareCard(today: app.me?.today ?? app.home?.people.count ?? 0, total: app.me?.total ?? 0, photo: photo, scale: 1)
                .frame(maxWidth: 310)
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
        } bottom: {
            if let img = image {
                ShareLink(item: Image(uiImage: img), message: Text(API.inviteURL(app.myHandle).absoluteString),
                          preview: SharePreview("今日のすれ違い", image: Image(uiImage: img))) {
                    HStack(spacing: 8) { Icon(name: "share", size: 20); Text("シェアする") }
                        .font(.system(size: 15, weight: .semibold)).foregroundColor(Color(hex: 0x0A0A0A))
                        .frame(maxWidth: .infinity, minHeight: 49)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.text))
                }
            } else {
                Btn(kind: .primary, action: {}) { ProgressView().tint(.black) }.disabled(true)
            }
        }
        .task {
            if let id = app.me?.currentPost()?.id, let r = try? await URLSession.shared.data(from: API.imageURL(id)) { photo = UIImage(data: r.0) }
            image = Self.render(app, photo: photo)
        }
    }

    @MainActor
    static func render(_ app: AppModel, photo: UIImage?) -> UIImage? {
        let card = ShareCard(today: app.me?.today ?? 0, total: app.me?.total ?? 0, photo: photo, scale: 1080 / 310)
            .frame(width: 1080, height: 1920)
        let r = ImageRenderer(content: card)
        r.scale = 1
        return r.uiImage
    }
}

/// シェアカード本体（.poster）。scale で書き出し用に拡大する
struct ShareCard: View {
    let today: Int
    let total: Int
    let photo: UIImage?
    var scale: CGFloat = 1

    var body: some View {
        let s = scale
        ZStack(alignment: .topLeading) {
            if let p = photo { Image(uiImage: p).resizable().scaledToFill() } else { Color(hex: 0x111111) }
            LinearGradient(stops: [.init(color: .black.opacity(0.53), location: 0), .init(color: .black.opacity(0.07), location: 0.31), .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                Logo(width: 126 * s)
                Text(Date().formatted(.dateTime.month().day().locale(Locale(identifier: "ja_JP"))))
                    .font(.system(size: 13 * s)).padding(.top, 12 * s)
                Spacer(minLength: 0)
                Text("今日").font(.system(size: 13 * s))
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(today)").font(.system(size: 74 * s, weight: .bold)).kerning(-4.4 * s)
                    Text(" 人とすれ違った").font(.system(size: 15 * s, weight: .bold))
                }
                Text("これまで \(total.formatted())人").font(.system(size: 13 * s)).padding(.top, 15 * s)
            }
            .padding(24 * s)
            .foregroundColor(.white)
        }
        .aspectRatio(9.0 / 16.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 23 * s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23 * s, style: .continuous).strokeBorder(Color.white.opacity(0.13), lineWidth: 1 * s))
    }
}
