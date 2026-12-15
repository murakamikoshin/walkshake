import Foundation

/// サーバー（Cloudflare Worker）とのやりとり
enum API {
    static let base: URL = {
        let s = (Bundle.main.object(forInfoDictionaryKey: "API_BASE") as? String) ?? ""
        return URL(string: s.isEmpty ? "https://walkshake-api.murakamikoshin.workers.dev" : s)!
    }()

    /// ログインの代わり：アプリが最初に作る uid と key
    static var uid: String { UserDefaults.standard.string(forKey: "uid") ?? "" }
    static var key: String { UserDefaults.standard.string(forKey: "key") ?? "" }

    struct Failure: Error { let code: Int; let message: String }

    // MARK: - 送る

    @discardableResult
    static func post(_ path: String, _ body: [String: Any]) async -> Bool {
        (try? await send(path, body)) != nil
    }

    /// 結果がほしいとき。失敗は Failure で返す（"handle_taken" など）
    static func send(_ path: String, _ body: [String: Any]) async throws -> [String: Any] {
        var b = body
        b["uid"] = uid
        if b["key"] == nil { b["key"] = key }
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: b)
        req.timeoutInterval = 30
        do {
            let (d, res) = try await URLSession.shared.data(for: req)
            let code = (res as? HTTPURLResponse)?.statusCode ?? 0
            let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
            if code != 200 {
                let m = obj["error"] as? String ?? "error"
                Log.add("サーバー \(path) 失敗 \(code) \(m.prefix(60))")
                throw Failure(code: code, message: m)
            }
            return obj
        } catch let f as Failure {
            throw f
        } catch {
            Log.add("サーバー \(path) つながらない: \(error.localizedDescription)")
            throw Failure(code: 0, message: "offline")
        }
    }

    // MARK: - 取る

    static func get<T: Decodable>(_ path: String, _ extra: [String: String] = [:], as type: T.Type) async -> T? {
        var c = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "uid", value: uid), URLQueryItem(name: "key", value: key)] + extra.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: c.url!)
        req.timeoutInterval = 25
        do {
            let (d, res) = try await URLSession.shared.data(for: req)
            guard (res as? HTTPURLResponse)?.statusCode == 200 else {
                Log.add("サーバー \(path) 取得失敗 \((res as? HTTPURLResponse)?.statusCode ?? 0)")
                return nil
            }
            return try JSONDecoder().decode(T.self, from: d)
        } catch {
            Log.add("サーバー \(path) 取得失敗: \(error.localizedDescription)")
            return nil
        }
    }

    static func imageURL(_ id: String) -> URL { base.appendingPathComponent("v1/img/\(id)") }
    static func imageData(_ id: String) async throws -> Data {
        var request = URLRequest(url: imageURL(id), cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue(uid, forHTTPHeaderField: "X-Walkshake-User")
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    static func iconURL(_ uid: String, v: Int) -> URL? {
        guard v > 0 else { return nil }
        var c = URLComponents(url: base.appendingPathComponent("v1/icon/\(uid)"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "v", value: String(v))]
        return c.url
    }
    static func inviteURL(_ handle: String) -> URL { base.appendingPathComponent("u/\(handle)") }

    // MARK: - 0.1 からの すれ違い一覧（ログ用）

    struct EncounterDTO: Codable {
        let other: String
        let name: String
        let methods: [String]
        let first: Double
        let last: Double
        let times: Int
    }

    static func encounters() async -> [EncounterDTO]? {
        await get("v1/encounters", ["day": Day.today()], as: [EncounterDTO].self)
    }
}

// MARK: - サーバーから来るもの

struct Poll: Codable, Equatable { let a: String; let b: String }

struct Post: Codable, Identifiable, Equatable {
    let id: String
    let uid: String
    let kind: String          // 旧投稿 "today" と「今日の記録」の "album"
    let created: Double
    let scope: String
    let poll: Poll?
    var name: String
    var iconv: Int
    var friend: Bool
    var times: Int
    var liked: Bool
    var reaction: String?
    var canComment: Bool
    var vote: Int
    var pollPct: [Int]?

    var date: Date { Date(timeIntervalSince1970: created) }
}

struct Person: Codable, Identifiable, Equatable {
    var id: String { uid }
    let uid: String
    let name: String
    let iconv: Int
    let friend: Bool
    let times: Int
    let first: Double
}

struct HomeData: Codable {
    var people: [Person]
    var feed: [Post]
    let now: Double
}

struct Friend: Codable, Identifiable, Equatable {
    var id: String { uid }
    let uid: String
    let name: String
    let handle: String?
    let iconv: Int
}

struct Profile: Codable, Equatable {
    let uid: String
    let name: String
    let handle: String?
    let pref: String
    let country: String
    let birthyear: Int
    let searchable: Bool
    let iconv: Int
}

struct PrefCount: Codable, Equatable { let pref: String; let n: Int }
struct CalDay: Codable, Equatable {
    let id: String  // 表紙。旧版の1枚だけのカレンダーにも対応。
    let day: String
    var photos: [MyToday]? = nil

    var items: [MyToday] {
        guard let photos, !photos.isEmpty else { return [MyToday(id: id, created: 0)] }
        return photos
    }
}
struct MyToday: Codable, Equatable, Identifiable {
    let id: String
    let created: Double
    var scope: String? = nil
}

struct MeData: Codable {
    let profile: Profile
    let total: Int
    let today: Int
    let prefs: [PrefCount]
    let countries: Int
    let likesToday: Int
    let calendar: [CalDay]
    let memories: [CalDay]?
    let todayPost: MyToday?
    let reminderDay: String?
    var eventStarts: [EventStart]? = nil
    let friends: [Friend]
    let requests: [Friend]
    let sent: [Friend]
    let now: Double
    let email: String?
    let logins: [String]?
    let handleChangeAt: Double?
}

struct Notice: Codable, Identifiable, Equatable {
    let id: String
    let kind: String          // like / react / comment / friend_req / friend_ok / often
    let other: String?
    let name: String?
    let post: String?
    let text: String?
    let t: Double
}

struct Activity: Codable {
    struct R: Codable, Hashable { let emoji: String; let name: String? }
    struct C: Codable, Identifiable { let id: String; let name: String; let text: String; let t: Double }
    struct P: Codable { let a: String; let b: String; let pct: [Int]; let n: Int }
    let likes: Int
    let likers: [String]
    let reactions: [R]
    let comments: [C]
    let poll: P?
}

struct FoundUser: Codable {
    let found: Bool
    let uid: String?
    let name: String?
    let handle: String?
    let iconv: Int?
    let friend: Bool?
    let sent: Bool?
    let got: Bool?
}

/// 日本時間 0:00:00 から翌日 0:00:00 の直前まで。
enum Day {
    static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return c
    }()
    static func today(_ date: Date = Date()) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
