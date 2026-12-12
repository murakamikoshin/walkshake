import Foundation

/// 連絡先・URL・SNSのID・会う誘いをはじく（サーバーでも同じ確認をする）
enum NG {
    private static let patterns: [String] = [
        "\\d{8,}", "https?", "www", "\\.(com|jp|net|me|io)", "@", "line|らいん", "insta|いんすた", "twitter|ついったー|えっくす",
        "tiktok|てぃっくとっく", "discord|でぃすこ", "あおう|あおっ|あいたい|あえる", "まちあわせ", "のもう|のみいこ|のみにいこ",
        "でーと|ごはんいこ", "dm|でぃーえむ", "idおしえ|でんわばんごう|れんらくさき",
    ]
    private static let regs = patterns.compactMap { try? NSRegularExpression(pattern: $0) }

    static func normalize(_ s: String) -> String {
        var t = s.precomposedStringWithCompatibilityMapping.lowercased()
        t = t.applyingTransform(.hiraganaToKatakana, reverse: true) ?? t
        let drop = CharacterSet(charactersIn: " \u{3000}・._-ー〜~\n\t")
        return String(t.unicodeScalars.filter { !drop.contains($0) })
    }

    static func bad(_ s: String) -> Bool {
        let n = normalize(s)
        let r = NSRange(n.startIndex..., in: n)
        return regs.contains { $0.firstMatch(in: n, range: r) != nil }
    }
}
