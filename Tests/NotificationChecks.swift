import Foundation

@main
enum NotificationChecks {
    static func main() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-15T08:00:00+09:00")!
        func at(_ minute: Int) -> Date { now.addingTimeInterval(Double(minute * 60)) }
        func event(_ minute: Int) -> EventStart {
            EventStart(id: String(minute), start: at(minute).timeIntervalSince1970)
        }
        var prefs = AlertPreferences()
        func plan(_ minute: Int, _ met: Bool, used: Bool = false) -> [PlannedAlert] {
            PlannedAlert.schedule(
                now: at(minute), preferences: prefs, hasEncounters: met, summaryUsed: used,
                reminder: "2026-12-15", events: [event(60), event(60), event(45), event(877), event(11000)])
        }
        precondition(plan(0, false).map(\.destination) == ["record/2025-12-15", "event/45", "event/60"])
        precondition(plan(60, true).map(\.id) == ["summary", "yearago"])
        precondition(plan(90, false).isEmpty)
        precondition(plan(780, true).isEmpty && plan(779, true, used: true).isEmpty)
        precondition(plan(779, true).first?.at == at(780))
        prefs.summary = false
        prefs.events = false
        prefs.year = false
        precondition(plan(0, true).isEmpty)
        precondition(!PlannedAlert.allowed(at(-1)) && PlannedAlert.allowed(at(0)))
        precondition(PlannedAlert.allowed(at(839)) && !PlannedAlert.allowed(at(840)))
        var delivery = InboxDelivery()
        func send(_ minute: Int, _ kind: String = "comment", back: Bool = true, ago: Int = 0, seen: Double = 0) -> Bool
        {
            let notice = Notice(
                id: "\(kind)-\(minute-ago)", kind: kind, other: "user", name: "private", post: "p", text: "private",
                t: at(minute - ago).timeIntervalSince1970)
            return delivery.consume(
                [notice, notice], now: at(minute), seen: seen, background: back, account: "me", preferences: prefs)
        }
        precondition(!send(0))
        precondition(!send(1, ago: 1))
        precondition(!send(2, "like") && !send(3, "react") && !send(4, "often") && !send(5, "follow"))
        precondition(!send(6, back: false) && !send(6))
        precondition(!send(7, ago: 10) && !send(8, seen: at(9).timeIntervalSince1970))
        prefs.comments = false
        precondition(!send(9))
        precondition(send(10, "friend_req"))
        precondition(!send(11, "friend_req"))
        delivery = try JSONDecoder().decode(InboxDelivery.self, from: JSONEncoder().encode(delivery))
        precondition(!send(39, "event_news") && send(40, "event_cancel"))
        precondition(!send(70, "event_news"))
        precondition(!send(840, "friend_req"))
        precondition(!send(1440, "friend_req", ago: 1) && !send(1500, "event_news", ago: 60))
        precondition(send(1501, "event_news"))
        print("Notification checks passed")
    }
}
