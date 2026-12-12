import SwiftUI
import UIKit
import CoreLocation

/// 設定（自分タブの歯車）
struct SettingsView: View {
    @EnvironmentObject var app: AppModel
    @ObservedObject var log = Log.shared
    @Environment(\.dismiss) private var dismiss
    @State private var versionTaps = 0
    @State private var note: String?
    @State private var addLogin = false

    private var loginText: String {
        let l = app.me?.logins ?? []
        let t = [l.contains("apple") ? "Apple" : nil, l.contains("google") ? "Google" : nil].compactMap { $0 }
        return t.isEmpty ? "なし" : t.joined(separator: "・")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("すれ違う", isOn: Binding(get: { !app.paused }, set: { app.paused = !$0 }))
                    Toggle("移動中（電車・車）は記録しない", isOn: $app.noMoving)
                    Toggle("省電力", isOn: $app.powerSave)
                } header: { Text("すれ違い") }

                Section {
                    ForEach(app.zones) { z in
                        HStack { Image(systemName: "house").foregroundColor(Theme.mute); Text(z.label) }
                    }
                    .onDelete { app.zones.remove(atOffsets: $0) }
                    Menu {
                        ForEach(["自宅", "実家", "職場", "学校", "最寄り駅"], id: \.self) { l in
                            Button("今いる所を「\(l)」にする") {
                                note = app.addZoneHere(l) ? nil : "今の場所を取れなかった。少し待ってもう一度"
                            }
                        }
                    } label: { Label("場所を足す", systemImage: "plus") }
                    if let n = note { Text(n).font(.footnote).foregroundColor(Theme.heart) }
                } header: { Text("記録しない場所") } footer: { Text("この近くではすれ違わない。場所は少しずらして、このiPhoneの中だけに保存する") }

                Section {
                    Picker("まとめの通知", selection: $app.notifyHour) {
                        ForEach([7, 12, 18, 19, 20, 21, 22, 23], id: \.self) { h in Text("\(h)時").tag(h) }
                    }
                    Toggle("1年前の今日", isOn: $app.yearAgo)
                } header: { Text("通知") }

                Section {
                    HStack { Text("メール"); Spacer(); Text(app.me?.email ?? "なし").foregroundColor(Theme.mute) }
                    HStack { Text("Apple・Google"); Spacer(); Text(loginText).foregroundColor(Theme.mute) }
                    Button("ログイン方法を足す") { addLogin = true }
                    Toggle("IDで検索できる", isOn: Binding(get: { app.me?.profile.searchable ?? false }, set: { v in Task { _ = await app.updateProfile(["searchable": v]) } }))
                } header: { Text("アカウント") }

                Section {
                    statusRow("位置情報", locText, ok: app.locationStatus == .authorizedAlways)
                } header: { Text("許可") }

                Section {
                    Text("Walkshake 0.2（テスト版）").foregroundColor(Theme.mute)
                        .onTapGesture { versionTaps += 1; if versionTaps >= 5 { app.debug = true } }
                }

