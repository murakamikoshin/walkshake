import PhotosUI
import SwiftUI

struct EventDetail: View {
    @State private var report: UIImage?
    @State private var stats: EventStats?
    let id: String
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var gallery: [EventImage] = []
    @State private var pick: PhotosPickerItem?
    @State private var preview: UIImage?
    @State private var pending = ""
    @State private var working = false
    @State private var offset = 0
    @State private var stamp = true
    @State private var showConfirm = false
    private var event: Gathering? { app.city?.events.first { $0.id == id } }
    var body: some View {
        PageScreen(title: "イベント") {
            if let e = event {
                banner(e)
                Text(e.begins.formatted() + " 〜 " + e.ends.formatted()).font(.footnote)
                Label(e.venue, systemImage: "mappin.and.ellipse")
                if !e.detail.isEmpty { Text(e.detail).font(.callout) }
                if !e.announcement.isEmpty {
                    Label(e.announcement, systemImage: "megaphone.fill").font(.callout).padding().background(
                        Theme.well, in: RoundedRectangle(cornerRadius: 14))
                }
                if e.joined == 1 {
                    if e.mine == 1 { owner(e) }
                    if !e.question.isEmpty { ballot(e) }
                    album(e)
                    if e.ends < Date() { summary(e) }
                    Button(e.mine == 1 ? "開催を取り消す" : "退出する", role: .destructive) {
                        pending = e.mine == 1 ? "cancel" : "leave"
                        showConfirm = true
                    }.frame(minHeight: 44)
                } else {
                    Btn(e.participants >= e.capacity ? "満員です" : "無料で参加") { act("join") }.disabled(
                        e.participants >= e.capacity || e.ends <= Date())
                }
                if e.mine == 0 {
                    Button("通報して非表示にする", role: .destructive) {
                        pending = "flag"
                        showConfirm = true
                    }.frame(minHeight: 44)
                }
            } else {
                Hint("イベントを取得できません。再読み込みしてください。")
            }
        }.disabled(working)
            .confirmationDialog(
                pending == "cancel"
                    ? "イベントと参加者の共有写真を削除しますか？" : (pending == "leave" ? "退出して自分の共有写真を削除しますか？" : "このイベントを通報しますか？"),
                isPresented: $showConfirm, titleVisibility: .visible
            ) {
                Button("実行する", role: .destructive) { act(pending) }
                Button("戻る", role: .cancel) {}
            }
            .onChange(of: pick) { _, p in
                preview = nil
                Task {
                    if let p, let data = try? await p.loadTransferable(type: Data.self), pick == p {
                        preview = UIImage(data: data)
                    }
                }
            }
            .refreshable { await refresh() }
            .task {
                while !Task.isCancelled {
                    await refresh()
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                }
            }
    }
    private func banner(_ e: Gathering) -> some View {
        ZStack(alignment: .bottomLeading) {
            Image(e.cover).resizable()
                .scaledToFill().frame(height: 192).frame(maxWidth: .infinity).clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 8) {
                Label((e.official == 1 ? "公式 · " : "") + e.phase, systemImage: e.badge).font(.caption.bold())
                    .foregroundStyle(Theme.acc)
                Text(e.title).font(.title2.bold()).lineLimit(2)
                Text("\(e.participants) / \(e.capacity)人　·　" + (e.lat == nil ? "招待限定" : "公開")).font(.footnote)
            }.padding(16)
        }.frame(height: 192).clipShape(RoundedRectangle(cornerRadius: 20))
    }
    @ViewBuilder private func owner(_ e: Gathering) -> some View {
        if let code = e.code, e.ends > Date() {
            DisclosureGroup("参加用QRと招待コード") {
                if let img = MyQRView.qr("walkshake-event:" + code) {
                    Image(uiImage: img).interpolation(.none).resizable().frame(width: 168, height: 168).padding()
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                }
                ShareLink(item: "Walkshake「" + e.title + "」の招待コード\n" + code + "\nマップ右上のQRから入力してください。") {
                    Label(code, systemImage: "square.and.arrow.up").padding()
                }
            }
            LabeledField(label: "主催者からのお知らせ", text: $message)
            Btn("お知らせを更新", kind: .outline) { act("announce", ["message": message]) }.disabled(message.isEmpty)
        }
    }
    @ViewBuilder private func ballot(_ e: Gathering) -> some View {
        BlockTitle(e.question)
        ForEach(0..<2, id: \.self) { i in
            Button {
                act("vote", ["vote": i])
            } label: {
                HStack {
                    Image(systemName: e.vote == i ? "checkmark.circle.fill" : "circle").foregroundStyle(Theme.acc)
                    Text(i == 0 ? e.choiceA : e.choiceB)
                    Spacer()
                    Text("\(i==0 ? e.votesA:e.votesB)票")
                }.padding().background(Theme.well, in: RoundedRectangle(cornerRadius: 14))
            }.disabled(e.begins > Date() || e.ends <= Date())
        }
    }
    @ViewBuilder private func album(_ e: Gathering) -> some View {
        BlockTitle("参加者のアルバム")
        Hint("このイベントの参加者だけが、終了後も見ることができます。「今日の記録」には投稿されません。")
        if e.begins <= Date() && Date() < e.ends {
            PhotosPicker(selection: $pick, matching: .images) {
                Label("写真を選ぶ", systemImage: "photo.badge.plus").padding(.vertical, 10)
            }
            if let preview {
                Image(uiImage: render(preview, e)).resizable().scaledToFit().frame(maxHeight: 320)
                Toggle("イベント名のスタンプ", isOn: $stamp).tint(Theme.acc)
                Btn("参加者に写真を共有") {
                    guard let data = render(preview, e).jpegData(compressionQuality: 0.72), data.count <= 375000 else {
                        toast("写真が大きすぎます")
                        return
                    }
                    offset = 0
                    act("photo", ["img": data.base64EncodedString()])
                }
                Btn("戻る", kind: .bare) {
                    pick = nil
                    self.preview = nil
                }
            }
        }
        ForEach(gallery) { p in
            if let data = Data(base64Encoded: p.img), let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16))
                if p.mine == 1 || e.mine == 1 {
                    Button("写真を削除", role: .destructive) { act("remove", ["photo": p.id]) }.frame(minHeight: 44)
                }
            }
        }
        HStack {
            if offset > 0 {
                Button("前の写真") {
                    offset = max(0, offset - 6)
                    Task { await loadPhotos() }
                }
            }
            Spacer()
            if gallery.count == 6 {
                Button("次の写真") {
                    offset += 6
                    Task { await loadPhotos() }
                }
            }
        }
    }
    private func render(_ photo: UIImage, _ e: Gathering) -> UIImage {
        let d = photo.size
        let ratio = 900 / max(d.width, d.height, 1)
        let size = CGSize(width: d.width * ratio, height: d.height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            photo.draw(in: CGRect(origin: .zero, size: size))
            if stamp {
                let style: [NSAttributedString.Key: Any] = [
                    .font: UIFont.boldSystemFont(ofSize: 22), .foregroundColor: UIColor.white,
                    .backgroundColor: UIColor.black.withAlphaComponent(0.65),
                ]
                (" " + e.title + " " as NSString).draw(
                    in: CGRect(x: 18, y: max(0, size.height - 52), width: max(1, size.width - 36), height: 35),
                    withAttributes: style)
            }
        }
    }
    @ViewBuilder private func summary(_ e: Gathering) -> some View {
        BlockTitle("イベントの記録")
        let label = "参加 \(e.participants)人 · 写真 \(e.photos)枚 · 投票 \(e.votesA+e.votesB)票"
        let extra = stats?.pairs.map { "\nすれ違い \($0)組 · 新しい友達 \(stats?.friends ?? 0)組" } ?? ""
        Text(label + extra).task(id: e.id) {
            stats = try? await Community.load("recap", EventStats.self, ["event": e.id])
        }
        Hint("10人以上のイベントでは参加者同士の開催中の記録を集計します。会場内に限りません。")
        if let report {
            let image = Image(uiImage: report)
            image.resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 18))
            ShareLink(item: image, preview: SharePreview(e.title, image: image)) {
                Label("画像をシェア", systemImage: "square.and.arrow.up")
            }
        } else {
            Btn("シェア用の画像を作る", kind: .outline) {
                let renderer = ImageRenderer(content: ReportCard(event: e, summary: label + extra))
                renderer.scale = 3
                report = renderer.uiImage
            }
        }
    }
    private func loadPhotos() async {
        guard event?.joined == 1 else {
            gallery = []
            return
        }
        let n = offset
        let data = try? await Community.load("gallery", GalleryPage.self, ["event": id, "offset": n])
        if n == offset { gallery = data?.rows ?? [] }
    }
    private func refresh() async {
        await app.loadCity()
        await loadPhotos()
    }
    private func act(_ op: String, _ values: [String: Any] = [:]) {
        guard !working else { return }
        working = true
        Task {
            defer { working = false }
            do {
                var fields = values
                fields["event"] = id
                _ = try await Community.request(op, fields)
                if op == "photo" {
                    preview = nil
                    pick = nil
                }
                if op == "join" { await app.refreshAll() }
                if op == "announce" { message = "" }
                if ["leave", "cancel", "flag"].contains(op) {
                    app.discardEvent(id)
                    await app.refreshAll()
                    await app.loadCity()
                    dismiss()
                    return
                }
                await refresh()
            } catch { toast(Community.message(error)) }
        }
    }
}

private struct ReportCard: View {
    let event: Gathering
    let summary: String
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Image(event.cover).resizable().scaledToFill().frame(width: 360, height: 450).clipped()
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 12) {
                Text("walkshake.").font(.system(size: 26, weight: .heavy, design: .rounded))
                Spacer()
                Label(event.begins.formatted(date: .numeric, time: .omitted), systemImage: event.badge).foregroundStyle(
                    Theme.acc)
                Text(event.title).font(.title.bold()).lineLimit(3)
                Text(summary).font(.system(size: 15, weight: .semibold)).lineSpacing(6)
            }.foregroundStyle(.white).padding(24)
        }.frame(width: 360, height: 450)
    }
}
