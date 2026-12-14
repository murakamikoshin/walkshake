import Foundation

// swiftc App/Walkshake/Engine/{API,Log}.swift App/Walkshake/Model/HomeJournal.swift Tests/HomeJournalChecks.swift -o /tmp/check-journal && /tmp/check-journal
@main
enum HomeJournalChecks {
    static func main() throws {
        let iso = ISO8601DateFormatter()
        func date(_ time: String) -> Date { iso.date(from: "2026-12-15T" + time + "+09:00")! }
        for (time, cover) in [("03:59:59", "Night"), ("04:00:00", "Morning"), ("09:59:59", "Morning"),
                              ("10:00:00", "Day"), ("15:59:59", "Day"), ("16:00:00", "Evening"),
                              ("18:59:59", "Evening"), ("19:00:00", "Night")] {
            let journal = HomeJournal(date: date(time), me: nil)
            precondition(journal.cover == "Home" + cover)
            precondition(journal.memories.isEmpty && journal.post == nil)
        }
        let sample = """
        {"profile":{"uid":"self","name":"a","pref":"","country":"JP","birthyear":2000,"searchable":false,"iconv":0},
         "total":0,"today":0,"prefs":[],"countries":1,"likesToday":0,"stories":[],"friends":[],"requests":[],"sent":[],
         "now":0,"todayPost":{"id":"before","created":\(date("03:58:00").timeIntervalSince1970)},
         "calendar":[{"id":"recent","day":"2026-12-14"}],
         "memories":[{"id":"week","day":"2026-12-08"},{"id":"month","day":"2026-11-15"},
         {"id":"year","day":"2025-12-15"},{"id":"current","day":"2026-12-15"}]}
        """
        let me = try JSONDecoder().decode(MeData.self, from: Data(sample.utf8))
        let before = HomeJournal(date: date("03:59:59"), me: me)
        let after = HomeJournal(date: date("04:00:00"), me: me)
        precondition(before.dateLabel == "12月14日（月）" && before.post?.id == "before")
        precondition(after.dateLabel == "12月15日（火）" && after.post == nil)
        precondition(after.memories.map(\.id) == ["week", "month", "year"])
        let old = sample.replacingOccurrences(of: "\"memories\"", with: "\"unused\"")
        let legacy = try JSONDecoder().decode(MeData.self, from: Data(old.utf8))
        precondition(HomeJournal(date: date("04:00:00"), me: legacy).memories.map(\.label) == ["昨日"])
        let march = iso.date(from: "2026-03-31T10:00:00+09:00")!
        let edge = sample.replacingOccurrences(of: "2026-11-15", with: "2026-02-28")
        let monthEnd = try JSONDecoder().decode(MeData.self, from: Data(edge.utf8))
        precondition(HomeJournal(date: march, me: monthEnd).memories.isEmpty)

        var home = HomeData(people: [], feed: [], now: 0)
        precondition(home.showsJournal)
        home.people = [Person(uid: "other", name: "B", iconv: 0, friend: false, times: 1, first: 0, stories: [])]
        precondition(!home.showsJournal)
        home.people = []
        home.feed = [Post(id: "friend", uid: "F", kind: "today", created: 0, scope: "friends", poll: nil,
                          name: "F", iconv: 0, friend: true, times: 0, liked: false, canComment: true, vote: -1)]
        precondition(!home.showsJournal)
        print("HomeJournal checks passed")
    }
}
