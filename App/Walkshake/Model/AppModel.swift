import Foundation
import SwiftUI
import CoreLocation
import CoreBluetooth
import BackgroundTasks
import UserNotifications

/// 記録しない場所（家・実家・職場・学校・最寄り駅）。中心と半径は少しずらして保存する（円の空白から家を逆算されないように）
struct Zone: Codable, Identifiable, Equatable {
    var id = UUID()
    var label: String
    var lat: Double
    var lon: Double
    var radius: Double

    static func fuzzed(label: String, at c: CLLocationCoordinate2D, radius: Double = 300) -> Zone {
        let r = radius * Double.random(in: 1.15...1.5)
        let shift = radius * Double.random(in: 0.1...0.35), ang = Double.random(in: 0..<(2 * .pi))
        let dLat = shift * cos(ang) / 111_000, dLon = shift * sin(ang) / (111_000 * cos(c.latitude * .pi / 180))
        return Zone(label: label, lat: c.latitude + dLat, lon: c.longitude + dLon, radius: r)
    }

    func contains(_ c: CLLocationCoordinate2D) -> Bool {
        CLLocation(latitude: lat, longitude: lon).distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude)) <= radius
    }
}

/// 0.1 のログ用（すれ違いが起きたかの確認）
struct Encounter: Identifiable, Codable, Equatable {
    var id: String { other }
    let other: String
    var name: String
    var methods: [String]
    var first: Date
    var last: Date
    var times: Int
}

