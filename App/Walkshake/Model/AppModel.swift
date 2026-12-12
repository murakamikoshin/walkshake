import Foundation
import SwiftUI
import CoreLocation
import BackgroundTasks
import UserNotifications

struct Encounter: Identifiable, Codable, Equatable {
    var id: String { other }
    let other: String
    var name: String
    var methods: [String]     // "ble"（Bluetooth）/ "area"（同じマス目）/ "nearby"（近くの人と）
    var first: Date
    var last: Date
    var times: Int            // 何日目のすれ違いか
}

/// アプリ全体の状態。すれ違いの仕組み（Bluetooth・位置・近くの人と）をまとめて動かす
final class AppModel: ObservableObject {
    static let shared = AppModel()
    static let syncTaskID = "com.koshin.walkshake.sync"

    private let ud = UserDefaults.standard
    @Published var uid: String { didSet { ud.set(uid, forKey: "uid") } }
    @Published var name: String { didSet { ud.set(name, forKey: "name") } }
    @Published var onboarded: Bool { didSet { ud.set(onboarded, forKey: "onboarded") } }
    @Published var highAccuracy: Bool { didSet { ud.set(highAccuracy, forKey: "highAccuracy"); loc.start(highAccuracy: highAccuracy) } }
    @Published var bleOn: Bool { didSet { ud.set(bleOn, forKey: "bleOn"); bleOn ? ble.start() : ble.stop() } }
    @Published var notifyDebug: Bool { didSet { ud.set(notifyDebug, forKey: "notifyDebug") } }
    @Published var paused: Bool { didSet { ud.set(paused, forKey: "paused"); paused ? stopEngines() : startEnginesIfReady() } }

    @Published var encounters: [Encounter] = []
    @Published var locationStatus: CLAuthorizationStatus = .notDetermined
    @Published var lastSync: Date?

    let ble = BLEEngine()
    let loc = LocationEngine()
    let nearby = NearbyEngine()

    private var token = ""
    private var tokenAt = Date.distantPast
    private var started = false
    private var known = Set<String>()
    private let cacheURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("encounters.json")

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["highAccuracy": true, "bleOn": true, "notifyDebug": true])
        uid = d.string(forKey: "uid") ?? ""
        name = d.string(forKey: "name") ?? ""
        onboarded = d.bool(forKey: "onboarded")
        highAccuracy = d.bool(forKey: "highAccuracy")
        bleOn = d.bool(forKey: "bleOn")
        notifyDebug = d.bool(forKey: "notifyDebug")
        paused = d.bool(forKey: "paused")
        if uid.isEmpty { uid = UUID().uuidString.lowercased(); d.set(uid, forKey: "uid") }
        if let d = try? Data(contentsOf: cacheURL), let e = try? JSONDecoder().decode([Encounter].self, from: d) {
            encounters = e.filter { Day.today($0.last) == Day.today() }
            known = Set(encounters.map(\.other))
        }
        locationStatus = loc.status
        loc.onAuthChange = { [weak self] s in DispatchQueue.main.async { self?.locationStatus = s } }
        loc.onCell = { [weak self] cell, at in self?.sendCell(cell, at: at) }
        ble.tokenProvider = { [weak self] in self?.currentToken() ?? "" }
        ble.onSeen = { [weak self] tok, rssi in self?.sawToken(tok, rssi: rssi) }
    }

    // MARK: - はじめて開いたとき

    func finishOnboarding(name: String) {
        self.name = name
        onboarded = true
        Task { await API.post("v1/register", ["uid": uid, "name": name]) }
        startEnginesIfReady()
    }

    func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    // MARK: - 動かす・止める

    func startEnginesIfReady() {
        guard onboarded, !paused else { return }
        if !started { Log.add("すれ違いを開始") }
        started = true
        if bleOn { ble.start() }
        loc.start(highAccuracy: highAccuracy)
        rotateTokenIfNeeded()
    }

    func stopEngines() {
        started = false
        ble.stop(); loc.stop()
        Log.add("すれ違いを一時停止")
    }

    func becameActive() {
        guard onboarded else { return }
        startEnginesIfReady()
        loc.nudge()
        Task { await refresh() }
    }

    func wentBackground() {
        let req = BGAppRefreshTaskRequest(identifier: Self.syncTaskID)
        req.earliestBeginDate = Date(timeIntervalSinceNow: 20 * 60)
        try? BGTaskScheduler.shared.submit(req)
    }

    func handleBackgroundSync(_ task: BGAppRefreshTask) {
        wentBackground()
        let t = Task { await refresh(); task.setTaskCompleted(success: true) }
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
        Task { await API.post("v1/token", ["uid": uid, "token": tok]) }
    }

    // MARK: - 拾ったとき

    private func sawToken(_ tok: String, rssi: Int) {
        Log.add("Bluetoothで誰かを拾った（強さ \(rssi)）")
        Task {
            await API.post("v1/seen", ["uid": uid, "token": tok, "t": Date().timeIntervalSince1970, "rssi": rssi])
            await refresh()
        }
    }

    private func sendCell(_ cell: String, at: Date) {
        Log.add("マス目を送信 \(cell.prefix(5))**")
        Task {
            await API.post("v1/area", ["uid": uid, "cell": cell, "t": at.timeIntervalSince1970])
            await refresh()
        }
    }

    /// 近くの人と：見つけたそばからすれ違う（サーバーを待たずに、すぐ並べる）
    func metNearby(uid other: String, name: String, seconds: Double) {
        Log.add("近くの人と：\(name) を \(String(format: "%.1f", seconds))秒で発見")
        let now = Date()
        if let i = encounters.firstIndex(where: { $0.other == other }) {
            if !encounters[i].methods.contains("nearby") { encounters[i].methods.append("nearby") }
            encounters[i].last = now
        } else {
            encounters.insert(Encounter(other: other, name: name, methods: ["nearby"], first: now, last: now, times: 1), at: 0)
            known.insert(other)
        }
        save()
        Task { await API.post("v1/met", ["uid": uid, "other": other, "t": now.timeIntervalSince1970]) }
    }

    // MARK: - サーバーから今日のすれ違いを取る

    @MainActor
    func refresh() async {
        guard onboarded, let list = await API.encounters(uid: uid) else { return }
        let fresh = list.map {
            Encounter(other: $0.other, name: $0.name, methods: $0.methods,
                      first: Date(timeIntervalSince1970: $0.first), last: Date(timeIntervalSince1970: $0.last), times: $0.times)
        }
        let newOnes = fresh.filter { !known.contains($0.other) }
        for e in newOnes {
            Log.add("すれ違った：\(e.name)（\(e.methods.map(Self.label).joined(separator: "・"))）")
            if notifyDebug { notify("\(e.name)とすれ違った", body: e.methods.map(Self.label).joined(separator: "・")) }
        }
        known.formUnion(fresh.map(\.other))
        // 近くの人とでサーバーより先に並べた人は残す
        var merged = fresh
        for e in encounters where !merged.contains(where: { $0.other == e.other }) { merged.append(e) }
        encounters = merged.sorted { $0.last > $1.last }
        lastSync = Date()
        save()
    }

    static func label(_ m: String) -> String {
        switch m { case "ble": return "Bluetooth"; case "area": return "同じ場所"; case "nearby": return "近くの人と"; default: return m }
    }

    private func notify(_ title: String, body: String) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    private func save() {
        try? JSONEncoder().encode(encounters).write(to: cacheURL, options: .atomic)
    }
}
