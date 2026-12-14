import SwiftUI

/// ナビゲーションバーを隠した画面でも、左端から矢印と同じ操作を行えるようにする。
/// 横スクロールや斜めのスクロール、途中で指を戻した操作は確定しない。
enum BackSwipe {
    static func matches(_ drag: DragGesture.Value) -> Bool {
        let dx = drag.translation.width
        return drag.startLocation.x <= 36 && dx > 1.6 * abs(drag.translation.height)
            && (dx >= 72 || (dx >= 36 && drag.predictedEndTranslation.width >= 110))
    }
}

private struct SwipeBack: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let onBack: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 16, coordinateSpace: .global)
                    .onEnded { drag in
                        guard BackSwipe.matches(drag) else { return }
                        if let onBack { onBack() } else { dismiss() }
                    }
            )
    }
}

extension View {
    @ViewBuilder func swipeBack(enabled: Bool = true, onBack: (() -> Void)? = nil) -> some View {
        if enabled { modifier(SwipeBack(onBack: onBack)) } else { self }
    }
}
