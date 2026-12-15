import Foundation

extension HomeData {
    // どちらもサーバーが閲覧を許可した当日の写真だけ。両方に該当したらホーム優先。
    var encounterRecords: [DayRecord] {
        let met = Set(people.map(\.uid))
        return records.filter { met.contains($0.id) }
    }
    var connectionRecords: [DayRecord] {
        let met = Set(people.map(\.uid))
        return records.filter { !met.contains($0.id) }
    }
    var showsJournal: Bool { encounterRecords.isEmpty }
}

extension MeData {
    /// 午前0時をまたいでキャッシュが残っていても、昨日の写真を今日の投稿として扱わない。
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
        let day: String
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
        let day = date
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
            let key = Day.today(old)
            if let photo = photos.first(where: { $0.day == key }) {
                matches.append(Memory(id: photo.id, label: label, day: key))
            }
        }
        if matches.isEmpty, let yesterday = photos.first(where: { $0.day == Day.today(date.addingTimeInterval(-86400)) }) {
            matches.append(Memory(id: yesterday.id, label: "昨日", day: yesterday.day))
        }
        memories = matches
    }
}

/// サーバーで公開範囲を確定後、表示できる写真だけを1人1枠に束ねる。
struct DayRecord: Identifiable {
    let id: String
    let photos: [Post]
    var latest: Post { photos[photos.count - 1] }
}

extension HomeData {
    var day: String { Day.today(Date(timeIntervalSince1970: now)) }
    var records: [DayRecord] {
        let currentDay = day
        var order: [String] = []
        var grouped: [String: [Post]] = [:]
        for photo in feed where photo.kind == "today" || photo.kind == "album" {
            guard Day.today(photo.date) == currentDay else { continue }
            if grouped[photo.uid] == nil { order.append(photo.uid) }
            grouped[photo.uid, default: []].append(photo)
        }
        return order.compactMap { uid in
            guard let photos = grouped[uid], !photos.isEmpty else { return nil }
            return DayRecord(id: uid, photos: photos.sorted { $0.created < $1.created })
        }
    }
}

extension MeData {
    func record(on day: String) -> CalDay? {
        if let item = calendar.first(where: { $0.day == day }) ?? memories?.first(where: { $0.day == day }) {
            return item
        }
        guard let cover = todayPost, Day.today(Date(timeIntervalSince1970: cover.created)) == day else { return nil }
        return CalDay(id: cover.id, day: day, photos: [cover])
    }
}
