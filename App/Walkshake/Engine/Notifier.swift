import Foundation
import UserNotifications

/// 通知はアプリの中で出す：夜のまとめ（時間は選べる・初期は21時）と、1年前の今日
enum Notifier {
    static let summaryID = "summary"
    static let yearAgoID = "yearago"

    static func now(_ title: String, _ body: String, id: String = UUID().uuidString) {
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// 夜のまとめ。人数はバックグラウンドの更新で書き換える
    static func scheduleSummary(hour: Int, count: Int?) {
        let c = UNMutableNotificationContent()
        c.title = "今日のすれ違い"
        if let n = count, n > 0 { c.body = "今日は\(n)人とすれ違った" } else { c.body = "今日すれ違った人を見る" }
        var d = DateComponents(); d.hour = hour; d.minute = 0
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [summaryID])
        center.add(UNNotificationRequest(identifier: summaryID, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: true)))
    }

    /// 1年前の記録を朝に知らせる
    static func scheduleYearAgo(on day: String?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [yearAgoID])
        guard let day else { return }
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return }
        var d = DateComponents()
        d.timeZone = Day.cal.timeZone
        d.year = parts[0]; d.month = parts[1]; d.day = parts[2]
        d.hour = 9; d.minute = 30
        guard let at = Day.cal.date(from: d), at > Date() else { return }
        let c = UNMutableNotificationContent()
        c.title = "1年前の今日"
        c.body = "あの日の記録を見てみよう"
        center.add(UNNotificationRequest(identifier: yearAgoID, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: false)))
    }
}
