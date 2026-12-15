import SwiftUI
import UIKit

// MARK: - 画面の行き先（NavigationStack）

enum Route: Hashable {
    case connections(Int), event(String), host, joinEvent, encountersList
    case alerts, notices, near, friends, search, qr, scan, settings, permission, link, edit, places, share, ad
    case activity(String), record(String), personRecord(String)
}

enum MainTab { case home, map, encounters, friends, me }

/// 画面の切り替えをまとめる（押して進む画面・カメラ・写真）
@MainActor
final class Nav: ObservableObject {
    @Published var path: [Route] = []
    @Published var tab: MainTab = .home
    @Published var camera: CamMode?
    @Published var photo: PhotoZoom?

    func push(_ r: Route) { path.append(r) }
    func select(_ destination: MainTab) {
        path = []
        tab = destination
    }
    func home() { select(.home) }
    func me() { select(.me) }
    func take(_ app: AppModel) { camera = CamMode() }
}

struct CamMode: Identifiable { let id = UUID() }
struct PhotoZoom: Identifiable { let id: String }

// MARK: - アイコン（角丸30%）

struct Avatar: View {
    let uid: String
    let name: String
    var iconv: Int = 0
    var size: CGFloat = 38
    var friend = false   // 互換のため（枠は呼ぶ側で付ける）

    var body: some View {
        Group {
            if let u = API.iconURL(uid, v: iconv) {
                AsyncImage(url: u) { img in img.resizable().scaledToFill() } placeholder: { LetterIcon(name: name, size: size) }
            } else {
                LetterIcon(name: name, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// サーバーの写真
struct PostImage: View {
    let id: String
    var corner: CGFloat = 0
    /// 幅/高さ。nil は枠いっぱい
    var aspect: CGFloat? = 1

    var body: some View {
        Group {
            if let a = aspect {
                Color.clear.aspectRatio(a, contentMode: .fit).overlay { image }
            } else {
                Color.clear.overlay { image }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .contentShape(Rectangle())
    }

    private var image: some View { RecordImage(id: id) }
}

/// 画像リクエストに本人確認用のヘッダーを付ける。URLに認証情報を入れない。
struct RecordImage: View {
    let id: String
    var fit = false
    @State private var image: UIImage?
    @State private var loadedID: String?
    @State private var retry = 0

    var body: some View {
        Group {
            if loadedID == id, let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else if loadedID == id {
                Button { retry += 1 } label: {
                    Image(systemName: "arrow.clockwise").frame(minWidth: 44, minHeight: 44)
                }.accessibilityLabel("写真を再読み込み")
            } else {
                Theme.well.overlay { ProgressView().controlSize(.small) }
            }
        }
        .task(id: id + "-\(retry)") {
            loadedID = nil
            let data = try? await API.imageData(id)
            guard !Task.isCancelled else { return }
            image = data.flatMap { UIImage(data: $0) }
            loadedID = id
        }
    }
}

let reactionEmojis = ["👏", "😍", "😂", "🥹", "🔥", "😮"]

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

/// いいねをダブルタップしたときのハート（.burst：0.8秒で出て消える）
struct Burst: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var on: Bool
    @State private var phase = 0
    var body: some View {
        Icon(name: "heart.fill", size: 92).foregroundColor(.white)
            .shadow(color: .black.opacity(0.25), radius: 15, y: 2)
            .scaleEffect(phase == 0 ? 0.5 : (phase == 1 ? 1.12 : 1))
            .opacity(phase == 0 || phase == 3 ? 0 : 1)
            .allowsHitTesting(false)
            .onChange(of: on) { _, v in
                guard v else { return }
                if reduceMotion {
                    phase = 2
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { on = false; phase = 0 }
                    return
                }
                phase = 0
                withAnimation(.easeOut(duration: 0.24)) { phase = 1 }
                withAnimation(.easeInOut(duration: 0.36).delay(0.24)) { phase = 2 }
                withAnimation(.easeIn(duration: 0.2).delay(0.6)) { phase = 3 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.86) { on = false; phase = 0 }
            }
    }
}

// MARK: - シート

/// リアクション（6種類）
struct ReactionSheet: View {
    let current: String?
    let pick: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(title: "リアクション") {
            HStack(spacing: 0) {
                ForEach(reactionEmojis, id: \.self) { e in
                    Button { pick(current == e ? nil : e); dismiss() } label: {
                        Text(e).font(.system(size: 28)).frame(minWidth: 44, minHeight: 54)
                            .background(Circle().fill(current == e ? Color.white.opacity(0.14) : .clear))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("リアクション \(e)")
                }
            }
        }
        .fitSheet()
    }
}

/// 「今日の24時まで」：写真はいつまで見られる？
struct LimitSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SheetBox(title: "写真はいつまで見られる？") {
            Hint("今日すれ違った人の写真は、すれ違う前の分も、その後の追加分も、今日の24時まで見られます。日本時間の午前0時に切り替わります。")
            Spacer().frame(height: 22)
            Text("友達の写真は、すれ違わない日も届きます。").font(.system(size: 15, weight: .medium))
            Btn("閉じる") { dismiss() }.padding(.top, 10)
        }
        .fitSheet()
    }
}

/// 投稿の「…」：非表示・ブロック・通報
struct PostMenuSheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    let uid: String
    let name: String
    let postID: String?
    var onDone: () -> Void = {}
    @State private var step = 0   // 0 メニュー / 1 ブロック / 2 通報
    @State private var reason = "写真の無断投稿"
    private let reasons = ["写真の無断投稿", "いやがらせ", "不快", "連絡先", "出会いの誘い", "なりすまし", "その他"]

    var body: some View {
        Group {
            switch step {
            case 1:
                SheetBox(title: "ブロックしますか？") {
                    Hint("この人と今後すれ違わなくなります。相手には通知されません。")
                    Btn("ブロックする", kind: .sheetMinorRed) { app.block(uid); toast("ブロックしました"); done() }.padding(.top, 10)
                }
            case 2:
                SheetBox(title: "通報の理由") {
                    Menu {
                        Picker("通報の理由", selection: $reason) { ForEach(reasons, id: \.self) { Text($0).tag($0) } }
                    } label: {
                        HStack {
                            Text(reason).font(.body).foregroundColor(.white)
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
                        }
                        .padding(.horizontal, 15).frame(minHeight: 52)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.sheetWell))
                    }
                    Hint("写真とすれ違った日時を保存し、相手をブロックします。相手には通知されません。").padding(.top, 8)
                    Btn("通報してブロック", kind: .sheetMinorRed) { app.report(uid, post: postID, reason: reason); toast("通報とブロックが完了しました"); done() }.padding(.top, 10)
                }
            default:
                SheetBox(title: "\(name)の投稿") {
                    VStack(spacing: 0) {
                        menuRow("eye", "この人の投稿を非表示") { app.mute(uid); toast("非表示にしました"); done() }
                        Rectangle().fill(Theme.divider).frame(height: 1)
                        menuRow("stop", "ブロック") { withAnimation { step = 1 } }
                        Rectangle().fill(Theme.divider).frame(height: 1)
                        menuRow("flag", "通報") { withAnimation { step = 2 } }
                    }
                }
            }
        }
        .fitSheet()
    }

    private func menuRow(_ icon: String, _ t: String, _ a: @escaping () -> Void) -> some View {
        Button(action: a) {
            HStack(spacing: 10) {
                Icon(name: icon, size: 21)
                Text(t).font(.subheadline.weight(.semibold))
                Spacer()
                Icon(name: "right", size: 16)
            }
            .frame(minHeight: 55).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
    }

    private func done() { dismiss(); onDone() }
}

/// 友達へのコメント（本人にだけ届く）
struct CommentSheet: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    let post: Post
    @State private var text = ""
    @State private var sending = false
    @FocusState private var focus: Bool

    var body: some View {
        SheetBox(title: "\(post.name)にコメント") {
            Hint("本人にだけ届きます。")
            Spacer().frame(height: 22)
            TextField("", text: $text, prompt: Text("コメントを書く").foregroundColor(Color(white: 0.45)))
                .font(.body).focused($focus).submitLabel(.send).onSubmit(send)
                .padding(.horizontal, 15).frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.sheetWell))
                .onChange(of: text) { _, v in if v.count > 100 { text = String(v.prefix(100)) } }
            Btn("送る") { send() }.padding(.top, 10).disabled(sending)
        }
        .fitSheet()
        .onAppear { focus = true }
    }

    private func send() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { toast("コメントを入力してください"); return }
        sending = true
        Task {
            if let e = await app.comment(post, t) { toast(e) } else { toast("コメントを送りました"); dismiss() }
            sending = false
        }
    }
}

