import Foundation
import CoreLocation

struct ChargeStation: Identifiable {
    var name: String
    var address: String
    var city: String
    var lat: Double = 0
    var lon: Double = 0
    var distanceKm: Double = 0
    var id: String { name + address + String(lat) }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}

/// Bornes de recharge proches : AFDC/NREL (États-Unis + Canada) si la clé est remplie, sinon Open Charge Map.
enum OpenChargeMap {
    static var hasKey: Bool { !Config.afdcApiKey.isEmpty || !Config.ocmApiKey.isEmpty }
    static var sourceName: String { !Config.afdcApiKey.isEmpty ? "AFDC" : "Open Charge Map" }

    /// Pour la recharge automatique et les suggestions : liste vide si pas de clé, pas de réseau ou erreur.
    static func nearby(lat: Double, lon: Double, radiusKm: Double = 3.0) async -> [ChargeStation] {
        (await fetch(lat: lat, lon: lon, radiusKm: radiusKm, limit: 5)) ?? []
    }

    /// Pour l'onglet Stations : triées par distance, avec un message d'état si rien à afficher.
    static func search(lat: Double, lon: Double, radiusKm: Double) async -> (stations: [ChargeStation], note: String?) {
        guard hasKey else { return ([], "No API key. Add afdcApiKey (or ocmApiKey) in Config.swift.") }
        guard let list = await fetch(lat: lat, lon: lon, radiusKm: radiusKm, limit: 15) else {
            return ([], "\(sourceName): no answer (network or key problem).")
        }
        let me = CLLocation(latitude: lat, longitude: lon)
        let sorted = list.map { st -> ChargeStation in
            var s = st
            s.distanceKm = CLLocation(latitude: s.lat, longitude: s.lon).distance(from: me) / 1000.0
            return s
        }.sorted { $0.distanceKm < $1.distanceKm }
        return (sorted, sorted.isEmpty ? "\(sourceName): no station within \(Int(radiusKm)) km." : nil)
    }

    private static func fetch(lat: Double, lon: Double, radiusKm: Double, limit: Int) async -> [ChargeStation]? {
        if !Config.afdcApiKey.isEmpty { return await fetchAfdc(lat: lat, lon: lon, radiusKm: radiusKm, limit: limit) }
        if !Config.ocmApiKey.isEmpty { return await fetchOcm(lat: lat, lon: lon, radiusKm: radiusKm, limit: limit) }
        return nil
    }

    private static func get(_ urlStr: String) async -> Data? {
        guard let url = URL(string: urlStr) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    private static func fetchOcm(lat: Double, lon: Double, radiusKm: Double, limit: Int) async -> [ChargeStation]? {
        let urlStr = "https://api.openchargemap.io/v3/poi/?output=json&latitude=\(lat)&longitude=\(lon)"
            + "&distance=\(radiusKm)&distanceunit=KM&maxresults=\(limit)&compact=true&verbose=false&key=\(Config.ocmApiKey)"
        guard let data = await get(urlStr),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        return arr.compactMap { o in
            guard let info = o["AddressInfo"] as? [String: Any],
                  let name = info["Title"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            func s(_ k: String) -> String? {
                guard let v = info[k] as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                return v
            }
            let addr = [s("AddressLine1"), s("Town"), s("StateOrProvince")].compactMap { $0 }.joined(separator: ", ")
            return ChargeStation(name: name, address: addr, city: s("Town") ?? "",
                                 lat: info["Latitude"] as? Double ?? 0, lon: info["Longitude"] as? Double ?? 0)
        }
    }

    /// API AFDC / NREL (rayon en miles côté serveur).
    private static func fetchAfdc(lat: Double, lon: Double, radiusKm: Double, limit: Int) async -> [ChargeStation]? {
        let miles = max(radiusKm / 1.60934, 0.05)
        let urlStr = "https://developer.nrel.gov/api/alt-fuel-stations/v1/nearest.json?api_key=\(Config.afdcApiKey)"
            + "&latitude=\(lat)&longitude=\(lon)&radius=\(miles)&fuel_type=ELEC&status=E&access=public&limit=\(limit)"
        guard let data = await get(urlStr),
              let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let arr = root["fuel_stations"] as? [[String: Any]] else { return nil }
        return arr.compactMap { o in
            guard let name = o["station_name"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            func s(_ k: String) -> String? {
                guard let v = o[k] as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                return v
            }
            let addr = [s("street_address"), s("city"), s("state")].compactMap { $0 }.joined(separator: ", ")
            return ChargeStation(name: name, address: addr, city: s("city") ?? "",
                                 lat: o["latitude"] as? Double ?? 0, lon: o["longitude"] as? Double ?? 0)
        }
    }
}
