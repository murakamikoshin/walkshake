import Foundation
import CoreBluetooth

/// Bluetoothでのすれ違い。
/// 自分は「Walkshakeの合図」を出し続け、同時にまわりの合図を探す。見つけたら一瞬つないで、相手の合言葉（15分ごとに変わる）を読む。
/// 合言葉はサーバーだけが誰のものか分かる。名前やIDは電波に乗せない。
/// iPhoneはアプリが裏にいるとBluetoothに制限がかかるので、どこまで拾えるかを実機で確かめるのが、このテスト版の目的。
final class BLEEngine: NSObject {
    static let serviceUUID = CBUUID(string: "7A1E5C10-4B3D-4E2A-9F60-6B8D2C0A57E1")
    static let tokenUUID = CBUUID(string: "7A1E5C11-4B3D-4E2A-9F60-6B8D2C0A57E1")

    var tokenProvider: () -> String = { "" }
    var onSeen: (_ token: String, _ rssi: Int) -> Void = { _, _ in }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheralManager!
    private var tokenChar: CBMutableCharacteristic?
    private var connecting: [UUID: CBPeripheral] = [:]
    private var rssiOf: [UUID: Int] = [:]
    private var lastRead: [UUID: Date] = [:]
    private var running = false

    func start() {
        guard !running else { return }
        running = true
        central = CBCentralManager(delegate: self, queue: nil, options: [CBCentralManagerOptionRestoreIdentifierKey: "walkshake.central"])
        peripheral = CBPeripheralManager(delegate: self, queue: nil, options: [CBPeripheralManagerOptionRestoreIdentifierKey: "walkshake.peripheral"])
        Log.add("Bluetooth 開始")
    }

    func stop() {
        guard running else { return }
        running = false
        if central?.state == .poweredOn {
            central.stopScan()
            for p in connecting.values { p.delegate = nil; central.cancelPeripheralConnection(p) }
        }
        if peripheral?.state == .poweredOn {
            peripheral.stopAdvertising()
            peripheral.removeAllServices()
        }
        central?.delegate = nil
        peripheral?.delegate = nil
        tokenChar = nil
        connecting.removeAll()
        rssiOf.removeAll()
        lastRead.removeAll()
        central = nil
        peripheral = nil
        Log.add("Bluetooth 停止")
    }

    private func scan() {
        guard running, central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: [Self.serviceUUID], options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    private func advertise() {
        guard running, peripheral.state == .poweredOn else { return }
        if tokenChar == nil {
            let c = CBMutableCharacteristic(type: Self.tokenUUID, properties: [.read], value: nil, permissions: [.readable])
            let s = CBMutableService(type: Self.serviceUUID, primary: true)
            s.characteristics = [c]
            peripheral.removeAllServices()
            peripheral.add(s)
            tokenChar = c
        }
        if !peripheral.isAdvertising {
            peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [Self.serviceUUID]])
        }
    }

    private func finish(_ p: CBPeripheral) {
        guard running, connecting[p.identifier] === p else { return }
        connecting[p.identifier] = nil
        rssiOf[p.identifier] = nil
        central.cancelPeripheralConnection(p)
    }
}

extension BLEEngine: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        Log.add("Bluetooth（探す側）を復元")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard running, central === self.central else { return }
        switch central.state {
        case .poweredOn: scan()
        case .poweredOff: Log.add("Bluetoothがオフ")
        case .unauthorized: Log.add("Bluetoothが許可されていない")
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard running, central === self.central else { return }
        let id = p.identifier
        if let t = lastRead[id], Date().timeIntervalSince(t) < 600 { return }   // 同じ相手は10分あける
        if connecting[id] != nil { return }
        connecting[id] = p
        rssiOf[id] = RSSI.intValue
        p.delegate = self
        central.connect(p, options: nil)
        // つながらないまま止まらないように10秒で打ち切る
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self, weak p] in
            guard let self, let p, self.connecting[id] === p else { return }
            self.finish(p)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        guard running, central === self.central, connecting[p.identifier] === p else { return }
        p.discoverServices([Self.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        guard running, central === self.central else { return }
        connecting[p.identifier] = nil
        rssiOf[p.identifier] = nil
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard running, connecting[p.identifier] === p else { return }
        guard let s = p.services?.first(where: { $0.uuid == Self.serviceUUID }) else { finish(p); return }
        p.discoverCharacteristics([Self.tokenUUID], for: s)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard running, connecting[p.identifier] === p else { return }
        guard let c = s.characteristics?.first(where: { $0.uuid == Self.tokenUUID }) else { finish(p); return }
        p.readValue(for: c)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard running, connecting[p.identifier] === p else { return }
        defer { finish(p) }
        guard let d = c.value, let token = String(data: d, encoding: .utf8), !token.isEmpty else { return }
        lastRead[p.identifier] = Date()
        onSeen(token, rssiOf[p.identifier] ?? 0)
    }
}

extension BLEEngine: CBPeripheralManagerDelegate {
    func peripheralManager(_ peripheral: CBPeripheralManager, willRestoreState dict: [String: Any]) {
        Log.add("Bluetooth（合図を出す側）を復元")
        if let services = dict[CBPeripheralManagerRestoredStateServicesKey] as? [CBMutableService],
           let c = services.first?.characteristics?.first as? CBMutableCharacteristic {
            tokenChar = c
        }
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard running, peripheral === self.peripheral else { return }
        if peripheral.state == .poweredOn { advertise() } else { tokenChar = nil }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveRead request: CBATTRequest) {
        guard running, peripheral === self.peripheral, request.characteristic.uuid == Self.tokenUUID else { peripheral.respond(to: request, withResult: .attributeNotFound); return }
        let data = Data(tokenProvider().utf8)
        guard request.offset <= data.count else { peripheral.respond(to: request, withResult: .invalidOffset); return }
        request.value = data.subdata(in: request.offset..<data.count)
        peripheral.respond(to: request, withResult: .success)
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        if let error { Log.add("合図を出せない: \(error.localizedDescription)") }
    }
}
