import SwiftUI
import CoreBluetooth
import AVFoundation
import UIKit

/// iPhoneの許可画面のそっくりさん。押してほしいボタンを光らせて「ここを押して」と見せる
struct MockAlert: View {
    let title: String
    let message: String
    let buttons: [String]
    let pick: Int

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(title).font(.system(size: 15, weight: .semibold)).multilineTextAlignment(.center)
                Text(message).font(.system(size: 12)).multilineTextAlignment(.center).foregroundColor(.white.opacity(0.75))
            }
            .padding(.horizontal, 16).padding(.vertical, 16)
            ForEach(Array(buttons.enumerated()), id: \.offset) { i, b in
                Divider().overlay(Color.white.opacity(0.18))
                Text(b).font(.system(size: 16, weight: i == pick ? .semibold : .regular))
                    .foregroundColor(Color(red: 0.25, green: 0.55, blue: 1))
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(i == pick ? Color.white.opacity(0.14) : Color.clear)
                    .overlay(alignment: .trailing) {
                        if i == pick {
                            HStack(spacing: 4) {
                                Image(systemName: "hand.point.left.fill")
                                Text("ここ")
                            }
                            .font(.system(size: 13, weight: .semibold)).foregroundColor(.black)
                            .padding(.horizontal, 8).frame(height: 26).background(Capsule().fill(Theme.ink))
                            .offset(x: 72)
                        }
                    }
            }
        }
        .frame(width: 270)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(white: 0.17)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08)))
        .padding(.trailing, 60)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("このあと出る画面で「\(buttons[pick])」を押す")
    }
}

/// 許可の説明画面。何に使うか・何をしないかを短く、押すボタンを見せてから、iPhoneの許可画面を出す
struct PermissionStep: View {
    let icon: String
    let title: String
    let points: [String]
    let alert: MockAlert
    var note: String? = nil
    var allowTitle = "次へ"
    let allow: () -> Void
    let skip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Image(systemName: icon).font(.system(size: 36, weight: .semibold)).padding(.top, 36)
                    Text(title).font(.system(size: 26, weight: .bold)).padding(.top, 14)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(points, id: \.self) { p in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).padding(.top, 3)
                                Text(p).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 16)
                    Text("このあと出る画面で").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.mute).padding(.top, 28)
                    alert.frame(maxWidth: .infinity).padding(.top, 10)
                    if let n = note {
                        Text(n).font(.system(size: 13)).foregroundColor(Theme.mute).padding(.top, 14)
                    }
                }
            }
            PrimaryButton(title: allowTitle, action: allow).padding(.top, 10)
            Button("今はしない", action: skip)
                .font(.system(size: 15, weight: .bold)).foregroundColor(Theme.mute).frame(maxWidth: .infinity).frame(height: 46)
        }
    }
}

enum PermissionText {
    static let locationWhenInUse = MockAlert(
        title: "“Walkshake”に位置情報の使用を許可しますか？",
        message: "同じ場所にいた人とすれ違うために使います。位置そのものは誰にも見せません。",
        buttons: ["1度だけ許可", "アプリの使用中は許可", "許可しない"], pick: 1)
    static let locationAlways = MockAlert(
        title: "“Walkshake”にアプリを使用していないときも位置情報の使用を許可しますか？",
        message: "アプリを閉じている間もすれ違えるように使います。位置そのものは誰にも見せません。",
        buttons: ["“使用中のみ許可”のままにする", "“常に許可”に変更"], pick: 1)
    static let bluetooth = MockAlert(
        title: "“Walkshake”がBluetoothの使用を求めています",
        message: "近くにいる人とすれ違うために使います。",
        buttons: ["許可しない", "許可"], pick: 1)
    static let notifications = MockAlert(
        title: "“Walkshake”は通知を送信します。よろしいですか？",
        message: "通知方法は、テキスト、サウンド、アイコンバッジが利用できる可能性があります。",
        buttons: ["許可しない", "許可"], pick: 1)
    static let camera = MockAlert(
        title: "“Walkshake”がカメラへのアクセスを求めています",
        message: "投稿とストーリーを撮るのと、友達のQRコードを読むのに使います。",
        buttons: ["許可しない", "許可"], pick: 1)
    static let localNetwork = MockAlert(
        title: "“Walkshake”がローカルネットワーク上のデバイスの検索および接続を求めています",
        message: "「近くの人と」で、近くでアプリを開いている人を探します。",
        buttons: ["許可しない", "許可"], pick: 1)
}

/// カメラを初めて開くときの説明
struct CameraPermissionView: View {
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        PermissionStep(icon: "camera", title: "カメラ",
                       points: ["投稿とストーリーを撮る", "友達のQRコードを読む", "撮った写真の場所の情報は消してから送る"],
                       alert: PermissionText.camera) {
            AVCaptureDevice.requestAccess(for: .video) { _ in DispatchQueue.main.async { done() } }
        } skip: { dismiss() }
        .padding(.horizontal, 24).padding(.bottom, 16)
        .background(Theme.bg.ignoresSafeArea())
        .foregroundColor(Theme.ink)
    }
}

/// 許可が足りないときにホームの上に出す帯
struct PermissionBanner: View {
    @EnvironmentObject var app: AppModel
    var body: some View {
        if let t = text {
            Button {
                if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.circle").font(.system(size: 16, weight: .bold))
                    Text(t).font(.system(size: 13, weight: .semibold)).multilineTextAlignment(.leading)
                    Spacer()
                    Text("設定").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).frame(height: 30)
                        .background(Capsule().fill(Theme.ink)).foregroundColor(.black)
                }
                .padding(12).background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .foregroundColor(Theme.ink)
            .padding(.horizontal, 16).padding(.top, 8)
        }
    }

    private var text: String? {
        switch app.locationStatus {
        case .denied, .restricted: return "位置情報がオフなので、すれ違えない。設定で「常に」にして"
        case .authorizedWhenInUse: return "位置情報が「使用中のみ」なので、閉じてる間はすれ違えない。設定で「常に」にして"
        default: break
        }
        if CBManager.authorization == .denied { return "Bluetoothがオフなので、近くの人を見つけにくい。設定で許可して" }
        return nil
    }
}
