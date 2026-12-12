import Foundation
import CoreMotion

/// 移動中（電車・車）かどうか。「移動中は記録しない」に使う
final class MotionEngine {
    private let m = CMMotionActivityManager()
    private(set) var moving = false
    var available: Bool { CMMotionActivityManager.isActivityAvailable() }

    func start() {
        guard available else { return }
        m.startActivityUpdates(to: .main) { [weak self] a in
            guard let a else { return }
            let now = a.automotive && a.confidence != .low
            if now != self?.moving { Log.add(now ? "乗り物で移動中（記録しない）" : "乗り物の移動が終わった") }
            self?.moving = now
        }
    }

    func stop() { m.stopActivityUpdates(); moving = false }
}
