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

    /// 1年前の今日に今日の1枚があれば、明日の朝に知らせる
    static func scheduleYearAgo(hasPhoto: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [yearAgoID])
        guard hasPhoto else { return }
        let c = UNMutableNotificationContent()
        c.title = "1年前の今日"
        c.body = "1年前の今日の1枚がある"
        var d = DateComponents(); d.hour = 9; d.minute = 30
        center.add(UNNotificationRequest(identifier: yearAgoID, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: d, repeats: false)))
    }
}
