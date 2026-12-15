import MapKit
import SwiftUI

extension CityZone {
    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    var color: Color { [Color.mint, Theme.acc, .green, .yellow, .orange][level - 1] }
    var label: String { ["穏やか", "活発", "にぎやか", "盛況", "大盛況"][level - 1] }
}
extension Gathering {
    var coordinate: CLLocationCoordinate2D? {
        guard let lat, let lon else { return nil }
        return .init(latitude: lat, longitude: lon)
    }
}

private func focusRegion(_ c: CLLocationCoordinate2D) -> MapCameraPosition {
    .region(MKCoordinateRegion(center: c, latitudinalMeters: 6500, longitudinalMeters: 6500))
}

struct CityPeek: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    var body: some View {
        let zone = app.city?.zones.first { $0.age == 0 }
        let event = app.city?.events.first { $0.coordinate != nil && $0.ends > Date() }
        let focus = event?.coordinate ?? zone?.coordinate ?? app.loc.lastCoordinate
        Button {
            nav.select(.map)
        } label: {
            ZStack(alignment: .bottomLeading) {
                Map(position: .constant(focus.map(focusRegion) ?? .automatic), interactionModes: []) {
                    if let zone {
                        MapCircle(center: zone.coordinate, radius: 600).foregroundStyle(zone.color.opacity(0.65))
                    }
                    if let e = event, let c = e.coordinate { Marker(e.title, coordinate: c).tint(Theme.acc) }
                }.mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll)).mapControlVisibility(.hidden)
                    .environment(\.colorScheme, .dark).allowsHitTesting(false)
                LinearGradient(
                    colors: [.black.opacity(0.06), .black.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("街のいま", systemImage: "map.fill").font(.headline)
                        Text(
                            app.cityError
                                ? "地図を開いて再読み込み" : (event?.title ?? (zone == nil ? "イベントを探す・開く" : "にぎわうエリアを見る"))
                        ).lineLimit(1).font(.subheadline)
                    }
                    Spacer()
                    Image(systemName: "arrow.up.right").padding(11).background(Theme.acc, in: Circle()).foregroundStyle(
                        Color.black)
                }.padding(16)
            }.frame(height: 160).clipShape(RoundedRectangle(cornerRadius: 22))
        }.buttonStyle(.plain).task { await app.loadCity() }
    }
}

