import SwiftUI
import UIKit
import BackgroundTasks

/// Walkshake（実機テスト版 0.1）
/// まず確かめたいのは「本当にすれ違いが起きるか」。画面は試作どおりのホームと「近くの人と」と、確認用のログ画面だけ。
@main
struct WalkshakeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var app = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, p in
            if p == .active { app.becameActive() }
            if p == .background { app.wentBackground() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // 位置やBluetoothでアプリが裏で起こされたときも、すれ違いの仕組みを動かし直す
        if launchOptions?[.location] != nil { Log.add("位置の変化でアプリが起こされた") }
        if launchOptions?[.bluetoothCentrals] != nil || launchOptions?[.bluetoothPeripherals] != nil { Log.add("Bluetoothでアプリが起こされた") }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: AppModel.syncTaskID, using: nil) { task in
            AppModel.shared.handleBackgroundSync(task as! BGAppRefreshTask)
        }
        AppModel.shared.startEnginesIfReady()
        return true
    }
}
