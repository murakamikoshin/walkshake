import Foundation

struct SocialAccount: Decodable, Identifiable {
    var id: String { uid }
    let uid, name: String
    let iconv, official, following, follower, fans: Int
}
struct SharedArtist: Decodable { let uid, name: String }
struct Weekly: Decodable {
    let week, previous, hearts, newFans: Int
    let reunions, newPrefs: Int?
}
struct EventStats: Decodable {
    let limited: Bool
    let pairs, friends: Int?
}
struct NetworkSnapshot: Decodable {
    var stats: Weekly?
    var users: [SocialAccount] = []
    var shared: [SharedArtist] = []
    var heat = false, fandom = false
    var followers: [SocialAccount] { users.filter { $0.follower == 1 } }
    var following: [SocialAccount] { users.filter { $0.following == 1 } }
}
struct CityZone: Decodable, Identifiable {
    let x, y, age, level, rising: Int
    var id: String { "\(x):\(y):\(age)" }
    var lat: Double { (Double(y) + 0.5) / 100 }
    var lon: Double { (Double(x) + 0.5) / 80 }
}
struct Gathering: Decodable, Identifiable {
    let id, title, cover, venue, detail, badge, announcement, question, choiceA, choiceB: String
    let start, end: Double
    let lat, lon: Double?
    let code: String?
    let vote: Int?
    let capacity, mine, joined, official, participants, votesA, votesB, photos: Int
    var begins: Date { Date(timeIntervalSince1970: start) }
    var ends: Date { Date(timeIntervalSince1970: end) }
    var phase: String { Date() < begins ? "開催予定" : Date() < ends ? "開催中" : "終了" }
}
struct CitySnapshot: Decodable {
    let zones: [CityZone]
    let events: [Gathering]
    let asOf: Double
    let paid, trial: Bool
}
struct EventImage: Decodable, Identifiable {
    let id, img: String
    let mine: Int
}
struct GalleryPage: Decodable { let rows: [EventImage] }

enum Community {
    static func request(_ op: String, _ payload: [String: Any] = [:]) async throws -> [String: Any] {
        var body = payload
        body["op"] = op
        return try await API.send("v1/community", body)
    }
    static func load<T: Decodable>(_ op: String, _ type: T.Type, _ payload: [String: Any] = [:]) async throws -> T {
        let obj = try await request(op, payload)
        return try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: obj))
    }
    static func message(_ error: Error) -> String {
        switch (error as? API.Failure)?.message {
        case "age": return "年齢区分の異なるアカウントとは相互につながれません"
        case "meet_first": return "すれ違った人、友達、公式アカウントをフォローできます"
        case "trial_used": return "初回の無料枠は利用済みです"
        case "event_input", "poll": return "日時・入力内容を確認してください"
        case "full": return "定員に達しました"
        case "unavailable": return "イベントを確認できません。招待コードをご確認ください"
        case "purchase": return "購入を確認できませんでした。未完了の購入を再確認してください"
        case "limit": return "イベントの写真は1人20枚までです"
        default: return "更新できませんでした。通信環境や入力を確認してください"
        }
    }
}