                if app.debug { debugSection }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
        }
        .foregroundColor(Theme.ink)
        .tint(Theme.ink)
        .sheet(isPresented: $addLogin) {
            VStack(alignment: .leading, spacing: 14) {
                Text("ログイン方法を足す").font(.system(size: 22, weight: .black)).padding(.top, 24)
                Text("機種変更や入れ直しのとき、このアカウントに戻れる").font(.system(size: 14)).foregroundColor(Theme.mute)
                Spacer()
                LoginButtons { _, _ in addLogin = false; Task { await app.refreshAll() } }
            }
            .padding(24).background(Theme.bg.ignoresSafeArea()).foregroundColor(Theme.ink)
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder private var debugSection: some View {
        Section {
            Toggle("見えるまでの遅延なし", isOn: $app.noDelay)
            Toggle("すれ違ったら通知", isOn: $app.notifyDebug)
            Toggle("Bluetooth", isOn: $app.bleOn)
            Button("今すぐ同期") { Task { await app.refreshAll() } }
            if let s = app.lastSync { Text("最後の同期 \(s.formatted(date: .omitted, time: .standard))").font(.footnote).foregroundColor(Theme.mute) }
            ForEach(app.encounters) { e in
                HStack { Text(e.name); Spacer(); Text(e.methods.map(AppModel.label).joined(separator: "・")).font(.caption).foregroundColor(Theme.mute) }
            }
            HStack {
                ShareLink(item: log.text()) { Label("ログを送る", systemImage: "square.and.arrow.up") }
                Spacer()
                Button(role: .destructive) { log.clear() } label: { Image(systemName: "trash") }
            }
            ForEach(log.lines.prefix(200)) { l in
                HStack(alignment: .top, spacing: 8) {
                    Text(l.at.formatted(date: .omitted, time: .standard)).font(.system(size: 11, design: .monospaced)).foregroundColor(Theme.mute)
                    Text(l.text).font(.system(size: 12))
                }
            }
            Button("テスト用を隠す") { app.debug = false; versionTaps = 0 }
        } header: { Text("テスト用") }
    }

    private var locText: String {
        switch app.locationStatus {
        case .authorizedAlways: return "常に"
        case .authorizedWhenInUse: return "使用中のみ"
        case .denied, .restricted: return "オフ"
        default: return "まだ"
        }
    }

    private func statusRow(_ t: String, _ v: String, ok: Bool) -> some View {
        Button {
            if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
        } label: {
            HStack {
                Text(t)
                Spacer()
                Text(v).foregroundColor(ok ? Theme.mute : Theme.heart)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.mute)
            }
        }
        .foregroundColor(Theme.ink)
    }
}

/// お知らせ（ベル）
struct NoticesView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var blocking: Notice?
    @State private var friends = false

    var body: some View {
        NavigationStack {
            List {
                if app.notices.isEmpty {
                    Text("まだお知らせはない").foregroundColor(Theme.mute)
                }
                ForEach(app.notices) { n in
                    HStack(spacing: 12) {
                        icon(n.kind).frame(width: 36, height: 36).background(Circle().fill(Theme.s1))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(AppModel.noticeText(n)).font(.system(size: 15, weight: n.t > app.noticesSeenAt ? .bold : .regular))
                            Text(Date(timeIntervalSince1970: n.t).ago).font(.caption).foregroundColor(Theme.mute)
                        }
                        Spacer()
                        if n.kind == "often" {
                            Button("すれ違わない") { blocking = n }.font(.system(size: 13, weight: .bold)).buttonStyle(.bordered).tint(Theme.ink)
                        } else if n.kind == "friend_req" {
                            Button("見る") { friends = true }.font(.system(size: 13, weight: .bold)).buttonStyle(.bordered).tint(Theme.ink)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("お知らせ").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("閉じる") { dismiss() } } }
            .refreshable { await app.refreshAll() }
        }
        .foregroundColor(Theme.ink)
        .onDisappear { app.noticesSeenAt = Date().timeIntervalSince1970 }
        .sheet(isPresented: $friends) { FriendsView() }
        .confirmationDialog("この人とは今後すれ違わない。相手には伝わらない", isPresented: Binding(get: { blocking != nil }, set: { if !$0 { blocking = nil } }), titleVisibility: .visible) {
            Button("すれ違わないようにする", role: .destructive) { if let o = blocking?.other { app.block(o) }; blocking = nil }
        }
    }

    @ViewBuilder private func icon(_ kind: String) -> some View {
        switch kind {
        case "like": Image(systemName: "heart.fill").foregroundColor(Theme.heart)
        case "react": Image(systemName: "face.smiling")
        case "comment": Image(systemName: "bubble.right")
        case "friend_req", "friend_ok": Image(systemName: "person.badge.plus")
        case "often": Image(systemName: "arrow.triangle.2.circlepath")
        default: Image(systemName: "bell")
        }
    }
}
