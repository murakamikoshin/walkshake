import SwiftUI
import UIKit
import CoreLocation

/// 自分：0.1 はテスト用の設定とログだけ（プロフィールや図鑑は次の版で）
struct MeView: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject var log = Log.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack { Logo(); Spacer() }.padding(.horizontal, 20).frame(height: 56)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        LetterIcon(name: app.name, size: 72)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name).font(.system(size: 20, weight: .heavy))
                            Text("今日 \(app.encounters.count)人").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.mute)
                        }
                    }
                    .padding(.horizontal, 16)

                    section("すれ違い")
                    VStack(spacing: 0) {
                        toggle("すれ違う", Binding(get: { !app.paused }, set: { app.paused = !$0 }))
                        toggle("Bluetooth", $app.bleOn)
                        toggle("位置を細かく取る（電池を使う）", $app.highAccuracy)
                        toggle("すれ違ったら通知（テスト用）", $app.notifyDebug)
                    }
                    .background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 16)

                    section("許可")
                    VStack(spacing: 0) {
                        statusRow("位置情報", locText, ok: app.locationStatus == .authorizedAlways)
                    }
                    .background(Theme.s1).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 16)

                    HStack {
                        section("ログ（テスト用）")
                        Spacer()
                        Button("今すぐ同期") { Task { await app.refresh() } }.font(.system(size: 13, weight: .bold))
                        ShareLink(item: log.text()) { Image(systemName: "square.and.arrow.up") }.padding(.leading, 12)
                        Button { log.clear() } label: { Image(systemName: "trash") }.padding(.leading, 12).padding(.trailing, 16)
                    }
                    .foregroundColor(Theme.ink)
                    if let s = app.lastSync {
                        Text("最後の同期 \(s.formatted(date: .omitted, time: .standard))").font(.system(size: 12)).foregroundColor(Theme.mute).padding(.horizontal, 16)
                    }
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(log.lines.prefix(300)) { l in
                            HStack(alignment: .top, spacing: 8) {
                                Text(l.at.formatted(date: .omitted, time: .standard)).font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.mute)
                                Text(l.text).font(.system(size: 12))
                            }
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 30)
                }
            }
        }
    }

    private var locText: String {
        switch app.locationStatus {
        case .authorizedAlways: return "常に"
        case .authorizedWhenInUse: return "使用中のみ（閉じてる間はすれ違えない）"
        case .denied, .restricted: return "オフ"
        default: return "まだ"
        }
    }

    private func section(_ t: String) -> some View {
        Text(t).font(.system(size: 13, weight: .heavy)).foregroundColor(Theme.mute).padding(.horizontal, 16)
    }

    private func toggle(_ t: String, _ b: Binding<Bool>) -> some View {
        Toggle(t, isOn: b).font(.system(size: 15, weight: .semibold)).tint(Theme.ink)
            .padding(.horizontal, 16).frame(minHeight: 52)
    }

    private func statusRow(_ t: String, _ v: String, ok: Bool) -> some View {
        Button {
            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
        } label: {
            HStack {
                Text(t).font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(v).font(.system(size: 13, weight: .bold)).foregroundColor(ok ? Theme.ink : Theme.heart)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.mute)
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
        }
        .foregroundColor(Theme.ink)
    }
}
