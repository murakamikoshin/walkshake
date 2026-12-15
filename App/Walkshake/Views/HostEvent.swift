import MapKit
import StoreKit
import SwiftUI

struct HostEvent: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var name = ""
    @State private var venue = ""
    @State private var detail = ""
    @State private var question = ""
    @State private var first = ""
    @State private var second = ""
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(7200)
    @State private var listed = false
    @State private var busy = false
    @State private var confirm = false
    @State private var pin: CLLocationCoordinate2D?
    @State private var badge = "star"
    @State private var cover = "HomeEvening"
    @State private var products: [Product] = []
    @State private var choice = ""
    @State private var pending: StoreKit.Transaction?
    private let prefix = "com.koshin.walkshake.event."
    private let limits = ["mini": 30, "light": 100, "standard": 500, "premium": 2000]
    private var selected: Product? { products.first { $0.id == choice } }
    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !venue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 60 && venue.count <= 90
            && detail.count <= 500 && end > start && end > Date() && start > Date().addingTimeInterval(-3540)
            && end.timeIntervalSince(start) <= 604800 && (!listed || pin != nil)
            && ((question + first + second).isEmpty
                || (!question.isEmpty && !first.isEmpty && !second.isEmpty && first != second))
    }
    private var options: some View {
        VStack(alignment: .leading, spacing: 12) {
            BlockTitle("開催枠を選ぶ")
            if app.city?.trial == true { option("初回無料 · 30人", "") }
            ForEach(products, id: \.id) { p in
                let key = String(p.id.dropFirst(prefix.count))
                option("\(limits[key] ?? 0)人まで · " + p.displayPrice, p.id)
            }
            if products.isEmpty { Hint("有料の開催枠は現在利用できません。参加は無料です。") }
            Hint("主催者を含む人数です。1回の購入で1イベントを開催できます。")
        }
    }
    private func option(_ label: String, _ id: String) -> some View {
        Button {
            choice = id
        } label: {
            HStack {
                Text(label)
                Spacer()
                Image(systemName: choice == id ? "checkmark.circle.fill" : "circle").foregroundStyle(Theme.acc)
            }.padding().background(Theme.well, in: RoundedRectangle(cornerRadius: 16))
        }
    }
    var body: some View {
        PageScreen(title: "イベントを開く") {
            LabeledField(label: "イベント名", text: $name)
            LabeledField(label: "会場名", text: $venue)
            LabeledField(label: "説明（任意）", text: $detail)
            DatePicker("開始", selection: $start)
            DatePicker("終了", selection: $end)
            Toggle("公開マップに掲載", isOn: $listed).tint(Theme.acc)
            if listed {
                Hint("公開する会場を地図でタップ。会場名とピンは全ユーザーに表示されます。")
                MapReader { proxy in
                    Map {
                        if let pin { Marker(venue, coordinate: pin).tint(Theme.acc) }
                    }.frame(height: 245).clipShape(RoundedRectangle(cornerRadius: 18))
                        .onTapGesture { pt in pin = proxy.convert(pt, from: .local) }
                }
            } else {
                Hint("招待コードを受け取った人だけが参加できます。地図にピンは表示されません。")
            }
            BlockTitle("カバー")
            HStack {
                ForEach(["HomeMorning", "HomeDay", "HomeEvening", "HomeNight"], id: \.self) { asset in
                    Button {
                        cover = asset
                    } label: {
                        Image(asset).resizable().scaledToFill().frame(width: 62, height: 64).clipShape(
                            RoundedRectangle(cornerRadius: 12)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12).stroke(cover == asset ? Theme.acc : .clear, lineWidth: 3)
                        )
                    }.accessibilityLabel(
                        ["HomeMorning": "朝", "HomeDay": "昼", "HomeEvening": "夕方", "HomeNight": "夜"][asset] ?? "カバー")
                }
            }
            BlockTitle("参加バッジ")
            HStack {
                ForEach(["star", "music.note", "leaf", "camera", "heart"], id: \.self) { key in
                    Button {
                        badge = key
                    } label: {
                        Image(systemName: key).frame(width: 48, height: 48).background(
                            badge == key ? Theme.acc : Theme.well, in: Circle()
                        ).foregroundStyle(badge == key ? Color.black : .white)
                    }.accessibilityLabel(key)
                }
            }
            BlockTitle("二択投票（任意）")
            LabeledField(label: "質問", text: $question)
            if !question.isEmpty || !first.isEmpty || !second.isEmpty {
                LabeledField(label: "選択肢 A", text: $first)
                LabeledField(label: "選択肢 B", text: $second)
            }
            if let pending {
                Hint("未完了の購入があります。開催内容を確認して再送してください。")
                Btn("購入済みの開催枠を使う") { submit(pending) }.disabled(!valid || busy)
            } else {
                options
                Btn(busy ? "確認中…" : (choice.isEmpty ? "無料で開催する" : "購入して開催する")) { confirm = true }
                    .disabled(busy || !valid || (choice.isEmpty ? app.city?.trial != true : selected == nil))
            }
        }.disabled(busy).interactiveDismissDisabled(busy)
            .confirmationDialog("この内容で開催しますか？", isPresented: $confirm, titleVisibility: .visible) {
                Button(selected.map { "購入する · " + $0.displayPrice } ?? "無料で開催") { submit(nil) }
                Button("戻る", role: .cancel) {}
            } message: {
                Text(listed ? "会場とイベント情報が地図に公開されます。" : "招待コード限定のイベントを作成します。")
            }
            .task {
                await app.loadCity()
                for await result in StoreKit.Transaction.unfinished {
                    if case .verified(let t) = result, t.productID.hasPrefix(prefix),
                        t.appAccountToken == UUID(uuidString: app.uid)
                    {
                        pending = t
                        break
                    }
                }
                if app.city?.paid == true {
                    products =
                        (try? await Product.products(for: limits.keys.map { prefix + $0 }))?.sorted {
                            $0.price < $1.price
                        } ?? []
                    if app.city?.trial == false { choice = products.first?.id ?? "" }
                }
            }
    }
    private func submit(_ previous: StoreKit.Transaction?) {
        guard let account = UUID(uuidString: app.uid), valid, !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            var transaction = previous
            do {
                if transaction == nil, let selected {
                    switch try await selected.purchase(options: [.appAccountToken(account)]) {
                    case .success(.verified(let t)):
                        transaction = t
                        pending = t
                    case .pending:
                        toast("購入の承認待ちです")
                        return
                    case .userCancelled: return
                    default:
                        toast("購入を確認できませんでした")
                        return
                    }
                }
                var body: [String: Any] = [
                    "cover": cover, "title": name, "venue": venue, "detail": detail,
                    "start": Int(start.timeIntervalSince1970),
                    "end": Int(end.timeIntervalSince1970), "listed": listed, "badge": badge, "question": question,
                    "a": first, "b": second,
                ]
                if listed, let pin {
                    body["lat"] = pin.latitude
                    body["lon"] = pin.longitude
                }
                if let transaction { body["transaction"] = String(transaction.id) }
                let result = try await Community.request("host", body)
                guard let id = result["id"] as? String else {
                    toast("開催を確認できませんでした")
                    return
                }
                await transaction?.finish()
                pending = nil
                await app.refreshAll()
                await app.loadCity()
                if nav.path.last == .host {
                    nav.path.removeLast()
                    nav.push(.event(id))
                }
            } catch { toast(Community.message(error)) }
        }
    }
}

struct JoinEvent: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var code = ""
    @State private var scanning = false
    @State private var busy = false
    var body: some View {
        PageScreen(title: "招待から参加") {
            LabeledField(label: "招待コード", text: $code)
            Btn("QRコードを読む", kind: .outline) { scanning.toggle() }
            if scanning {
                QRScanView { value in
                    if value.hasPrefix("walkshake-event:") {
                        code = String(value.dropFirst("walkshake-event:".count))
                        scanning = false
                    }
                }.frame(height: 260).clipShape(RoundedRectangle(cornerRadius: 20))
            }
            Hint("参加は無料です。参加者だけの写真や投票が見られます。")
            Btn("参加する") {
                busy = true
                Task {
                    defer { busy = false }
                    do {
                        let reply = try await Community.request(
                            "join", ["code": code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()])
                        if let id = reply["id"] as? String {
                            await app.refreshAll()
                            await app.loadCity()
                            if nav.path.last == .joinEvent {
                                nav.path.removeLast()
                                nav.push(.event(id))
                            }
                        }
                    } catch { toast(Community.message(error)) }
                }
            }.disabled(code.isEmpty || busy)
        }
    }
}