// MARK: - スポンサー枠（.wrap > small + .art + 行）

/// 広告の枠（本物の広告はAdMobを入れるときにここへ差し込む。見本の写真は入れない）
struct AdCard: View {
    @State private var info = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Small("スポンサー")
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color(hex: 0x121315))
                .frame(height: 250).padding(.vertical, 12)
            HStack {
                Text("広告").font(.system(size: 15, weight: .bold))
                Spacer()
                Button("広告について") { info = true }.font(.system(size: 13)).foregroundColor(Theme.quiet).frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 36)
        .sheet(isPresented: $info) {
            SheetBox(title: "広告について") { Hint("Walkshakeの運営のための広告です。広告に位置やすれ違いの情報は使いません。") }.fitSheet()
        }
    }
}

let prefectures = ["北海道", "青森", "岩手", "宮城", "秋田", "山形", "福島", "茨城", "栃木", "群馬", "埼玉", "千葉", "東京", "神奈川", "新潟", "富山", "石川", "福井", "山梨", "長野", "岐阜", "静岡", "愛知", "三重", "滋賀", "京都", "大阪", "兵庫", "奈良", "和歌山", "鳥取", "島根", "岡山", "広島", "山口", "徳島", "香川", "愛媛", "高知", "福岡", "佐賀", "長崎", "熊本", "大分", "宮崎", "鹿児島", "沖縄"]
