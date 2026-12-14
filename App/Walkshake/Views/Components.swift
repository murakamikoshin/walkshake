import SwiftUI
import UIKit

/// アイコン：写真を設定していればそれ、なければ名前の頭文字。友達は緑の枠と右下の人マーク
struct Avatar: View {
    let uid: String
    let name: String
    var iconv: Int = 0
    var size: CGFloat = 44
    var friend = false

    var body: some View {
        let r = size * 0.3
        ZStack {
            if let u = API.iconURL(uid, v: iconv) {
                AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { LetterIcon(name: name, size: size) }
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            } else {
                LetterIcon(name: name, size: size)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if friend && size >= 30 {
                Image(systemName: "person.fill").font(.system(size: max(8, size * 0.16), weight: .bold)).foregroundColor(.black)
                    .padding(max(2, size * 0.05)).background(Circle().fill(Theme.acc)).offset(x: size * 0.08, y: size * 0.08)
            }
        }
        .accessibilityHidden(true)
    }
}

/// サーバーの写真（正方形）
struct PostImage: View {
    let id: String
    var corner: CGFloat = 0
    /// 幅/高さ。今日の1枚は4:5、ストーリーは9:16、一覧のマスは1:1（はみ出た所は切る）
    var aspect: CGFloat = 1

    var body: some View {
        Color.clear
            .aspectRatio(aspect, contentMode: .fit)
            .overlay {
                AsyncImage(url: API.imageURL(id), transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    switch phase {
                    case .success(let img): img.resizable().scaledToFill()
                    case .failure: Theme.s1.overlay(Image(systemName: "photo").foregroundColor(Theme.mute))
                    default: Theme.s1.overlay(ProgressView().tint(Theme.mute))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .contentShape(Rectangle())
    }
}

/// 「2回目」「3回目」「4回目+」の白い小札（初めての人には出さない）
struct TimesChip: View {
    let times: Int
    var body: some View {
        if times >= 2 {
            Text(times <= 3 ? "\(times)回目" : "4回目+").font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 7).padding(.vertical, 2).background(Theme.ink).foregroundColor(.black).clipShape(Capsule())
        }
    }
}

/// 6種類のリアクション（文字は打てない）
let reactionEmojis = ["😂", "😍", "🔥", "👏", "😮", "🥹"]

struct ReactionBar: View {
    let current: String?
    let pick: (String?) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(reactionEmojis, id: \.self) { e in
                Button { pick(current == e ? nil : e) } label: {
                    Text(e).font(.system(size: 28)).frame(width: 48, height: 48)
                        .background(Circle().fill(current == e ? Theme.ink.opacity(0.25) : Color.clear))
                }
                .accessibilityLabel("リアクション \(e)")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Capsule().fill(Theme.s2))
    }
}

/// 投稿・ストーリーの「…」：見ないようにする／ブロック（今後すれ違わない）／通報（相手には伝わらない）
struct PostMenu: View {
    @EnvironmentObject var app: AppModel
    let uid: String
    let name: String
    let postID: String?
    var onDone: () -> Void = {}
    @State private var confirmBlock = false
    @State private var reporting = false

    var body: some View {
        Menu {
            Button { app.mute(uid); onDone() } label: { Label("\(name)を見ないようにする", systemImage: "eye.slash") }
            Button(role: .destructive) { confirmBlock = true } label: { Label("ブロック（今後すれ違わない）", systemImage: "hand.raised") }
            Button(role: .destructive) { reporting = true } label: { Label("通報", systemImage: "exclamationmark.bubble") }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .bold)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("\(name)のメニュー")
        .confirmationDialog("\(name)をブロックすると、今後すれ違わない。相手には伝わらない", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("ブロック", role: .destructive) { app.block(uid); onDone() }
        }
        .confirmationDialog("通報の理由", isPresented: $reporting, titleVisibility: .visible) {
            ForEach(["人が写っている", "いやがらせ・不快", "連絡先・出会いの誘い", "なりすまし", "その他"], id: \.self) { r in
                Button(r, role: .destructive) { app.report(uid, post: postID, reason: r); onDone() }
            }
        } message: { Text("相手には伝わらない。写真とすれ違った日時を保存して、ブロックもする") }
    }
}

/// 下から出る短い知らせ
struct Toast: ViewModifier {
    @Binding var text: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let t = text {
                Text(t).font(.system(size: 14, weight: .bold)).padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Theme.s2).foregroundColor(Theme.ink).clipShape(Capsule()).padding(.bottom, 110)
                    .transition(.opacity)
                    .task { try? await Task.sleep(nanoseconds: 2_000_000_000); withAnimation { text = nil } }
            }
        }
    }
}

extension View {
    func toast(_ t: Binding<String?>) -> some View { modifier(Toast(text: t)) }
}

/// 広告の枠（配信前にAdMobのネイティブ広告に差し替える）
struct AdCard: View {
    var tall = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 10).fill(Theme.s2).frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("スポンサー").font(.system(size: 14, weight: .bold))
                    Text("広告").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.mute)
                }
                Spacer()
                Image(systemName: "info.circle").foregroundColor(Theme.mute).accessibilityLabel("広告について")
            }
            .padding(.horizontal, 16)
            Rectangle().fill(Theme.s1).aspectRatio(tall ? 0.6 : 1, contentMode: .fit)
                .overlay(Text("広告").font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.mute))
        }
        .padding(.vertical, 12)
    }
}

/// 設定などで使う行
struct RowLink<Dest: View>: View {
    let icon: String
    let title: String
    var value: String? = nil
    @ViewBuilder let dest: () -> Dest
    var body: some View {
        NavigationLink(destination: dest) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 24).foregroundColor(Theme.mute)
                Text(title).font(.system(size: 15, weight: .semibold))
                Spacer()
                if let v = value { Text(v).font(.system(size: 13)).foregroundColor(Theme.mute) }
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.mute)
            }
            .padding(.horizontal, 16).frame(minHeight: 52).contentShape(Rectangle())
        }
        .foregroundColor(Theme.ink)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(spacing: 0) { content() }.background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

extension Date {
    /// 投稿の「あとN時間」
    func leftOf(hours: Double) -> String {
        let s = Int(addingTimeInterval(hours * 3600).timeIntervalSinceNow)
        if s <= 0 { return "まもなく消える" }
        if s < 3600 { return "あと\(max(1, s / 60))分" }
        return "あと\(s / 3600)時間"
    }
}

let prefectures = ["北海道", "青森", "岩手", "宮城", "秋田", "山形", "福島", "茨城", "栃木", "群馬", "埼玉", "千葉", "東京", "神奈川", "新潟", "富山", "石川", "福井", "山梨", "長野", "岐阜", "静岡", "愛知", "三重", "滋賀", "京都", "大阪", "兵庫", "奈良", "和歌山", "鳥取", "島根", "岡山", "広島", "山口", "徳島", "香川", "愛媛", "高知", "福岡", "佐賀", "長崎", "熊本", "大分", "宮崎", "鹿児島", "沖縄"]
