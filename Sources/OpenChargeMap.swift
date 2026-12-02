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

struct FetchError: Error { var message: String }

struct StationSearch {
    var stations: [ChargeStation] = []
    var source = ""
    var errors: [String] = []
    var note: String? = nil
}

/// Bornes de recharge proches : AFDC/NREL (États-Unis + Canada) en premier si la clé est remplie,
/// puis Open Charge Map en secours.
enum OpenChargeMap {
    static var hasKey: Bool { !Config.afdcApiKey.isEmpty || !Config.ocmApiKey.isEmpty }

    /// Pour la recharge automatique et les suggestions : liste vide si pas de clé, pas de réseau ou erreur.
    static func nearby(lat: Double, lon: Double, radiusKm: Double = 3.0) async -> [ChargeStation] {
        await search(lat: lat, lon: lon, radiusKm: radiusKm, limit: 5).stations
    }

    /// Pour l'onglet Nearby : triées par distance, avec la source et les erreurs éventuelles.
    static func search(lat: Double, lon: Double, radiusKm: Double, limit: Int = 15) async -> StationSearch {
        var res = StationSearch()
        guard hasKey else { res.note = "No API key. Add afdcApiKey (or ocmApiKey) in Config.swift."; return res }
        var list: [ChargeStation]?
        if !Config.afdcApiKey.isEmpty {
            switch await fetchAfdc(lat: lat, lon: lon, radiusKm: radiusKm, limit: limit) {
            case .success(let l): list = l; res.source = "AFDC"
            case .failure(let e): res.errors.append("AFDC: \(e.message)")
            }
        }
        if list == nil && !Config.ocmApiKey.isEmpty {
            switch await fetchOcm(lat: lat, lon: lon, radiusKm: radiusKm, limit: limit) {
            case .success(let l): list = l; res.source = Config.afdcApiKey.isEmpty ? "Open Charge Map" : "Open Charge Map (backup)"
            case .failure(let e): res.errors.append("Open Charge Map: \(e.message)")
            }
        }
        guard let l = list else { res.note = "No answer from the station services (network or key problem)."; return res }
        let me = CLLocation(latitude: lat, longitude: lon)
        res.stations = l.map { st -> ChargeStation in
            var s = st
            s.distanceKm = CLLocation(latitude: s.lat, longitude: s.lon).distance(from: me) / 1000.0
            return s
        }.sorted { $0.distanceKm < $1.distanceKm }
        if res.stations.isEmpty { res.note = "No station within \(Int(radiusKm)) km." }
        return res
    }

    private static func get(_ urlStr: String) async -> Result<Data, FetchError> {
        guard let url = URL(string: urlStr) else { return .failure(FetchError(message: "bad URL")) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            return code == 200 ? .success(data) : .failure(FetchError(message: "HTTP \(code)"))
        } catch {
            return .failure(FetchError(message: error.localizedDescription))
        }
    }

    private static func fetchOcm(lat: Double, lon: Double, radiusKm: Double, limit: Int) async -> Result<[ChargeStation], FetchError> {
        let urlStr = "https://api.openchargemap.io/v3/poi/?output=json&latitude=\(lat)&longitude=\(lon)"
            + "&distance=\(radiusKm)&distanceunit=KM&maxresults=\(limit)&compact=true&verbose=false&key=\(Config.ocmApiKey)"
        switch await get(urlStr) {
        case .failure(let e): return .failure(e)
        case .success(let data):
            guard let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
                return .failure(FetchError(message: "unexpected response"))
            }
            return .success(arr.compactMap { o in
                guard let info = o["AddressInfo"] as? [String: Any],
                      let name = info["Title"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                func s(_ k: String) -> String? {
                    guard let v = info[k] as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                    return v
                }
                let addr = [s("AddressLine1"), s("Town"), s("StateOrProvince")].compactMap { $0 }.joined(separator: ", ")
                return ChargeStation(name: name, address: addr, city: s("Town") ?? "",
                                     lat: info["Latitude"] as? Double ?? 0, lon: info["Longitude"] as? Double ?? 0)
            })
        }
    }

    /// API AFDC / NREL (rayon en miles côté serveur).
    private static func fetchAfdc(lat: Double, lon: Double, radiusKm: Double, limit: Int) async -> Result<[ChargeStation], FetchError> {
        let miles = max(radiusKm / 1.60934, 0.05)
        let urlStr = "https://developer.nrel.gov/api/alt-fuel-stations/v1/nearest.json?api_key=\(Config.afdcApiKey)"
            + "&latitude=\(lat)&longitude=\(lon)&radius=\(miles)&fuel_type=ELEC&status=E&access=public&limit=\(limit)"
        switch await get(urlStr) {
        case .failure(let e): return .failure(e)
        case .success(let data):
            guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let arr = root["fuel_stations"] as? [[String: Any]] else {
                return .failure(FetchError(message: "unexpected response"))
            }
            return .success(arr.compactMap { o in
                guard let name = o["station_name"] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                func s(_ k: String) -> String? {
                    guard let v = o[k] as? String, !v.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                    return v
                }
                let addr = [s("street_address"), s("city"), s("state")].compactMap { $0 }.joined(separator: ", ")
                return ChargeStation(name: name, address: addr, city: s("city") ?? "",
                                     lat: o["latitude"] as? Double ?? 0, lon: o["longitude"] as? Double ?? 0)
            })
        }
    }
}
