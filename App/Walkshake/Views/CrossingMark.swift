import SwiftUI

/// 逆向きの二つの道と、その先を歩く二人。方角や受信強度を示すものではない。
struct CrossingMark: View {
    var body: some View {
        GeometryReader { box in
            let w = box.size.width
            let h = box.size.height
            let d = min(w * 0.23, h * 0.29)
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: 0.09*w, y: 0.78*h))
                    path.addCurve(to: CGPoint(x: 0.89*w, y: 0.22*h),
                                  control1: CGPoint(x: 0.51*w, y: 0.78*h),
                                  control2: CGPoint(x: 0.49*w, y: 0.22*h))
                    path.move(to: CGPoint(x: 0.09*w, y: 0.22*h))
                    path.addCurve(to: CGPoint(x: 0.89*w, y: 0.78*h),
                                  control1: CGPoint(x: 0.51*w, y: 0.22*h),
                                  control2: CGPoint(x: 0.49*w, y: 0.78*h))
                }
                .stroke(style: StrokeStyle(lineWidth: d * 0.45, lineCap: .round))
                Circle().frame(width: d, height: d).position(x: 0.12*w, y: 0.22*h)
                Circle().frame(width: d, height: d).position(x: 0.88*w, y: 0.22*h)
            }
        }
        .accessibilityHidden(true)
    }
}

struct TodayButton: View {
    @EnvironmentObject private var app: AppModel
    @EnvironmentObject private var nav: Nav
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let count = app.todayHome?.people.count
        let value = count.map { "\($0)人" } ?? "—"
        let status = app.paused ? "停止中" : "今日"
        let color = app.paused || count == nil ? Theme.bare : Theme.acc
        Button { nav.push(.encountersList) } label: {
            HStack(spacing: 5) {
                if app.paused {
                    Image(systemName: "pause.fill").font(.caption2.bold())
                } else {
                    CrossingMark().frame(width: 21, height: 17)
                }
                ViewThatFits(in: .horizontal) {
                    Text("\(status) \(value)").fixedSize()
                    Text(value).minimumScaleFactor(0.75)
                }
                .lineLimit(1)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .contentTransition(.numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.24), value: count)
            }
            .foregroundStyle(color)
            .padding(.horizontal, 11).frame(minHeight: 30)
            .background(color.opacity(0.11), in: Capsule())
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .buttonStyle(PressStyle())
        .accessibilityLabel("今日のすれ違い")
        .accessibilityValue((app.paused ? "記録停止中、" : "") + (count == nil ? "未取得" : value))
        .accessibilityHint("今日すれ違った人の一覧を開きます")
    }
}
