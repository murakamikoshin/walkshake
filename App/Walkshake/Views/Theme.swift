import SwiftUI

/// 試作と同じ色。黒ベース、緑は友達の印とロゴだけ
enum Theme {
    static let bg = Color(red: 12/255, green: 12/255, blue: 13/255)
    static let s1 = Color(red: 26/255, green: 26/255, blue: 29/255)
    static let s2 = Color(red: 42/255, green: 42/255, blue: 46/255)
    static let ink = Color(red: 244/255, green: 241/255, blue: 236/255)
    static let mute = Color(red: 169/255, green: 166/255, blue: 160/255)
    static let acc = Color(red: 43/255, green: 227/255, blue: 111/255)
    static let heart = Color(red: 1, green: 77/255, blue: 94/255)
}

/// ロゴ「walkshake.」（点だけ緑）
struct Logo: View {
    var size: CGFloat = 24
    var body: some View {
        (Text("walkshake").foregroundColor(Theme.ink) + Text(".").foregroundColor(Theme.acc))
            .font(.system(size: size, weight: .black, design: .rounded))
    }
}

/// 名前の頭文字のアイコン（写真のアイコンは次の版で）
struct LetterIcon: View {
    let name: String
    var size: CGFloat = 64
    var body: some View {
        let h = abs(name.unicodeScalars.reduce(7) { $0 &* 31 &+ Int($1.value) })
        let hue = Double(h % 360) / 360
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.35, brightness: 0.55), Color(hue: hue, saturation: 0.45, brightness: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(Text(String(name.prefix(1))).font(.system(size: size * 0.42, weight: .black)).foregroundColor(Theme.ink))
    }
}

/// 白いボタン（試作の .btn.acc）
struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .heavy)).frame(maxWidth: .infinity).frame(height: 54)
                .background(Theme.ink).foregroundColor(.black).clipShape(Capsule())
        }
    }
}

struct SecondaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 16, weight: .heavy)).frame(maxWidth: .infinity).frame(height: 54)
                .background(Theme.s1).foregroundColor(Theme.ink).clipShape(Capsule())
        }
    }
}

extension Date {
    /// 「3時間前」のような言い方
    var ago: String {
        let s = Int(Date().timeIntervalSince(self))
        if s < 60 { return "たった今" }
        if s < 3600 { return "\(s / 60)分前" }
        return "\(s / 3600)時間前"
    }
}
