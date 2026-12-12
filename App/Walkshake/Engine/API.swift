import Foundation

/// サーバー（Cloudflare Worker）とのやりとり
enum API {
    static let base: URL = {
        let s = (Bundle.main.object(forInfoDictionaryKey: "API_BASE") as? String) ?? ""
        return URL(string: s.isEmpty ? "https://walkshake-api.murakamikoshin.workers.dev" : s)!
    }()

    struct EncounterDTO: Codable {
        let other: String
        let name: String
        let methods: [String]
        let first: Double   // UNIX 秒
        let last: Double
        let times: Int      // これまでに何日すれ違ったか（同じ日は1回）
    }

    @discardableResult
    static func post(_ path: String, _ body: [String: Any]) async -> Bool {
        var req = URLRequest(url: base.appendingPathComponent(path))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 20
        do {
            let (_, res) = try await URLSession.shared.data(for: req)
            let ok = (res as? HTTPURLResponse)?.statusCode == 200
            if !ok { Log.add("サーバー \(path) 失敗 \((res as? HTTPURLResponse)?.statusCode ?? 0)") }
            return ok
        } catch {
            Log.add("サーバー \(path) つながらない: \(error.localizedDescription)")
            return false
        }
    }

    static func encounters(uid: String) async -> [EncounterDTO]? {
        var c = URLComponents(url: base.appendingPathComponent("v1/encounters"), resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "uid", value: uid), URLQueryItem(name: "day", value: Day.today())]
        var req = URLRequest(url: c.url!)
        req.timeoutInterval = 20
        do {
            let (d, res) = try await URLSession.shared.data(for: req)
            guard (res as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode([EncounterDTO].self, from: d)
        } catch {
            Log.add("すれ違いの取得に失敗: \(error.localizedDescription)")
            return nil
        }
    }
}

/// 「今日」は日本時間の朝4時で区切る（夜ふかしの0時またぎで日付が変わらないように）
enum Day {
    static func today(_ date: Date = Date()) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let shifted = date.addingTimeInterval(-4 * 3600)
        let c = cal.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
}
