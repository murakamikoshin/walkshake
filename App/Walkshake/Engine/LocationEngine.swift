import Foundation
import CoreLocation

/// 位置でのすれ違い。「同じ時間に同じマス目（約150m四方）にいた」人どうしを、サーバーが照合する。
/// 送るのはマス目と時刻だけ。省電力（大きく動いたときだけ）と高精度（50m動くごと）を切り替えて、電池と拾える数を比べる。
final class LocationEngine: NSObject, CLLocationManagerDelegate {
    var onCell: (_ cell: String, _ at: Date, _ coord: CLLocationCoordinate2D) -> Void = { _, _, _ in }
    private(set) var lastCoordinate: CLLocationCoordinate2D?
    var onFix: (CLLocationCoordinate2D) -> Void = { _ in }
    var onAuthChange: (CLAuthorizationStatus) -> Void = { _ in }

    private let m = CLLocationManager()
    private var running = false
    private var lastCell = ""
    private var lastSent = Date.distantPast
    private(set) var highAccuracy = false

    override init() {
        super.init()
        m.delegate = self
        m.pausesLocationUpdatesAutomatically = true
        m.activityType = .other
    }

    var status: CLAuthorizationStatus { m.authorizationStatus }

    /// 1回目：「アプリの使用中は許可」を出す
    func requestWhenInUse() { m.requestWhenInUseAuthorization() }
    /// 2回目：「“常に許可”に変更」を出す（使用中を許可したあとで、説明の画面から呼ぶ）
    func requestAlways() { m.requestAlwaysAuthorization() }
    func requestPermission() {
        if m.authorizationStatus == .notDetermined { m.requestWhenInUseAuthorization() }
        else if m.authorizationStatus == .authorizedWhenInUse { m.requestAlwaysAuthorization() }
    }

    func start(highAccuracy: Bool) {
        running = true
        self.highAccuracy = highAccuracy
        guard m.authorizationStatus == .authorizedAlways || m.authorizationStatus == .authorizedWhenInUse else { return }
        m.allowsBackgroundLocationUpdates = m.authorizationStatus == .authorizedAlways
        m.showsBackgroundLocationIndicator = false
        m.startMonitoringSignificantLocationChanges()
        m.startMonitoringVisits()
        if highAccuracy {
            m.desiredAccuracy = kCLLocationAccuracyHundredMeters
            m.distanceFilter = 50
            m.startUpdatingLocation()
        } else {
            m.stopUpdatingLocation()
        }
        Log.add("位置 開始（\(highAccuracy ? "高精度" : "省電力")・\(m.authorizationStatus == .authorizedAlways ? "常に" : "使用中のみ")）")
    }

    /// 画面を開いたときに一度だけ今の位置を取る
    func nudge() {
        guard running else { return }
        guard m.authorizationStatus == .authorizedAlways || m.authorizationStatus == .authorizedWhenInUse else { return }
        m.requestLocation()
    }

    func stop() {
        running = false
        lastCoordinate = nil
        lastCell = ""
        m.stopUpdatingLocation()
        m.stopMonitoringSignificantLocationChanges()
        m.stopMonitoringVisits()
        Log.add("位置 停止")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        onAuthChange(manager.authorizationStatus)
        if running { start(highAccuracy: highAccuracy) }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last, l.horizontalAccuracy > 0, l.horizontalAccuracy < 250 else { return }
        report(l.coordinate, at: l.timestamp, why: "位置")
    }

    func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        guard visit.horizontalAccuracy < 250 else { return }
        report(visit.coordinate, at: Date(), why: "滞在")
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // 一時的に取れないのはよくあるので、ログだけ残す
        if (error as? CLError)?.code != .locationUnknown { Log.add("位置エラー: \(error.localizedDescription)") }
    }

    private func report(_ c: CLLocationCoordinate2D, at: Date, why: String) {
        guard running else { return }
        lastCoordinate = c
        onFix(c)
        let cell = Geohash.encode(lat: c.latitude, lon: c.longitude, precision: 7)
        // 同じマス目なら4分に1回まで
        if cell == lastCell && Date().timeIntervalSince(lastSent) < 240 { return }
        lastCell = cell; lastSent = Date()
        onCell(cell, at, c)
    }
}
