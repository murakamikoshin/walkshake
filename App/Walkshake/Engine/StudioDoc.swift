import SwiftUI
import UIKit
import CoreText

/// 撮影後の編集内容。元画像には手を付けず、投稿するときに一枚へ焼き込む（非破壊）。
/// 位置・大きさ・線の太さは写真の幅と高さに対する割合で持つので、プレビューと書き出しで同じ見た目になる。
struct StudioDoc: Equatable {
    var look: PhotoLook?
    var amount: Double = 0.8
    /// 明るさ・コントラスト・彩度・色温度（-100〜100）、フェード・粒子（0〜100）
    var tune: [Double] = Array(repeating: 0, count: 6)
    var layers: [StudioLayer] = []
    var pen: [StudioStroke] = []
    var mask: [StudioStroke] = []
    var poll: [String]? = nil

    var hasColor: Bool { (look != nil && amount > 0) || tune.contains { $0 != 0 } }
    var photoEdit: PhotoEdit { PhotoEdit(look: look, intensity: look == nil ? 1 : amount) }
    var isBlank: Bool { self == StudioDoc() }

    static let tuneNames = ["明るさ", "コントラスト", "彩度", "色温度", "フェード", "粒子"]
    static func tuneRange(_ i: Int) -> ClosedRange<Double> { i < 4 ? -100...100 : 0...100 }
}

/// 文字とスタンプ（sticker が nil なら文字）
struct StudioLayer: Identifiable, Equatable {
    var id = UUID()
    var sticker: Int? = nil
    var text = ""
    var x: Double = 0.5
    var y: Double = 0.4
    /// 文字：写真の幅に対する文字の大きさ。スタンプ：基本の大きさに対する倍率
    var size: Double = 0.1
    var angle: Double = 0
    var font = 1
    var color = 0
    var bgColor = 1
    /// 0 なし・1 背景・2 縁取り
    var style = 0
    var shadow = true
    /// 0 左・1 中央・2 右
    var align = 1

    var isText: Bool { sticker == nil }
}

struct StudioStroke: Equatable {
    enum Kind: String { case ink, marker, neon, erase, pixel, cover }
    var kind: Kind
    var color = 0
    /// 写真の幅に対する太さ
    var width: Double
    /// 写真に対する割合（0〜1）
    var points: [CGPoint]
}

enum Studio {
    static let colors: [Color] = [
        Color(hex: 0xFFFFFF), Color(hex: 0x18181B), Color(hex: 0xFF7992), Color(hex: 0xFFC959),
        Color(hex: 0x52E49A), Color(hex: 0x80CBFF), Color(hex: 0xC49AFA), Color(hex: 0xEEAA73)
    ]
    static let colorNames = ["白", "黒", "ピンク", "黄", "緑", "水色", "紫", "オレンジ"]
    static let mint = Color(hex: 0x42ED88)
    static let fontNames = ["ゴシック", "明朝", "丸文字", "手書き"]

    /// 書体。手書き風（Klee）は端末に無ければ Apple の配布フォントを取りに行き、届くまでは丸文字で代用する。
    static func font(_ i: Int, size: CGFloat) -> Font {
        switch i {
        case 0: return .system(size: size, weight: .bold)
        case 1: return .custom("HiraMinProN-W6", size: size)
        case 2: return .custom("HiraMaruProN-W4", size: size).weight(.heavy)
        default:
            if FontLoader.shared.ready { return .custom(FontLoader.handName, size: size) }
            return .custom("HiraMaruProN-W4", size: size).italic()
        }
    }

    /// 日本時間の今日の日付（スタンプ用）。「12|15|MON」
    static func dateStamp(_ date: Date = Date()) -> String {
        let c = Day.cal.dateComponents([.month, .day, .weekday], from: date)
        let w = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][(c.weekday ?? 1) - 1]
        return "\(c.month ?? 1)|\(c.day ?? 1)|\(w)"
    }

    static let stickerNames = ["帰り道", "寄り道", "きょうの空", "ひとやすみ", "散歩中", "また明日",
                               "日付", "OFF DUTY", "ハート", "星", "太陽", "月"]
}

/// Apple が配布している手書き風の和文書体（Klee）を、使うときに端末へ取り込む
final class FontLoader: ObservableObject {
    static let shared = FontLoader()
    static let handName = "Klee-Medium"
    @Published private(set) var ready = UIFont(name: FontLoader.handName, size: 12) != nil
    private var started = false

    func load() {
        guard !ready, !started else { return }
        started = true
        let desc = CTFontDescriptorCreateWithAttributes([kCTFontNameAttribute: FontLoader.handName] as CFDictionary)
        CTFontDescriptorMatchFontDescriptorsWithProgressHandler([desc] as CFArray, nil) { state, _ in
            if state == .didFinish {
                DispatchQueue.main.async { self.ready = UIFont(name: FontLoader.handName, size: 12) != nil }
            }
            return true
        }
    }
}
