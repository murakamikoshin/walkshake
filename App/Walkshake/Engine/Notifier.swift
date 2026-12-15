import Foundation
import UserNotifications

/// アプリで予約する単発通知。通知本文には個人名、場所、人数、投稿内容を含めない。
@MainActor
enum Notifier {
    private static let center = UNUserNotificationCenter.current()
    private static let defaults = UserDefaults.standard
    private static let idsKey = "plannedAlerts"
    private static let summaryKey = "scheduledSummary"
    private static let usedKey = "lastSummaryDay"

    static func migrate() {
        if !defaults.bool(forKey: "singleShotAlerts") {
            center.removePendingNotificationRequests(withIdentifiers: ["summary", "yearago"])
            defaults.set(true, forKey: "singleShotAlerts")
        }
    }

    static func reset() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
        for key in [idsKey, summaryKey, usedKey, "inboxDelivery"] { defaults.removeObject(forKey: key) }
    }

    static func reconcile(account: String, preferences p: AlertPreferences, home: HomeData?, me: MeData?) {
        let now = Date()
        let today = Day.today(now)
        if let previous = defaults.object(forKey: summaryKey) as? Date, previous <= now {
            defaults.set(Day.today(previous), forKey: usedKey)
        }
        let items = PlannedAlert.schedule(
            now: now, preferences: p, hasEncounters: home?.day == today && home?.people.isEmpty == false,
            summaryUsed: defaults.string(forKey: usedKey) == today, reminder: me?.reminderDay,
            events: me?.eventStarts ?? [])
        let ids = items.map(\.id)
        let removed = (defaults.stringArray(forKey: idsKey) ?? []).filter { !ids.contains($0) }
        if !removed.isEmpty { center.removePendingNotificationRequests(withIdentifiers: removed) }
        defaults.set(ids, forKey: idsKey)
        defaults.set(items.first(where: { $0.id == "summary" })?.at, forKey: summaryKey)
        for item in items {
            var date = Day.cal.dateComponents([.year, .month, .day, .hour, .minute], from: item.at)
            date.timeZone = Day.cal.timeZone
            date.calendar = Day.cal
            let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: false)
            let content = contentFor(account, item.title, item.body, item.destination)
            center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }

    static func inbox(account: String) {
        let content = contentFor(account, "Walkshake", "新しいお知らせがあります。", "notices")
        center.add(UNNotificationRequest(identifier: "inbox", content: content, trigger: nil))
    }

    private static func contentFor(_ account: String, _ title: String, _ body: String, _ target: String)
        -> UNMutableNotificationContent
    {
        let c = UNMutableNotificationContent()
        c.title = title
        c.body = body
        c.userInfo = ["account": account, "target": target]
        return c
    }
}