struct CityMapView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var nav: Nav
    @State private var position: MapCameraPosition = .automatic
    @State private var age = 0
    @State private var tab = 0
    @State private var selected: CityZone?
    @State private var focused = false
    @State private var placeName = ""
    private var zones: [CityZone] { (app.city?.zones ?? []).filter { $0.age == age } }
    private var events: [Gathering] {
        (app.city?.events ?? []).filter { tab == 0 ? $0.lat != nil && $0.ends > Date() : $0.joined == 1 }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("街のいま").font(.title2.bold())
                    Spacer()
                    Button {
                        nav.push(.joinEvent)
                    } label: {
                        Image(systemName: "qrcode.viewfinder").font(.title2).frame(width: 44, height: 44)
                    }.accessibilityLabel("招待コードで参加")
                    Button {
                        nav.push(.host)
                    } label: {
                        Label("開催", systemImage: "plus").font(.subheadline.bold()).padding(.horizontal, 15).frame(
                            height: 42
                        ).background(Theme.acc, in: Capsule()).foregroundStyle(Color.black)
                    }
                }
                map
                Picker("集計時間", selection: $age) {
                    Text("最新").tag(0)
                    Text("30分前").tag(1)
                    Text("1時間前").tag(2)
                }.pickerStyle(.segmented).onChange(of: age) { _, _ in selected = nil }
                if app.cityError {
                    Btn("再読み込み") { Task { await app.loadCity() } }
                } else if let c = app.city {
                    HStack {
                        Text(Date(timeIntervalSince1970: c.asOf - Double(age * 1800)), style: .time)
                        Text("までの30分間")
                        Spacer()
                        Text("少")
                        ForEach(1...5, id: \.self) { n in
                            Circle().fill(CityZone(x: 0, y: 0, age: 0, level: n, rising: 0).color).frame(
                                width: 9, height: 9)
                        }
                        Text("多")
                    }.font(.caption).foregroundStyle(Theme.quiet)
                    if zones.isEmpty {
                        Hint("この時間帯は表示できるエリアがありません。10人未満の場所は表示されません。")
                    } else {
                        Text("にぎわうエリア").font(.headline)
                        leaders
                        if let selected, zones.contains(where: { $0.id == selected.id }) {
                            Label(
                                placeName.isEmpty ? "地図でエリアを確認" : placeName + " 周辺", systemImage: "mappin.circle.fill"
                            )
                            .font(.subheadline.bold()).task(id: selected.id) {
                                placeName = ""
                                let center = CLLocation(latitude: selected.lat, longitude: selected.lon)
                                let result = try? await CLGeocoder().reverseGeocodeLocation(center)
                                if let place = result?.first, !Task.isCancelled {
                                    placeName = [place.locality, place.subLocality].compactMap { $0 }.joined()
                                }
                            }
                        }
                    }
                } else {
                    ProgressView()
                }
                Picker("イベント", selection: $tab) {
                    Text("公開イベント").tag(0)
                    Text("参加・主催").tag(1)
                }.pickerStyle(.segmented)
                if events.isEmpty {
                    Hint(tab == 0 ? "公開イベントはまだありません。右上の「＋ 開催」から最初のイベントを開けます。" : "招待コードや地図からイベントに参加できます。")
                }
                ForEach(events) { e in
                    Button {
                        nav.push(.event(e.id))
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: e.badge).font(.title2).foregroundStyle(Theme.acc).frame(
                                width: 46, height: 46
                            ).background(Theme.acc.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 4) {
                                Text(e.title).font(.headline).lineLimit(1)
                                Text(e.phase + " · " + e.venue).lineLimit(1).font(.caption).foregroundStyle(Theme.quiet)
                            }
                            Spacer()
                            Text("\(e.participants)人").font(.caption.bold())
                            Image(systemName: "chevron.right").font(.caption)
                        }.padding(14).background(Theme.well, in: RoundedRectangle(cornerRadius: 18))
                    }.buttonStyle(.plain)
                }
                CommunityToggle(heat: true)
            }.padding(.horizontal, 16).padding(.bottom, 20)
        }.refreshable {
            await app.loadCity()
            await app.loadNetwork()
        }
        .task {
            await app.loadNetwork()
            while !Task.isCancelled {
                await app.loadCity()
                if !focused && app.city != nil {
                    if let center = app.loc.lastCoordinate ?? zones.first?.coordinate ?? events.first?.coordinate {
                        position = focusRegion(center)
                    }
                    focused = true
                }
                do { try await Task.sleep(for: .seconds(120)) } catch { return }
            }
        }
    }
    private var map: some View {
        Map(position: $position) {
            ForEach(zones) { z in
                MapCircle(center: z.coordinate, radius: 820).foregroundStyle(z.color.opacity(0.14))
                MapCircle(center: z.coordinate, radius: 520).foregroundStyle(z.color.opacity(0.25))
                MapCircle(center: z.coordinate, radius: 285).foregroundStyle(z.color.opacity(0.60))
                if z.rising == 1 {
                    Annotation("急上昇", coordinate: z.coordinate) {
                        Image(systemName: "bolt.fill").foregroundStyle(.white)
                    }
                }
            }
            ForEach(events) { e in
                if let c = e.coordinate {
                    Annotation(e.title, coordinate: c) {
                        Button {
                            nav.push(.event(e.id))
                        } label: {
                            Image(systemName: e.official == 1 ? "checkmark.seal.fill" : e.badge).padding(11).background(
                                .black, in: Circle()
                            ).foregroundStyle(Theme.acc).overlay(Circle().stroke(Theme.acc, lineWidth: 2))
                        }.accessibilityLabel(e.title)
                    }
                }
            }
        }.mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll)).environment(\.colorScheme, .dark)
            .frame(height: 320).clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(alignment: .topTrailing) {
                if let here = app.loc.lastCoordinate {
                    Button {
                        position = focusRegion(here)
                    } label: {
                        Image(systemName: "location.fill").frame(width: 44, height: 44).background(
                            .ultraThinMaterial, in: Circle())
                    }.accessibilityLabel("現在地周辺").padding(12)
                }
            }
    }
    private var leaders: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(Array(zones.prefix(5).enumerated()), id: \.element.id) { rank, z in
                    Button {
                        position = focusRegion(z.coordinate)
                        selected = z
                    } label: {
                        Label((z.rising == 1 ? "急上昇 · " : "") + z.label, systemImage: String(rank + 1) + ".circle.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 12).frame(height: 40).background(
                                z.color.opacity(selected?.id == z.id ? 0.4 : 0.14), in: Capsule())
                    }
                }
            }
        }
    }
}
