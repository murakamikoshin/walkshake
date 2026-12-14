import Foundation
import MultipeerConnectivity

/// 「近くの人と」。この画面を開いている間だけ、近くで同じ画面を開いている人を探して、見つけたそばからすれ違う。
/// 接続はしない（相手のIDと名前を受け取るだけ）。
final class NearbyEngine: NSObject {
    static let serviceType = "walkshake"
    var onFound: (_ uid: String, _ name: String, _ seconds: Double) -> Void = { _, _, _ in }
    /// ローカルネットワークの許可がないなどで探せないとき
    var onFail: () -> Void = {}

    private var peer: MCPeerID?
    private var adv: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var startedAt = Date()
    private var seen = Set<String>()
    private var myUid = ""

    func start(uid: String, name: String) {
        stop()
        myUid = uid
        startedAt = Date()
        seen = []
        let p = MCPeerID(displayName: String(uid.prefix(8)))
        peer = p
        let a = MCNearbyServiceAdvertiser(peer: p, discoveryInfo: ["u": uid, "n": String(name.prefix(20))], serviceType: Self.serviceType)
        a.delegate = self
        a.startAdvertisingPeer()
        adv = a
        let b = MCNearbyServiceBrowser(peer: p, serviceType: Self.serviceType)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
        Log.add("近くの人と 開始")
    }

    func stop() {
        adv?.stopAdvertisingPeer(); browser?.stopBrowsingForPeers()
        if adv != nil { Log.add("近くの人と 終了") }
        adv = nil; browser = nil; peer = nil
    }
}

extension NearbyEngine: MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(false, nil)
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        Log.add("近くの人と：合図を出せない \(error.localizedDescription)")
        DispatchQueue.main.async { self.onFail() }
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        guard let u = info?["u"], u != myUid, !seen.contains(u) else { return }
        seen.insert(u)
        let secs = Date().timeIntervalSince(startedAt)
        DispatchQueue.main.async { self.onFound(u, info?["n"] ?? "だれか", secs) }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        Log.add("近くの人と：探せない \(error.localizedDescription)")
        DispatchQueue.main.async { self.onFail() }
    }
}
