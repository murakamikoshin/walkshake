import SwiftUI

/// 試作と同じ色。黒ベース、緑は友達の印とロゴだけ
enum Theme {
    // 12/14：インスタ・BeRealに寄せて真っ黒・白・グレー2段だけにする（ベージュ寄りの白とグレーの箱がチープに見えた）
    static let bg = Color.black
    static let s1 = Color(white: 0.07)
    static let s2 = Color(white: 0.15)
    static let line = Color(white: 0.15)
    static let ink = Color(white: 0.96)
    static let mute = Color(white: 0.66)
    static let acc = Color(red: 43/255, green: 227/255, blue: 111/255)
    static let heart = Color(red: 1, green: 77/255, blue: 94/255)
}

/// ロゴ「walkshake.」（点だけ緑）
struct Logo: View {
    var size: CGFloat = 24
    var body: some View {
        Image("WalkshakeWordmark")
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: size * 4.86, height: size * 0.84)
            .accessibilityLabel("Walkshake")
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
            .overlay(Text(String(name.prefix(1))).font(.system(size: size * 0.42, weight: .semibold)).foregroundColor(Theme.ink))
    }
}

/// 白いボタン（試作の .btn.acc）
struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 48)
                .background(Theme.ink).foregroundColor(.black).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

struct SecondaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 34)
                .background(Theme.s2).foregroundColor(Theme.ink).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
