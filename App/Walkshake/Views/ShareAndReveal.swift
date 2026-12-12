import SwiftUI
import UIKit

/// シェアカード（縦長）：今日の人数・すれ違った人のアイコン・自分の今日の1枚・招待リンク
struct ShareCard: View {
    let name: String
    let today: Int
    let total: Int
    let photo: UIImage?
    let people: [Person]
    let handle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            Logo(size: 64)
            Text(Date().formatted(.dateTime.year().month().day().locale(Locale(identifier: "ja_JP"))))
                .font(.system(size: 40, weight: .bold)).foregroundColor(Theme.mute)
            VStack(alignment: .leading, spacing: 4) {
                Text("今日").font(.system(size: 48, weight: .heavy)).foregroundColor(Theme.mute)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(today)").font(.system(size: 220, weight: .black))
                    Text("人とすれ違った").font(.system(size: 60, weight: .heavy))
                }
            }
            if let p = photo {
                Image(uiImage: p).resizable().scaledToFill().frame(width: 900, height: 900)
                    .clipShape(RoundedRectangle(cornerRadius: 60, style: .continuous))
            }
            HStack(spacing: -24) {
                ForEach(people.prefix(10)) { p in
                    LetterIcon(name: p.name, size: 120).overlay(RoundedRectangle(cornerRadius: 36, style: .continuous).stroke(Theme.bg, lineWidth: 8))
                }
                if people.count > 10 { Text("+\(people.count - 10)").font(.system(size: 48, weight: .heavy)).padding(.leading, 44) }
            }
            Spacer()
            HStack {
                Text("これまで \(total.formatted())人").font(.system(size: 44, weight: .heavy))
                Spacer()
                Text("@\(handle)").font(.system(size: 40, weight: .bold)).foregroundColor(Theme.mute)
            }
        }
        .padding(90)
        .frame(width: 1080, height: 1920, alignment: .topLeading)
        .background(Theme.bg)
        .foregroundColor(Theme.ink)
    }
}

struct ShareSheetView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        VStack(spacing: 18) {
            if let img = image {
                Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 18)).padding(.horizontal, 40)
                ShareLink(item: Image(uiImage: img), message: Text("Walkshakeで友達になろう \(API.inviteURL(app.myHandle).absoluteString)"),
                          preview: SharePreview("今日のすれ違い", image: Image(uiImage: img))) {
                    Text("シェアする").font(.system(size: 16, weight: .heavy)).frame(maxWidth: .infinity).frame(height: 54)
                        .background(Theme.ink).foregroundColor(.black).clipShape(Capsule())
                }
                .padding(.horizontal, 24)
            } else {
                ProgressView().tint(Theme.ink)
            }
            Button("閉じる") { dismiss() }.font(.system(size: 15, weight: .bold)).foregroundColor(Theme.mute)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg.ignoresSafeArea())
        .task { image = await Self.render(app) }
    }

    @MainActor
    static func render(_ app: AppModel) async -> UIImage? {
        var photo: UIImage?
        if let id = app.me?.todayPost?.id, let res = try? await URLSession.shared.data(from: API.imageURL(id)) { photo = UIImage(data: res.0) }
        let card = ShareCard(name: app.name, today: app.home?.people.count ?? app.me?.today ?? 0, total: app.me?.total ?? 0,
                             photo: photo, people: app.home?.people ?? [], handle: app.myHandle)
        let r = ImageRenderer(content: card)
        r.scale = 1
        return r.uiImage
    }
}

/// 開いたときの演出：たまっていた人のアイコンが左に詰めて重なって並び、ぽぽぽぽんと数えられる。
/// 10個並んだら残りは「+23」がカウントアップ。数え終わると「これまで」が増える。最後にシェアと閉じる
struct RevealView: View {
    @EnvironmentObject var app: AppModel
    @State private var shown = 0
    @State private var extra = 0
    @State private var total = 0
    @State private var done = false
    @State private var sharing = false

    private var people: [Person] { app.home?.people ?? [] }

    var body: some View {
        let newOnes = Array(people.dropFirst(min(app.revealedCount, people.count)))
        ZStack {
            Theme.bg.opacity(0.97).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 26) {
                Spacer()
                Text("すれ違った").font(.system(size: 18, weight: .bold)).foregroundColor(Theme.mute)
                HStack(spacing: -18) {
                    ForEach(Array(newOnes.prefix(10).enumerated()), id: \.element.uid) { i, p in
                        if i < shown {
                            Avatar(uid: p.uid, name: p.name, iconv: p.iconv, size: 64, friend: p.friend)
                                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.bg, lineWidth: 4))
                                .shadow(color: p.times >= 2 ? Theme.ink.opacity(0.7) : .clear, radius: 10)
                                .zIndex(Double(100 - i))
                                .transition(.scale(scale: 0.3).combined(with: .opacity))
                        }
                    }
                    if extra > 0 {
                        Text("+\(extra)").font(.system(size: 18, weight: .heavy)).padding(.horizontal, 12).frame(height: 40)
                            .background(Capsule().fill(Theme.ink)).foregroundColor(.black).padding(.leading, 28)
                    }
                }
                .frame(height: 72)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(min(shown, 10) + extra)").font(.system(size: 76, weight: .black)).contentTransition(.numericText())
                    Text("人").font(.system(size: 26, weight: .heavy))
                }
                Text("これまで \(total.formatted())人").font(.system(size: 17, weight: .bold)).foregroundColor(Theme.mute).contentTransition(.numericText())
                Spacer()
                if done {
                    HStack(spacing: 10) {
                        SecondaryButton(title: "シェア") { sharing = true }
                        PrimaryButton(title: "閉じる") { app.revealDone() }
                    }
                    .transition(.opacity)
                }
            }
            .padding(24)
        }
        .foregroundColor(Theme.ink)
        .contentShape(Rectangle())
        .onTapGesture { if !done { finish(newOnes.count) } }
        .sheet(isPresented: $sharing) { ShareSheetView() }
        .task { await run(newOnes) }
    }

    private func finish(_ n: Int) {
        withAnimation { shown = min(n, 10); extra = max(0, n - 10); total = app.me?.total ?? total; done = true }
    }

    private func run(_ list: [Person]) async {
        let before = max(0, (app.me?.total ?? 0) - list.count)
        total = before
        try? await Task.sleep(nanoseconds: 350_000_000)
        for (i, p) in list.prefix(10).enumerated() {
            if done { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) { shown = i + 1 }
            haptic(p.times >= 2 ? .heavy : .light)   // また会えた人は少し強く
            try? await Task.sleep(nanoseconds: 110_000_000)
        }
        if list.count > 10 {
            for k in 1...(list.count - 10) {
                if done { return }
                withAnimation { extra = k }
                try? await Task.sleep(nanoseconds: UInt64(max(15_000_000, 600_000_000 / (list.count - 10))))
            }
        }
        for k in stride(from: before, through: app.me?.total ?? before, by: max(1, list.count / 12)) {
            if done { return }
            withAnimation { total = k }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        withAnimation { total = app.me?.total ?? total; done = true }
    }
}