/// アプリ全体の状態。すれ違いの仕組み（Bluetooth・位置・近くの人と）と、サーバーのデータをまとめる
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()
    nonisolated static let syncTaskID = "com.koshin.walkshake.sync"

    private let ud = UserDefaults.standard

    // アカウント
    @Published var uid: String { didSet { ud.set(uid, forKey: "uid") } }
    @Published var key: String { didSet { ud.set(key, forKey: "key") } }
    @Published var name: String { didSet { ud.set(name, forKey: "name") } }
    @Published var onboarded: Bool { didSet { ud.set(onboarded, forKey: "onboarded") } }
    @Published var registered: Bool { didSet { ud.set(registered, forKey: "registered") } }

    // 設定
    @Published var paused: Bool { didSet { ud.set(paused, forKey: "paused"); paused ? stopEngines() : startEnginesIfReady() } }
    @Published var powerSave: Bool { didSet { ud.set(powerSave, forKey: "powerSave"); if started { loc.start(highAccuracy: !powerSave) } } }
    @Published var bleOn: Bool { didSet { ud.set(bleOn, forKey: "bleOn"); applyBLE() } }
    @Published var noMoving: Bool { didSet { ud.set(noMoving, forKey: "noMoving"); if noMoving && started { motion.start() } else { motion.stop() } } }
    @Published var alerts: AlertPreferences {
        didSet {
            ud.set(try? JSONEncoder().encode(alerts), forKey: "alertPreferences")
            reconcileAlerts()
        }
    }
    @Published var alertDestination: String?
    @Published var zones: [Zone] { didSet { ud.set(try? JSONEncoder().encode(zones), forKey: "zones") } }
    // テスト用（自分タブの一番下のバージョンを5回押すと出る）
    @Published var debug: Bool { didSet { ud.set(debug, forKey: "debug") } }
    @Published var noDelay: Bool { didSet { ud.set(noDelay, forKey: "noDelay") } }

    // 画面の状態
    @Published var revealedDay: String { didSet { ud.set(revealedDay, forKey: "revealedDay") } }
    @Published var revealedCount: Int { didSet { ud.set(revealedCount, forKey: "revealedCount") } }
    @Published var noticesSeenAt: Double { didSet { ud.set(noticesSeenAt, forKey: "noticesSeenAt") } }

    // サーバーのデータ
    @Published var home: HomeData?
    /// タブ、一覧、シェアは、サーバーが表示を許可した同じ日付・同じ人数を使う。
    var todayHome: HomeData? { home?.day == Day.today() ? home : nil }
    @Published var network = NetworkSnapshot()
    @Published var city: CitySnapshot?
    @Published var cityError = false
    private var cityRevision = 0
    private var networkRevision = 0

    func loadNetwork() async {
        networkRevision += 1
        let revision = networkRevision, account = uid
        if let data = try? await Community.load("network",NetworkSnapshot.self), uid == account, revision == networkRevision { network = data }
    }
    func loadCity() async {
        cityRevision += 1
        let revision = cityRevision, account = uid
        let data = try? await Community.load("city",CitySnapshot.self)
        guard uid == account, revision == cityRevision else { return }
        cityError = data == nil
        if let data { city = data }
    }
    @Published var me: MeData?
    @Published var notices: [Notice] = []
    @Published var encounters: [Encounter] = []
    @Published var locationStatus: CLAuthorizationStatus = .notDetermined
    @Published var lastSync: Date?
    @Published var offline = false
    @Published var pendingInvite: String?     // walkshake://u/<id> で開かれたとき
    @Published var showReveal = false

    let ble = BLEEngine()
    let loc = LocationEngine()
    let nearby = NearbyEngine()
    let motion = MotionEngine()

    private var token = ""
    private var tokenAt = Date.distantPast
    private var started = false
    private var inZone = false
    private var delivery: InboxDelivery

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["bleOn": true, "noMoving": true, "notifyHour": 21, "yearAgo": true])
        uid = d.string(forKey: "uid") ?? ""
        key = d.string(forKey: "key") ?? ""
        name = d.string(forKey: "name") ?? ""
        onboarded = d.bool(forKey: "onboarded")
        registered = d.bool(forKey: "registered")
        paused = d.bool(forKey: "paused")
        powerSave = d.bool(forKey: "powerSave")
        bleOn = d.bool(forKey: "bleOn")
        noMoving = d.bool(forKey: "noMoving")
        let oldHour = d.integer(forKey:"notifyHour")
        alerts = d.data(forKey:"alertPreferences").flatMap { try? JSONDecoder().decode(AlertPreferences.self,from:$0) }
            ?? AlertPreferences(hour:(18...21).contains(oldHour) ? oldHour : 21,year:d.bool(forKey:"yearAgo"))
        delivery = d.data(forKey:"inboxDelivery").flatMap { try? JSONDecoder().decode(InboxDelivery.self,from:$0) } ?? InboxDelivery()
        Notifier.migrate()
        zones = (d.data(forKey: "zones")).flatMap { try? JSONDecoder().decode([Zone].self, from: $0) } ?? []
        debug = d.bool(forKey: "debug")
        noDelay = d.bool(forKey: "noDelay")
        revealedDay = d.string(forKey: "revealedDay") ?? ""
        revealedCount = d.integer(forKey: "revealedCount")
        noticesSeenAt = d.double(forKey: "noticesSeenAt")
        if uid.isEmpty { uid = UUID().uuidString.lowercased() }
        if key.isEmpty {
            var b = [UInt8](repeating: 0, count: 24)
            _ = SecRandomCopyBytes(kSecRandomDefault, b.count, &b)
            key = b.map { String(format: "%02x", $0) }.joined()
        }
        d.set(uid, forKey: "uid"); d.set(key, forKey: "key")
        if let data = try? Data(contentsOf: Self.cacheURL("home")), let h = try? JSONDecoder().decode(HomeData.self, from: data), h.day == Day.today() { home = h }
        if let data = try? Data(contentsOf: Self.cacheURL("me")), let m = try? JSONDecoder().decode(MeData.self, from: data) { me = m }

        locationStatus = loc.status
        loc.onAuthChange = { [weak self] s in Task { @MainActor in self?.locationStatus = s } }
        loc.onFix = { [weak self] c in Task { @MainActor in self?.checkZone(c) } }
        loc.onCell = { [weak self] cell, at, c in Task { @MainActor in self?.sendCell(cell, at: at, coord: c) } }
        ble.tokenProvider = { [weak self] in
            MainActor.assumeIsolated { self?.currentToken() ?? "" }
        }
        ble.onSeen = { [weak self] tok, rssi in Task { @MainActor in self?.sawToken(tok, rssi: rssi) } }
    }

    private static func cacheURL(_ n: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("\(n).json")
    }

    var unread: Int { notices.filter { $0.t > noticesSeenAt }.count }
    var myHandle: String { me?.profile.handle ?? ud.string(forKey: "handle") ?? "" }

    // MARK: - 登録

    func register(name: String, handle: String, pref: String, birthyear: Int) async -> String? {
        do {
            _ = try await API.send("v1/register", ["name": name, "handle": handle, "pref": pref, "birthyear": birthyear])
            self.name = name
            ud.set(handle, forKey: "handle")
            registered = true
            return nil
        } catch let f as API.Failure {
            switch f.message {
            case "handle_taken": return "このIDはもう使われてる"
            case "handle_reserved": return "このIDは運営が確保しています。別のIDにしてください"
            case "handle": return "IDは英小文字・数字・_ と . で3〜20文字"
            case "age": return "16歳から使える"
            case "offline": return "つながらない。電波のいい所でもう一度"
            default: return "登録できなかった（\(f.message)）"
            }
        } catch { return "登録できなかった" }
    }

    // MARK: - メールアドレス

    enum EmailResult { case linked, loggedIn(String), failed(String) }

    /// 確認コードを送る。失敗したら理由
    func emailStart(_ email: String) async -> String? {
        do { _ = try await API.send("v1/email/start", ["email": email]); return nil }
        catch let f as API.Failure {
            switch f.message {
            case "email": return "メールアドレスの形がちがう"
            case "wait": return "1分待ってからもう一度"
            case "limit": return "今日はもう送れない。明日もう一度"
            case "offline": return "つながらない。電波のいい所でもう一度"
            default: return "メールを送れなかった"
            }
        } catch { return "メールを送れなかった" }
    }

    func emailVerify(_ email: String, code: String) async -> EmailResult {
        do {
            let r = try await API.send("v1/email/verify", ["email": email, "code": code])
            if let res = await adopt(r) { return res }
            await refreshAll()
            return .linked
        } catch let f as API.Failure {
            switch f.message {
            case "code": return .failed("コードがちがう")
            case "expired": return .failed("コードの期限が切れた。送り直して")
            case "tries": return .failed("間違いが多いので、送り直して")
            default: return .failed("確かめられなかった")
            }
        } catch { return .failed("確かめられなかった") }
    }

    /// 登録済みのアカウントだったら、この端末をそのアカウントに切り替える
    private func adopt(_ r: [String: Any]) async -> EmailResult? {
        guard r["existing"] as? Bool == true, let u = r["uid"] as? String, let k = r["key"] as? String else { return nil }
        stopEngines()
        Notifier.reset()
        delivery = InboxDelivery()
        notices = []
        noticesSeenAt = 0
        alertDestination = nil
        for item in ["home","me"] { try? FileManager.default.removeItem(at:Self.cacheURL(item)) }
        network = NetworkSnapshot(); city = nil; uid = u; key = k
        name = r["name"] as? String ?? ""
        ud.set(r["handle"] as? String, forKey: "handle")
        revealedDay = ""; revealedCount = 0; showReveal = false
        encounters = []
        ud.removeObject(forKey: "inboxDelivery")
        token = ""
        registered = true
        home = nil; me = nil; readRecords = [:]
        startEnginesIfReady()
        await refreshAll()
        return .loggedIn(name)
    }

    /// Apple・Googleでログイン
    func signIn(provider: String, idToken: String) async -> EmailResult {
        do {
            let r = try await API.send("v1/auth/\(provider)", ["idToken": idToken])
            if let res = await adopt(r) { return res }
            await refreshAll()
            return .linked
        } catch {
            return .failed("ログインできなかった")
        }
    }

    func finishOnboarding() {
        onboarded = true
        startEnginesIfReady()
        Task { await refreshAll() }
    }

    func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, _ in
            if granted { Task { @MainActor in AppModel.shared.reconcileAlerts() } }
        }
    }

    func reconcileAlerts() {
        guard registered, onboarded else { return }
        Notifier.reconcile(account:uid,preferences:alerts,home:home,me:me)
    }

    func discardEvent(_ id:String) {
        me?.eventStarts?.removeAll { $0.id == id }
        notices.removeAll { $0.kind.hasPrefix("event_") && $0.post == id }
        reconcileAlerts()
        if let me { try? JSONEncoder().encode(me).write(to:Self.cacheURL("me"),options:.atomic) }
    }

    func addZoneHere(_ label: String) -> Bool {
        guard let c = loc.lastCoordinate else { loc.nudge(); return false }
        zones.append(.fuzzed(label: label, at: c))
        checkZone(c)
        return true
    }

    // MARK: - 動かす・止める

    func startEnginesIfReady() {
        guard registered, onboarded, !paused else { return }
        if !started { Log.add("すれ違いを開始") }
        started = true
        applyBLE()
        loc.start(highAccuracy: !powerSave)
        if noMoving { motion.start() }
        rotateTokenIfNeeded()
    }

    func stopEngines() {
        started = false
        ble.stop(); loc.stop(); motion.stop(); nearby.stop()
        Log.add("すれ違いを一時停止")
    }

    private func applyBLE() {
        // 「今はしない」を選んだ人に、説明なしで許可画面が出ないように
        if bleOn && started && !inZone && CBManager.authorization == .allowedAlways { ble.start() } else { ble.stop() }
    }

    private func checkZone(_ c: CLLocationCoordinate2D) {
        // 12/13：家の近くでもすれ違う（記録しない場所は使わない）
        let now = false
        if now != inZone {
            inZone = now
            Log.add(now ? "記録しない場所に入った" : "記録しない場所を出た")
            applyBLE()
        }
    }

    private var recording: Bool { started && !paused && !inZone && !(noMoving && motion.moving) }

    func becameActive() {
        guard registered, onboarded else { return }
        startEnginesIfReady()
        if started { loc.nudge() }
        Task { await refreshAll(reveal: true) }
    }

    nonisolated func wentBackground() {
        let req = BGAppRefreshTaskRequest(identifier: Self.syncTaskID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 20 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    func handleBackgroundSync(_ task: BGAppRefreshTask) {
        wentBackground()
        let t = Task {
            await self.refreshAll()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = { t.cancel() }
    }

    // MARK: - 合言葉（Bluetoothで相手に読ませる。15分ごとに変える）

    private func currentToken() -> String {
        rotateTokenIfNeeded()
        return token
    }

    private func rotateTokenIfNeeded() {
        guard token.isEmpty || Date().timeIntervalSince(tokenAt) > 15 * 60 else { return }
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        token = bytes.map { String(format: "%02x", $0) }.joined()
        tokenAt = Date()
        let tok = token
        Task { await API.post("v1/token", ["token": tok]) }
    }

    // MARK: - 拾ったとき

    private func sawToken(_ tok: String, rssi: Int) {
        guard recording, bleOn else { return }
        Log.add("Bluetoothで誰かを拾った（強さ \(rssi)）")
        let account = uid
        Task {
            guard uid == account, recording, bleOn else { return }
            await API.post("v1/seen", ["token": tok, "t": Date().timeIntervalSince1970, "rssi": rssi])
            await refreshAll()
        }
    }

    private func sendCell(_ cell: String, at: Date, coord: CLLocationCoordinate2D) {
        checkZone(coord)
        guard recording else {
            if inZone { Log.add("記録しない場所なので送らない") } else if motion.moving { Log.add("移動中なので送らない") }
            return
        }
        Log.add("マス目を送信 \(cell.prefix(5))**")
        let account = uid
        Task {
            guard uid == account, recording else { return }
            if network.heat && abs(at.timeIntervalSinceNow) < 300 {
                let x = Int(floor(coord.longitude*80)), y = Int(floor(coord.latitude*100))
                Task {
                    guard uid == account, recording, network.heat else { return }
                    _ = try? await Community.request("pulse", ["x":x,"y":y])
                }
            }
            await API.post("v1/area", ["cell": cell, "t": at.timeIntervalSince1970])
            await refreshAll()
        }
    }

    /// 近くの人と：見つけたそばからすれ違う（遅延なし）
    func metNearby(uid other: String, name _: String, seconds _: Double) {
        let account = uid
        guard registered, onboarded, !paused, other != account, !other.isEmpty else { return }
        Task {
            guard uid == account, !paused else { return }
            await API.post("v1/met", ["other": other, "t": Date().timeIntervalSince1970])
            await refreshAll()
        }
    }

    // MARK: - サーバーから取る

    // 日付をまたいでオフラインになっても前日のフィードを復元しない。
    @Published private(set) var recordDay = Day.today()
    @Published private var readRecords: [String: String] = [:]

    func hasNewPhotos(_ record: DayRecord) -> Bool {
        let storage = "albumRead.\(uid)"
        let seen = readRecords[record.id] ?? (ud.dictionary(forKey: storage)?[record.id] as? String)
        return record.photos.count > 1 && seen != record.latest.id
    }

    func markRead(_ record: DayRecord) {
        let storage = "albumRead.\(uid)"
        guard hasNewPhotos(record) else { return }
        let active = Set(home?.feed.map(\.uid) ?? [])
        var history = (ud.dictionary(forKey: storage) as? [String: String] ?? [:]).filter { active.contains($0.key) }
        history[record.id] = record.latest.id
        readRecords = history
        ud.set(history, forKey: storage)
    }

    func newDay() {
        recordDay = Day.today()
        if home?.day != recordDay {
            home = nil
            try? FileManager.default.removeItem(at: Self.cacheURL("home"))
        }
        encounters = []
        readRecords = [:]
        showReveal = false
        revealedCount = 0
        Task { await refreshAll() }
    }

    private var refreshing = false
    private var refreshPending = false

    func refreshAll(reveal: Bool = false) async {
        guard registered else { return }
        if refreshing { refreshPending = true; return }
        refreshing = true
        defer {
            refreshing = false
            if refreshPending {
                refreshPending = false
                Task { await refreshAll() }
            }
        }
        let account = uid
        async let h = API.get("v1/home", ["albums": "1", "nodelay": noDelay ? "1" : "0"], as: HomeData.self)
        async let m = API.get("v1/me", ["albums": "1"], as: MeData.self)
        async let n = API.get("v1/notices", as: [Notice].self)
        let (hh, mm, nn) = await (h, m, n)
        guard account == uid, !Task.isCancelled else { return }
        offline = hh?.day != Day.today()
        if let hh, hh.day == Day.today() {
            let before = Set(home?.people.map(\.uid) ?? [])
            if home?.day != hh.day || before != Set(hh.people.map(\.uid)) {
                Task { await loadNetwork() }
            }
            home = hh
            try? JSONEncoder().encode(hh).write(to: Self.cacheURL("home"), options: .atomic)
            // 開いたときの演出：今日、前回より人が増えていたら
            let today = Day.today()
            if revealedDay != today { revealedDay = today; revealedCount = 0 }
            if reveal && hh.people.count > revealedCount && !paused && alertDestination == nil {
                showReveal = true
            } else if hh.people.isEmpty { showReveal = false }
        }
        if let mm {
            me = mm
            try? JSONEncoder().encode(mm).write(to: Self.cacheURL("me"), options: .atomic)
            if let h = mm.profile.handle { ud.set(h, forKey: "handle") }
            name = mm.profile.name
        }
        reconcileAlerts()
        if let nn {
            notices = nn
            let send = delivery.consume(nn, now:Date(), seen:noticesSeenAt,
                background:UIApplication.shared.applicationState == .background, account:uid, preferences:alerts)
            ud.set(try? JSONEncoder().encode(delivery), forKey:"inboxDelivery")
            if send { Notifier.inbox(account:uid) }
        }
        lastSync = Date()
        // テスト用：何で拾えたか
        if debug, let list = await API.encounters(), account == uid {
            encounters = list.map { Encounter(other: $0.other, name: $0.name, methods: $0.methods, first: Date(timeIntervalSince1970: $0.first), last: Date(timeIntervalSince1970: $0.last), times: $0.times) }
        }
    }

    func revealDone() {
        revealedCount = todayHome?.people.count ?? 0
        showReveal = false
    }

    static func label(_ m: String) -> String {
        switch m { case "ble": return "Bluetooth"; case "area": return "同じ場所"; case "nearby": return "近くの人と"; default: return m }
    }

    // MARK: - 操作

    func setLike(_ post: Post, _ on: Bool) {
        update(post.id) { $0.liked = on }
        Task { await API.post("v1/like", ["post": post.id, "on": on]) }
    }

    func react(_ post: Post, _ emoji: String?) {
        update(post.id) { $0.reaction = emoji }
        Task { await API.post("v1/react", ["post": post.id, "emoji": emoji ?? ""]) }
    }

    func vote(_ post: Post, _ choice: Int) async {
        guard let r = try? await API.send("v1/vote", ["post": post.id, "choice": choice]), let pct = r["pct"] as? [Int] else { return }
        update(post.id) { $0.vote = choice; $0.pollPct = pct }
    }

    /// 失敗したら理由を返す
    func comment(_ post: Post, _ text: String) async -> String? {
        if NG.bad(text) { return "連絡先や会う誘いは送れない" }
        do { _ = try await API.send("v1/comment", ["post": post.id, "text": text]); return nil }
        catch let f as API.Failure { return f.message == "ng" ? "連絡先や会う誘いは送れない" : "送れなかった" }
        catch { return "送れなかった" }
    }

    func mute(_ other: String) {
        removeLocal(other)
        Task { await API.post("v1/mute", ["other": other]); await refreshAll() }
    }

    func block(_ other: String) {
        removeLocal(other)
        Task { await API.post("v1/block", ["other": other]); await refreshAll() }
    }

    func report(_ other: String, post: String?, reason: String) {
        removeLocal(other)
        Task { await API.post("v1/report", ["other": other, "post": post ?? "", "reason": reason]); await refreshAll() }
    }

    private func removeLocal(_ other: String) {
        home?.people.removeAll { $0.uid == other }
        home?.feed.removeAll { $0.uid == other }
        notices.removeAll { $0.other == other }
        reconcileAlerts()
        if let home { try? JSONEncoder().encode(home).write(to:Self.cacheURL("home"), options:.atomic) }
    }

    private func update(_ id: String, _ f: (inout Post) -> Void) {
        guard var h = home else { return }
        for i in h.feed.indices where h.feed[i].id == id { f(&h.feed[i]) }
        home = h
    }

    func upload(image: UIImage, shotID: UUID, day: String, scope: String, person: Bool, poll: (String, String)?) async -> String? {
        // 高画質で送り、サーバーの上限（約1.5MB）を超えるときだけ少し圧縮する
        guard var b64 = image.jpegBase64(0.86) else { return "写真を用意できなかった" }
        for q in [0.76, 0.66, 0.56, 0.46] where b64.count > 1_450_000 {
            if let s = image.jpegBase64(q) { b64 = s }
        }
        var body: [String: Any] = ["shotID": shotID.uuidString, "day": day, "scope": scope, "person": person, "img": b64]
        if let p = poll { body["poll"] = ["a": p.0, "b": p.1] }
        do { _ = try await API.send("v1/album/photo", body); await refreshAll(); return nil }
        catch let f as API.Failure {
            switch f.message {
            case "day_changed": return "日付が変わりました。追加先を確認してください"
            case "poll": return "違う選択肢を2つ入力してください"
            case "ng": return "投票に使えない言葉が入ってる"
            case "offline": return "つながらない。もう一度"
            default: return "上げられなかった"
            }
        } catch { return "上げられなかった" }
    }

    func deletePost(_ id: String) async -> Bool {
        guard await API.post("v1/post/delete", ["post": id]) else { return false }
        await refreshAll()
        return true
    }

    func updateProfile(_ fields: [String: Any]) async -> String? {
        do { _ = try await API.send("v1/profile", fields); await refreshAll(); return nil }
        catch let f as API.Failure {
            switch f.message {
            case "handle_wait": return "IDは30日に1回しか変えられない"
            case "handle_taken": return "このIDはもう使われてる"
            case "handle_reserved": return "このIDは運営が確保しています。別のIDにしてください"
            case "handle": return "IDは英小文字・数字・_ と . で3〜20文字"
            default: return "保存できなかった"
            }
        } catch { return "保存できなかった" }
    }

    func friend(_ other: String, action: String = "request") async -> String? {
        do {
            let r = try await API.send("v1/friend", ["other": other, "action": action])
            await refreshAll()
            await loadNetwork()
            return r["status"] as? String ?? (r["ok"] as? Bool == true ? "ok" : nil)
        } catch let f as API.Failure {
            return f.message == "age" ? "age" : nil
        } catch { return nil }
    }

    func findUser(_ handle: String, viaLink: Bool) async -> FoundUser? {
        var q = ["handle": handle.lowercased().replacingOccurrences(of: "@", with: "")]
        if viaLink { q["via"] = "link" }
        return await API.get("v1/user", q, as: FoundUser.self)
    }
}
