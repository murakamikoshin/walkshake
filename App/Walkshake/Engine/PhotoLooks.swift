import Foundation

/// 写真ごとの編集値。常に撮影時の画像を基準にする。
struct PhotoEdit: Equatable, Sendable {
    var look: PhotoLook?
    var intensity: Double = 1
    var percent: Int { Int((intensity * 100).rounded()) }
    var isOriginal: Bool { look == nil || intensity <= 0 }
}

struct PhotoLook: Identifiable, Equatable, Sendable {
    enum Effect: String, Sendable {
        case none, chrome, fade, instant, process, transfer, noir, tonal, mono
        case sepia, blur, pixel, comic, poster, edges, invert
    }

    let group: String
    let name: String
    var id: String { name }
    var effect: Effect = .none
    var light: Double = 0
    var contrast: Double = 1
    var saturation: Double = 1
    var warmth: Double = 0
    var tint: Double = 0
    var lift: Double = 0
    var vignette: Double = 0
    var glow: Double = 0

    static let groups = catalog.reduce(into: [String]()) { groups, look in
        if groups.last != look.group { groups.append(look.group) }
    }

    static let catalog: [Self] = [
        .init(group: "自然", name: "明るく", light: 0.06, contrast: 1.05, saturation: 1.12),
        .init(group: "自然", name: "木漏れ日", light: 0.04, saturation: 1.08, warmth: 0.09, tint: -0.04, glow: 0.12),
        .init(group: "自然", name: "澄んだ空", contrast: 1.08, saturation: 1.18, warmth: -0.06),
        .init(group: "自然", name: "素肌", light: 0.045, contrast: 0.96, saturation: 0.92, warmth: 0.04, tint: 0.03),
        .init(group: "自然", name: "新緑", contrast: 1.05, saturation: 1.24, tint: -0.09),
        .init(group: "自然", name: "陰影", light: -0.02, contrast: 1.17, saturation: 0.91, vignette: 0.6),

        .init(group: "フィルム", name: "フィルム", effect: .chrome, warmth: 0.09, vignette: 0.8),
        .init(group: "フィルム", name: "旅の朝", effect: .instant, light: 0.03, contrast: 1.09, warmth: -0.06),
        .init(group: "フィルム", name: "写し絵", effect: .fade, saturation: 0.72, warmth: 0.06, lift: 0.06),
        .init(group: "フィルム", name: "夏休み", effect: .process, light: 0.04, saturation: 1.15, warmth: 0.05),
        .init(group: "フィルム", name: "路地裏", effect: .transfer, contrast: 1.15, tint: -0.08, vignette: 1.2),
        .init(group: "フィルム", name: "感光", effect: .instant, saturation: 1.23, tint: 0.1, lift: 0.09, glow: 0.2),

        .init(group: "淡色", name: "ミルク", light: 0.07, contrast: 0.85, saturation: 0.79, warmth: 0.02, glow: 0.12),
        .init(group: "淡色", name: "桜色", light: 0.05, contrast: 0.92, saturation: 0.78, warmth: 0.05, tint: 0.13, lift: 0.07),
        .init(group: "淡色", name: "薄荷", light: 0.03, contrast: 0.95, saturation: 0.73, warmth: -0.08, tint: -0.12, lift: 0.09),
        .init(group: "淡色", name: "藤の花", contrast: 0.9, saturation: 0.8, warmth: -0.09, tint: 0.12, lift: 0.12),
        .init(group: "淡色", name: "白桃", light: 0.05, saturation: 0.88, warmth: 0.13, tint: 0.07, lift: 0.08, glow: 0.18),
        .init(group: "淡色", name: "朝もや", effect: .fade, light: 0.05, warmth: -0.05, glow: 0.3),

        .init(group: "暖色", name: "朝焼け", light: 0.04, contrast: 1.05, warmth: 0.16, tint: 0.05),
        .init(group: "暖色", name: "はちみつ", light: 0.02, saturation: 1.18, warmth: 0.19, tint: -0.04, glow: 0.13),
        .init(group: "暖色", name: "珈琲", contrast: 1.13, saturation: 0.63, warmth: 0.18, vignette: 0.85),
        .init(group: "暖色", name: "夕映え", contrast: 1.1, saturation: 1.26, warmth: 0.22, tint: 0.1, vignette: 0.48),
        .init(group: "暖色", name: "灯火", light: -0.08, warmth: 0.26, vignette: 1.4, glow: 0.33),
        .init(group: "暖色", name: "素焼き", effect: .transfer, saturation: 0.95, warmth: 0.12, lift: 0.08),

        .init(group: "寒色", name: "氷河", light: 0.05, contrast: 1.06, saturation: 0.72, warmth: -0.17),
        .init(group: "寒色", name: "波打ち際", contrast: 1.08, saturation: 1.22, warmth: -0.13, tint: -0.09),
        .init(group: "寒色", name: "群青", light: -0.025, contrast: 1.14, warmth: -0.23, tint: 0.02, vignette: 0.65),
        .init(group: "寒色", name: "雨上がり", effect: .fade, saturation: 0.75, warmth: -0.13, tint: -0.05),
        .init(group: "寒色", name: "雪明かり", light: 0.1, saturation: 0.48, warmth: -0.08, lift: 0.045, glow: 0.18),
        .init(group: "寒色", name: "青磁", contrast: 0.97, saturation: 0.56, warmth: -0.1, tint: -0.13, lift: 0.04),

        .init(group: "夜景", name: "ネオン", contrast: 1.15, saturation: 1.43, warmth: -0.08, tint: 0.08, glow: 0.35),
        .init(group: "夜景", name: "街灯", light: 0.04, contrast: 1.12, warmth: 0.13, vignette: 0.75, glow: 0.45),
        .init(group: "夜景", name: "紫苑", contrast: 1.08, warmth: -0.16, tint: 0.18, vignette: 0.98, glow: 0.28),
        .init(group: "夜景", name: "月光", light: 0.035, saturation: 0.46, warmth: -0.19, vignette: 1.05, glow: 0.19),
        .init(group: "夜景", name: "終電", effect: .process, contrast: 1.19, warmth: -0.09, tint: -0.1, vignette: 0.8),
        .init(group: "夜景", name: "夜ふかし", light: 0.09, contrast: 0.94, saturation: 1.17, lift: 0.035),

        .init(group: "レトロ", name: "セピア", effect: .sepia, vignette: 0.6),
        .init(group: "レトロ", name: "喫茶店", effect: .instant, warmth: 0.1, vignette: 1.1),
        .init(group: "レトロ", name: "古書", effect: .sepia, contrast: 0.92, saturation: 0.61, lift: 0.12),
        .init(group: "レトロ", name: "絵はがき", effect: .transfer, contrast: 1.1, saturation: 1.26, tint: 0.06),
        .init(group: "レトロ", name: "昭和", effect: .process, saturation: 0.82, warmth: 0.11, lift: 0.07, vignette: 1.3),
        .init(group: "レトロ", name: "色あせ", effect: .fade, contrast: 0.89, saturation: 0.55, tint: 0.06),

        .init(group: "映画", name: "銀幕", effect: .chrome, contrast: 1.12, saturation: 0.73, lift: 0.05),
        .init(group: "映画", name: "砂漠", contrast: 1.24, saturation: 0.81, warmth: 0.2, tint: -0.06, lift: 0.07),
        .init(group: "映画", name: "深海", light: -0.06, contrast: 1.14, saturation: 0.76, warmth: -0.2, tint: -0.14, vignette: 1.25),
        .init(group: "映画", name: "追憶", effect: .instant, saturation: 0.64, tint: 0.075, glow: 0.24),
        .init(group: "映画", name: "都会", effect: .chrome, contrast: 1.17, warmth: -0.13, tint: -0.05, vignette: 0.75),
        .init(group: "映画", name: "余韻", light: -0.04, contrast: 1.23, saturation: 0.64, tint: 0.04, lift: 0.13, vignette: 1.2),

        .init(group: "白黒", name: "モノクロ", effect: .noir),
        .init(group: "白黒", name: "銀塩", effect: .mono, contrast: 1.15, lift: 0.065, vignette: 0.9),
        .init(group: "白黒", name: "鉛筆", effect: .tonal, light: 0.055, contrast: 0.95),
        .init(group: "白黒", name: "墨", effect: .noir, contrast: 1.28, vignette: 1.4),
        .init(group: "白黒", name: "青写真", effect: .mono, warmth: -0.2, lift: 0.06),
        .init(group: "白黒", name: "白昼夢", effect: .tonal, light: 0.025, warmth: 0.07, glow: 0.42),

        .init(group: "特殊", name: "ぼかす", effect: .blur),
        .init(group: "特殊", name: "モザイク", effect: .pixel),
        .init(group: "特殊", name: "コミック", effect: .comic),
        .init(group: "特殊", name: "ポスター", effect: .poster, saturation: 1.22),
        .init(group: "特殊", name: "輪郭", effect: .edges),
        .init(group: "特殊", name: "ネガ", effect: .invert)
    ]
}
