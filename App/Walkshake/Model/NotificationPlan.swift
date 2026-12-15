import Foundation

struct EventStart: Codable, Equatable {
    let id: String
    let start: Double
}

struct AlertPreferences: Codable, Equatable {
    var summary = true
    var hour = 21
    var year = true
    var requests = true
    var comments = true
    var events = true
    var announcements = true

    func accepts(_ kind: String) -> Bool {
        switch kind {
        case "friend_req": return requests
        case "comment": return comments
        case "event_news", "event_cancel": return announcements
        default: return false
        }
    }
}

struct PlannedAlert: Equatable {
    let id: String
    let at: Date
    let title: String
    let body: String
    let destination: String
    static func allowed(_ date: Date) -> Bool {
        (8..<22).contains(Day.cal.component(.hour, from: date))
    }

    static func schedule(
        now: Date, preferences p: AlertPreferences, hasEncounters: Bool, summaryUsed: Bool,
        reminder: String?, events: [EventStart]
    ) -> [PlannedAlert] {
        var items: [PlannedAlert] = []
        let calendar = Day.cal
        if hasEncounters, !summaryUsed, p.summary, (18...21).contains(p.hour),
            let date = calendar.date(bySettingHour: p.hour, minute: 0, second: 0, of: now), date > now
        {
            items.append(
                .init(
                    id: "summary", at: date, title: "今日のすれ違い",
                    body: "今日すれ違った人を振り返ろう。", destination: "home"))
        }
        if p.year, let reminder {
            let parts = reminder.split(separator: "-").compactMap { Int($0) }
            if parts.count == 3,
                let date = calendar.date(
                    from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 9, minute: 30)),
                Day.today(date) == reminder, date > now
            {
                let memory = String(parts[0] - 1) + reminder.suffix(6)
                items.append(
                    .init(
                        id: "yearago", at: date, title: "1年前の今日",
                        body: "あの日に撮った写真があります。", destination: "record/" + memory))
            }
        }
        if p.events {
            var minutes = Set<Int>()
            for event in events.sorted(by: { $0.start < $1.start }) {
                let minute = Int(event.start / 60) - 30
                let date = Date(timeIntervalSince1970: Double(minute * 60))
                guard date > now, date.timeIntervalSince(now) <= 7 * 86400 - 1800, allowed(date),
                    minutes.insert(minute).inserted
                else { continue }
                items.append(
                    .init(
                        id: "event-" + event.id, at: date, title: "イベント開始まで30分",
                        body: "参加予定のイベントを確認しよう。", destination: "event/" + event.id))
                if minutes.count == 10 { break }
            }
        }
        return items
    }
}

/// 静かな時間や前面で見た通知も消費する。次の起動や翌朝に再送しない。
struct InboxDelivery: Codable {
    var initialized = false
    var recent: [String: Double] = [:]
    var sent: [Double] = []

    mutating func consume(
        _ list: [Notice], now: Date, seen: Double, background: Bool,
        account: String, preferences: AlertPreferences
    ) -> Bool {
        let stamp = now.timeIntervalSince1970
        recent = recent.filter { stamp - $0.value < 3600 }
        sent = sent.filter { stamp - $0 < 86400 }
        var fresh = false
        for n in list where n.t > stamp - 3600 && n.t <= stamp + 30 && recent[n.id] == nil {
            recent[n.id] = n.t
            if n.t > seen, n.other != account, preferences.accepts(n.kind),
                PlannedAlert.allowed(Date(timeIntervalSince1970: n.t))
            {
                fresh = true
            }
        }
        defer { initialized = true }
        guard initialized, background, fresh, PlannedAlert.allowed(now),
            sent.allSatisfy({ stamp - $0 >= 1800 }),
            sent.filter({ Day.today(Date(timeIntervalSince1970: $0)) == Day.today(now) }).count < 2
        else { return false }
        sent.append(stamp)
        return true
    }
}
