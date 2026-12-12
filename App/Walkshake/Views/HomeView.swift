import SwiftUI

/// ホーム：上にストーリーの並び（先頭は「近くの人と」）、下に今日すれ違った人。
/// 0.1 はまだ写真がないので、下は人の一覧。テスト版だけ、何で拾えたかを小さく出す
struct HomeView: View {
    @EnvironmentObject var app: AppModel
    @State private var showNearby = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Logo()
                Spacer()
                if app.paused {
                    Text("すれ違い停止中").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.mute)
                }
            }
            .padding(.horizontal, 20).frame(height: 56)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    tray
                    Divider().background(Theme.s2).padding(.top, 6)
                    if app.encounters.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "figure.walk").font(.system(size: 34)).foregroundColor(Theme.mute)
                            Text("まだ誰ともすれ違ってない").font(.system(size: 16, weight: .bold))
                        }
                        .frame(maxWidth: .infinity).padding(.top, 70)
                    } else {
                        ForEach(app.encounters) { e in row(e) }
                    }
                }
            }
            .refreshable { await app.refresh() }
        }
        .fullScreenCover(isPresented: $showNearby) { NearbyView() }
    }

    private var tray: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                Button { showNearby = true } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.s1).frame(width: 64, height: 64)
                            .overlay(Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 24, weight: .semibold)))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color(white: 0.42), lineWidth: 2))
                        Text("近くの人と").font(.system(size: 12, weight: .bold))
                    }
                }
                .accessibilityLabel("近くの人とすれ違う")
                ForEach(app.encounters) { e in
                    VStack(spacing: 6) {
                        LetterIcon(name: e.name, size: 64)
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.ink, lineWidth: 2.5).padding(-4))
                            .overlay(alignment: .topTrailing) {
                                if e.times > 1 {
                                    Text(e.times <= 3 ? "\(e.times)回目" : "4回目+").font(.system(size: 10, weight: .heavy))
                                        .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.ink).foregroundColor(.black)
                                        .clipShape(Capsule()).offset(x: 6, y: -8)
                                }
                            }
                            .padding(4)
                        Text(e.name).font(.system(size: 12, weight: .bold)).lineLimit(1).frame(width: 72)
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
    }

    private func row(_ e: Encounter) -> some View {
        HStack(spacing: 12) {
            LetterIcon(name: e.name, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.name).font(.system(size: 15, weight: .bold))
                Text(e.last.ago).font(.system(size: 13)).foregroundColor(Theme.mute)
            }
            Spacer()
            // テスト版だけ：何で拾えたか
            Text(e.methods.map(AppModel.label).joined(separator: "・"))
                .font(.system(size: 11, weight: .bold)).foregroundColor(Theme.mute)
                .padding(.horizontal, 8).padding(.vertical, 4).background(Theme.s1).clipShape(Capsule())
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }
}
