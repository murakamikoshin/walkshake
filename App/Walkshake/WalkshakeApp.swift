import SwiftUI
import UIKit
import BackgroundTasks
import UserNotifications

/// Walkshake（完全版テスト 0.2）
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
                .onOpenURL { url in
                    // walkshake://u/<ID>（招待リンク・QR）
                    if url.scheme == "walkshake", url.host == "u", let h = url.pathComponents.last, h != "/" { app.pendingInvite = h }
                }
        }
        .onChange(of: phase) { _, p in
            if p == .active { app.becameActive() }
            if p == .background { app.wentBackground() }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let account = info["account"] as? String, let target = info["target"] as? String else {
            completionHandler()
            return
        }
        Task { @MainActor in
            let app = AppModel.shared
            if account == app.uid && app.registered { app.alertDestination = target }
            completionHandler()
        }
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // 位置やBluetoothでアプリが裏で起こされたときも、すれ違いの仕組みを動かし直す
        if launchOptions?[.location] != nil { Log.add("位置の変化でアプリが起こされた") }
        if launchOptions?[.bluetoothCentrals] != nil || launchOptions?[.bluetoothPeripherals] != nil { Log.add("Bluetoothでアプリが起こされた") }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: AppModel.syncTaskID, using: nil) { task in
            let t = task as! BGAppRefreshTask
            Task { @MainActor in AppModel.shared.handleBackgroundSync(t) }
        }
        AppModel.shared.startEnginesIfReady()
        return true
    }
}
