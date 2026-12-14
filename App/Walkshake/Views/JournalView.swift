import SwiftUI

/// すれ違いもフィードも空の日。背景写真は撮影ボタンの装飾だけに使う。
struct JournalView: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    let journal: HomeJournal

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(journal.dateLabel).font(.headline)
                Spacer(minLength: 4)
                Button { nav.select(.encounters) } label: {
                    HStack(spacing: 5) {
                        Text("すれ違い 0人").font(.footnote.weight(.medium))
                        Icon(name: "right", size: 15)
                    }
                    .frame(minHeight: 44)
                }
                .foregroundColor(Theme.quiet)
                .accessibilityLabel("今日のすれ違いは0人。一覧を見る")
            }
            .padding(.bottom, 6)
            if let post = journal.post {
                JournalPhoto(id: post.id, label: "今日の1枚", corner: 24)
                    .overlay(alignment: .bottom) {
                        HStack {
                            Text("今日の1枚").font(.headline)
                            Spacer()
                            Button { nav.push(.activity(post.id)) } label: {
                                HStack(spacing: 4) {
                                    Text("反応を見る").font(.footnote.weight(.semibold))
                                    Icon(name: "right", size: 16)
                                }
                                .frame(minHeight: 44)
                            }
                        }
                        .padding(.horizontal, 18).padding(.top, 36).padding(.bottom, 8)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                JournalCover(asset: journal.cover) { nav.take(app) }
            }
            HStack(spacing: 8) {
                Button { nav.take(app, story: true) } label: { shortcut("plus", "ストーリー") }
                    .accessibilityLabel("ストーリーを撮る")
                Button { nav.push(.near) } label: { shortcut("near", "近くの人と") }
                if app.myHandle.isEmpty {
                    Button { nav.select(.friends) } label: { shortcut("group", "友達を探す") }
                } else {
                    ShareLink(item: API.inviteURL(app.myHandle), message: Text("Walkshakeで友達になろう")) {
                        shortcut("share", "友達を誘う")
                    }
                }
            }
            .padding(.vertical, 18)
            if !journal.memories.isEmpty {
                Divider().overlay(Theme.line)
                Text("あの日の写真").font(.headline).padding(.vertical, 16)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)) {
                    ForEach(journal.memories) { memory in
                        VStack(spacing: 7) {
                            JournalPhoto(id: memory.id, label: memory.label, corner: 14)
                            Text(memory.label).font(.caption).foregroundColor(Theme.quiet)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, 16).padding(.bottom, 24)
    }

    private func shortcut(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 8) {
            Icon(name: icon, size: 22)
                .frame(width: 48, height: 48)
                .background(Theme.well, in: Circle())
            Text(title).font(.caption.weight(.medium))
        }
        .frame(maxWidth: .infinity).contentShape(Rectangle())
    }
}

private struct JournalCover: View {
    let asset: String
    let take: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        Color.clear.aspectRatio(4.0 / 5.0, contentMode: .fit)
            .overlay {
                Image(asset).resizable().scaledToFill()
                    .scaleEffect(!reduceMotion && drift ? 1.045 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 14).repeatForever(autoreverses: true), value: drift)
                    .accessibilityHidden(true)
            }
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.04), .black.opacity(0.80)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 20) {
                    Text("今日は、どこへ行こう。")
                        .font(.system(size: 26, weight: .bold)).minimumScaleFactor(0.75).lineLimit(1)
                        .shadow(color: .black.opacity(0.4), radius: 5, y: 1)
                    Btn(action: take) { Icon(name: "camera", size: 21); Text("今日の1枚を撮る") }
                }
                .padding(20)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onAppear { drift = true }
    }
}

/// 本人の写真が取得できない場合は、別の写真を載せずにその場で再試行できるようにする。
private struct JournalPhoto: View {
    @EnvironmentObject private var nav: Nav
    let id: String
    let label: String
    let corner: CGFloat
    @State private var attempt = 0

    var body: some View {
        Theme.well.aspectRatio(4.0 / 5.0, contentMode: .fit)
            .overlay {
                AsyncImage(url: API.imageURL(id)) { phase in
                    switch phase {
                    case .success(let image):
                        Button { nav.photo = PhotoZoom(id: id) } label: {
                            Color.clear.overlay { image.resizable().scaledToFill() }.contentShape(Rectangle())
                        }
                        .accessibilityLabel("\(label)の写真を拡大")
                    case .failure:
                        Button("再読み込み") { attempt += 1 }
                            .font(.footnote.weight(.semibold)).frame(minHeight: 44)
                    default: ProgressView().tint(Theme.text)
                    }
                }
                .id(id + "-\(attempt)")
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}
