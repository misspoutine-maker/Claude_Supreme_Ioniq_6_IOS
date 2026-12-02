import SwiftUI
import CoreLocation

/// Onglet Nearby : vérifie que l'app trouve les bornes (et le nom qu'elle donnerait à une recharge
/// automatique) sans avoir à recharger. Carte « radar » hors ligne : vous = point orange, nord en haut.
struct StationsView: View {
    @EnvironmentObject var gps: LocationTracker
    let now: Date
    @State private var radius = 3.0
    @State private var result = StationSearch()
    @State private var updatedAt: Date?
    @State private var searchPos: CLLocation?
    @State private var loading = false

    private func distText(_ km: Double) -> String { km < 1 ? String(format: "%.0f m", km * 1000) : String(format: "%.1f km", km) }

    private var check: (found: Bool, text: String) {
        if let n = result.stations.first, n.distanceKm <= 0.25 {
            return (true, "Station within 250 m: a recharge started here would be named \"\(n.name)\" (\(distText(n.distanceKm))).")
        }
        var t = "No station within 250 m of your position: a recharge started here would be named \"Charger\" (editable afterwards)."
        if let n = result.stations.first { t += " Nearest: \(n.name), \(distText(n.distanceKm))." }
        else if let note = result.note { t = note }
        return (false, t)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nearby chargers").font(.system(size: 24, weight: .bold)).foregroundColor(Pal.text)
                Picker("Radius", selection: $radius) {
                    Text("1 km").tag(1.0)
                    Text("3 km").tag(3.0)
                    Text("10 km").tag(10.0)
                    Text("25 km").tag(25.0)
                }
                .pickerStyle(.segmented)
                HStack {
                    Button(loading ? "…" : "Refresh") { search() }.buttonStyle(.borderedProminent).disabled(loading)
                    if let u = updatedAt {
                        Text("Updated \(max(Int(now.timeIntervalSince(u)), 0)) s ago").font(.system(size: 12)).foregroundColor(Pal.muted)
                    }
                }
                DarkCard(border: check.found ? Pal.green : Pal.orange) {
                    Text("Automatic recharge check").font(.system(size: 15, weight: .bold)).foregroundColor(Pal.text)
                    Text(check.text).font(.system(size: 13)).foregroundColor(check.found ? Pal.green : Pal.orange).padding(.vertical, 6)
                    if !result.source.isEmpty {
                        Text("Source: \(result.source)").font(.system(size: 11)).foregroundColor(Pal.muted)
                    }
                    ForEach(result.errors, id: \.self) { Text($0).font(.system(size: 11)).foregroundColor(Pal.muted) }
                    if let p = searchPos ?? gps.lastLocation {
                        Text(String(format: "Position %.5f, %.5f (accuracy %.0f m)", p.coordinate.latitude, p.coordinate.longitude, p.horizontalAccuracy))
                            .font(.system(size: 11)).foregroundColor(Pal.muted)
                    } else {
                        Text("Waiting for a GPS fix…").font(.system(size: 11)).foregroundColor(Pal.muted)
                    }
                }
                DarkCard {
                    Text("Map (you are the orange dot, north is up)").font(.system(size: 13)).foregroundColor(Pal.muted)
                    radar.padding(.top, 6)
                }
                ForEach(Array(result.stations.enumerated()), id: \.offset) { i, st in
                    Button { open(st) } label: {
                        DarkCard(padding: 10) {
                            HStack(spacing: 10) {
                                numberBadge(i + 1, color: i == 0 && st.distanceKm <= 0.25 ? Pal.green : Pal.blue, size: 30)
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

    private func numberBadge(_ n: Int, color: Color, size: CGFloat) -> some View {
        Text("\(n)").font(.system(size: size * 0.5, weight: .bold)).foregroundColor(.white)
            .frame(width: size, height: size).background(color).clipShape(Circle())
    }

    /// Radar hors ligne : anneaux à R/2 et R, stations placées selon distance et direction.
    private var radar: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let c = s / 2
            let r = s / 2 - 22
            let me = searchPos ?? gps.lastLocation
            ZStack {
                Circle().stroke(Pal.cardBorder, lineWidth: 1).frame(width: r * 2, height: r * 2).position(x: c, y: c)
                Circle().stroke(Pal.cardBorder, lineWidth: 1).frame(width: r, height: r).position(x: c, y: c)
                Path { p in
                    p.move(to: CGPoint(x: c, y: c - r)); p.addLine(to: CGPoint(x: c, y: c + r))
                    p.move(to: CGPoint(x: c - r, y: c)); p.addLine(to: CGPoint(x: c + r, y: c))
                }
                .stroke(Pal.cardBorder.opacity(0.6), lineWidth: 0.8)
                Text("N").font(.system(size: 12)).foregroundColor(Pal.muted).position(x: c, y: 8)
                Text("\(Int(radius)) km").font(.system(size: 11)).foregroundColor(Pal.muted).position(x: c + r * 0.72 + 10, y: c - r * 0.72 - 6)
                if let me {
                    ForEach(Array(result.stations.enumerated()), id: \.offset) { i, st in
                        let north = (st.lat - me.coordinate.latitude) * 111.32
                        let east = (st.lon - me.coordinate.longitude) * 111.32 * cos(me.coordinate.latitude * Double.pi / 180)
                        let k = Double(r) / radius
                        numberBadge(i + 1, color: i == 0 && st.distanceKm <= 0.25 ? Pal.green : Pal.blue, size: 22)
                            .position(x: c + CGFloat(east * k), y: c - CGFloat(north * k))
                    }
                }
                Circle().fill(Pal.orange).frame(width: 12, height: 12).position(x: c, y: c)
            }
            .frame(width: s, height: s)
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func search() {
        guard let loc = gps.lastLocation else { result = StationSearch(note: "Waiting for a GPS fix… tap Refresh in a moment."); return }
        loading = true
        let r = radius
        Task {
            let res = await OpenChargeMap.search(lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, radiusKm: r)
            result = res
            searchPos = loc
            updatedAt = Date()
            loading = false
        }
    }

    private func open(_ st: ChargeStation) {
        let q = "\(st.coordinate.latitude),\(st.coordinate.longitude)"
        if let url = URL(string: "http://maps.apple.com/?daddr=\(q)&dirflg=d") { UIApplication.shared.open(url) }
    }
}
