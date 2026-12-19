/// times は検出回数ではなく、同じ人とすれ違った日数。初日に何度会っても「初めて」。
enum EncounterFilter: String, CaseIterable {
    case all = "すべて"
    case first = "初めて"
    case reunion = "再会"

    func matches(times: Int) -> Bool {
        switch self {
        case .all: return true
        case .first: return times < 2
        case .reunion: return times >= 2
        }
    }

    static func isMixed(times: [Int]) -> Bool {
        times.contains(where: first.matches) && times.contains(where: reunion.matches)
    }
}
