import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Real weather for the user's city, from Open-Meteo (free, no account or key).
final class Weather {
    enum Sky { case clear, clouds, fog, rain, snow, storm }

    private(set) var sky: Sky?
    private(set) var tempC: Double?
    private(set) var isDay = true
    private(set) var city: String? = UserDefaults.standard.string(forKey: "kiko.city")
    private var lat = UserDefaults.standard.double(forKey: "kiko.lat")
    private var lon = UserDefaults.standard.double(forKey: "kiko.lon")
    private var lastFetch = Date.distantPast

    var hasCity: Bool { city != nil }

    /// Looks a city up by name; calls back on the main thread with the place's name, or nil if not found.
    func setCity(_ name: String, done: @escaping (String?) -> Void) {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: name), URLQueryItem(name: "count", value: "1"), URLQueryItem(name: "language", value: "en")]
        URLSession.shared.dataTask(with: c.url!) { [weak self] data, _, _ in
            var found: String?
            if let data = data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let first = (obj["results"] as? [[String: Any]])?.first,
               let la = (first["latitude"] as? NSNumber)?.doubleValue, let lo = (first["longitude"] as? NSNumber)?.doubleValue {
                let place = (first["name"] as? String) ?? name
                found = place
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.city = place; self.lat = la; self.lon = lo
                    let d = UserDefaults.standard
                    d.set(place, forKey: "kiko.city"); d.set(la, forKey: "kiko.lat"); d.set(lo, forKey: "kiko.lon")
                    self.lastFetch = .distantPast
                    self.refreshIfNeeded()
                }
            }
            DispatchQueue.main.async { done(found) }
        }.resume()
    }

    /// Fetches the current weather at most every 30 minutes.
    func refreshIfNeeded() {
        guard city != nil, Date().timeIntervalSince(lastFetch) > 30 * 60 else { return }
        lastFetch = Date()
        let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code,is_day")!
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = obj["current"] as? [String: Any] else { return }
            let code = (cur["weather_code"] as? NSNumber)?.intValue ?? 0
            let temp = (cur["temperature_2m"] as? NSNumber)?.doubleValue
            let day = ((cur["is_day"] as? NSNumber)?.intValue ?? 1) == 1
            DispatchQueue.main.async {
                self?.sky = Weather.sky(for: code)
                self?.tempC = temp
                self?.isDay = day
            }
        }.resume()
    }

    /// WMO weather codes → something Kiko can show.
    static func sky(for code: Int) -> Sky {
        switch code {
        case 0, 1: return .clear
        case 2, 3: return .clouds
        case 45, 48: return .fog
        case 71...77, 85, 86: return .snow
        case 95...99: return .storm
        case 51...67, 80...82: return .rain
        default: return .clouds
        }
    }
}
