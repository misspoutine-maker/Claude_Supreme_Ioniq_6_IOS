import SwiftUI
import MapKit

/// Onglet Stations : carte et liste des bornes proches. Permet de vérifier que l'app trouve les bornes
/// (et le nom qu'elle donnerait à une recharge automatique) sans avoir à recharger.
struct StationsView: View {
    @EnvironmentObject var gps: LocationTracker
    @State private var radius = 3.0
    @State private var stations: [ChargeStation] = []
    @State private var status = "Searching…"
    @State private var loading = false
    @State private var region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 45.5, longitude: -73.57),
                                                   span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))

    private func distText(_ km: Double) -> String { km < 1 ? String(format: "%.0f m", km * 1000) : String(format: "%.1f km", km) }

    private var autoDetectLine: String {
        guard let n = stations.first else { return "Auto-detection: no station found nearby." }
        if n.distanceKm <= 0.25 { return "✅ Auto-detection (limit 250 m): a charge here would be named \"\(n.name)\"." }
        return "ℹ️ Auto-detection (limit 250 m): nearest station is \(distText(n.distanceKm)) away, so a charge here would be named \"Charger\"."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Charging stations").font(.system(size: 24, weight: .bold)).foregroundColor(Pal.text)
                    Spacer()
                    Button(loading ? "…" : "Refresh") { search() }.buttonStyle(.borderedProminent).disabled(loading)
                }
                Picker("Radius", selection: $radius) {
                    Text("1 km").tag(1.0)
                    Text("3 km").tag(3.0)
                    Text("10 km").tag(10.0)
                }
                .pickerStyle(.segmented)
                Map(coordinateRegion: $region, showsUserLocation: true, annotationItems: stations) { st in
                    MapAnnotation(coordinate: st.coordinate) {
                        Text("⚡").font(.system(size: 14)).padding(6).background(Pal.blue).clipShape(Circle())
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                    }
                }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                Text(autoDetectLine).font(.system(size: 12)).foregroundColor(Pal.text)
                Text(status).font(.system(size: 11)).foregroundColor(Pal.muted)
                ForEach(stations) { st in
                    Button { open(st) } label: {
                        DarkCard(padding: 10) {
                            HStack(spacing: 10) {
                                IconBadge(icon: "⚡", color: Pal.blue, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(st.name).font(.system(size: 14, weight: .semibold)).foregroundColor(Pal.text)
                                    if !st.address.isEmpty { Text(st.address).font(.system(size: 12)).foregroundColor(Pal.muted) }
                                }
                                Spacer(minLength: 4)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(distText(st.distanceKm)).font(.system(size: 13, weight: .bold)).foregroundColor(Pal.text)
                                    Text("Go ›").font(.system(size: 11)).foregroundColor(Pal.blue)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        }
        .onAppear { search() }
        .onChange(of: radius) { _ in search() }
    }

    private func search() {
        guard let loc = gps.lastLocation else { status = "Waiting for a GPS fix… tap Refresh in a moment."; return }
        loading = true
        let r = radius
        Task {
            let res = await OpenChargeMap.search(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, radiusKm: r)
            stations = res.stations
            status = res.note ?? "\(res.stations.count) station(s) within \(Int(r)) km - source: \(OpenChargeMap.sourceName)"
            region = MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: r * 2400, longitudinalMeters: r * 2400)
            loading = false
        }
    }

    private func open(_ st: ChargeStation) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: st.coordinate))
        item.name = st.name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}
