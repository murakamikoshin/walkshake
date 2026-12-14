import Foundation

extension HomeData {
    /// 人がいて投稿がない場合は、従来どおりすれ違い一覧へ案内する。
    var showsJournal: Bool {
        people.isEmpty && !feed.contains { $0.kind == "today" }
    }
}

extension MeData {
    /// 朝4時をまたいでキャッシュが残っていても、昨日の写真を今日の投稿として扱わない。
    func currentPost(at date: Date = Date()) -> MyToday? {
        guard let post = todayPost,
              Day.today(Date(timeIntervalSince1970: post.created)) == Day.today(date) else { return nil }
        return post
    }
}

struct HomeJournal {
    struct Memory: Identifiable, Equatable {
        let id: String
        let label: String
    }

    let cover: String
    let dateLabel: String
    let post: MyToday?
    let memories: [Memory]

    init(date: Date, me: MeData?) {
        let cal = Day.cal
        switch cal.component(.hour, from: date) {
        case 4..<10: cover = "HomeMorning"
        case 10..<16: cover = "HomeDay"
        case 16..<19: cover = "HomeEvening"
        default: cover = "HomeNight"
        }

        // 表紙の明るさは現在時刻、日付と振り返りはサービスの「今日」に合わせる。
        let day = date.addingTimeInterval(-4 * 3600)
        let weekdays = ["日", "月", "火", "水", "木", "金", "土"]
        let weekday = weekdays[cal.component(.weekday, from: day) - 1]
        dateLabel = "\(cal.component(.month, from: day))月\(cal.component(.day, from: day))日（\(weekday)）"
        post = me?.currentPost(at: date)

        // 旧サーバー・旧キャッシュでは本人の直近のカレンダーだけで成立する。
        let photos = me?.memories ?? me?.calendar ?? []
        let targets: [(Calendar.Component, Int, String)] = [
            (.day, -7, "1週間前"), (.month, -1, "1か月前"), (.year, -1, "1年前")
        ]
        var matches: [Memory] = []
        for (unit, offset, label) in targets {
            guard let old = cal.date(byAdding: unit, value: offset, to: day) else { continue }
            // 3/31 → 2/28 のような月末補正を「同じ日」と扱わない。
            if unit != .day && cal.component(.day, from: old) != cal.component(.day, from: day) { continue }
            let key = Day.today(old.addingTimeInterval(4 * 3600))
            if let photo = photos.first(where: { $0.day == key }) {
                matches.append(Memory(id: photo.id, label: label))
            }
        }
        if matches.isEmpty, let yesterday = photos.first(where: { $0.day == Day.today(date.addingTimeInterval(-86400)) }) {
            matches.append(Memory(id: yesterday.id, label: "昨日"))
        }
        memories = matches
    }
}
