import Foundation

/// 位置を「だいたいのマス目」にする（7桁でおよそ150m四方）。サーバーには位置そのものは送らず、このマス目だけ送る
enum Geohash {
    private static let chars = Array("0123456789bcdefghjkmnpqrstuvwxyz")

    static func encode(lat: Double, lon: Double, precision: Int = 7) -> String {
        var latR = (-90.0, 90.0), lonR = (-180.0, 180.0)
        var out = "", bit = 0, ch = 0, even = true
        while out.count < precision {
            if even {
                let mid = (lonR.0 + lonR.1) / 2
                if lon >= mid { ch = (ch << 1) | 1; lonR.0 = mid } else { ch = ch << 1; lonR.1 = mid }
            } else {
                let mid = (latR.0 + latR.1) / 2
                if lat >= mid { ch = (ch << 1) | 1; latR.0 = mid } else { ch = ch << 1; latR.1 = mid }
            }
            even.toggle(); bit += 1
            if bit == 5 { out.append(chars[ch]); bit = 0; ch = 0 }
        }
        return out
    }
}
