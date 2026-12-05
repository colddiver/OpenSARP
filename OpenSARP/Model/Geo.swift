import Foundation
import CoreLocation

/// Unit conversions and geodesy helpers, ported from CANSARP's units.h, rhumb.c and lonlat code.
nonisolated enum Units {
    /// Mean earth radius used by CANSARP (lib/calcs/wind.c).
    static let earthRadius = 6_367_467.5
    static let metresPerNM = 1852.0
    static let mpsPerKnot = 0.5144444

    static func nm(_ metres: Double) -> Double { metres / metresPerNM }
    static func metres(nm: Double) -> Double { nm * metresPerNM }
    static func knots(_ mps: Double) -> Double { mps / mpsPerKnot }
    static func mps(knots: Double) -> Double { knots * mpsPerKnot }
}

nonisolated struct GeoPoint: Codable, Hashable, Sendable {
    var lat: Double   // degrees, + north
    var lon: Double   // degrees, + east

    init(lat: Double, lon: Double) { self.lat = lat; self.lon = lon }
    init(_ c: CLLocationCoordinate2D) { lat = c.latitude; lon = c.longitude }

    var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }

    /// Apply an (east, north) displacement in metres along a rhumb line (port of rhumb.c).
    func displaced(east u: Double, north v: Double) -> GeoPoint {
        let lat1 = lat * .pi / 180, lon1 = lon * .pi / 180
        let dlat = v / Units.earthRadius
        let lat2 = lat1 + dlat
        let mlat = (lat1 + lat2) / 2
        let t = log(tan(lat2 / 2 + .pi / 4)) - log(tan(lat1 / 2 + .pi / 4))
        let dlon: Double
        if abs(t) < 1e-15 || abs(dlat) < 1e-15 {
            dlon = u / (Units.earthRadius * max(abs(cos(mlat)), 1e-9))
        } else {
            dlon = u * t / (Units.earthRadius * dlat)
        }
        return GeoPoint(lat: lat2 * 180 / .pi, lon: (lon1 + dlon) * 180 / .pi)
    }

    /// Move `distance` metres along true `bearing` (degrees clockwise from north).
    func moved(bearing: Double, distance: Double) -> GeoPoint {
        let b = bearing * .pi / 180
        return displaced(east: distance * sin(b), north: distance * cos(b))
    }

    /// Rhumb-line distance (metres) and bearing (degrees true) to another point.
    func rhumb(to other: GeoPoint) -> (distance: Double, bearing: Double) {
        let lat1 = lat * .pi / 180, lat2 = other.lat * .pi / 180
        var dlon = (other.lon - lon) * .pi / 180
        if abs(dlon) > .pi { dlon = dlon > 0 ? -(2 * .pi - dlon) : (2 * .pi + dlon) }
        let dlat = lat2 - lat1
        let dpsi = log(tan(lat2 / 2 + .pi / 4) / tan(lat1 / 2 + .pi / 4))
        let q = abs(dpsi) > 1e-12 ? dlat / dpsi : cos(lat1)
        let d = sqrt(dlat * dlat + q * q * dlon * dlon) * Units.earthRadius
        var brg = atan2(dlon, dpsi) * 180 / .pi
        if brg < 0 { brg += 360 }
        return (d, brg)
    }

    func distance(to other: GeoPoint) -> Double { rhumb(to: other).distance }
    func bearing(to other: GeoPoint) -> Double { rhumb(to: other).bearing }

    /// Local tangent-plane offset (east, north) in metres relative to `origin`.
    func localXY(from origin: GeoPoint) -> (x: Double, y: Double) {
        let y = (lat - origin.lat) * .pi / 180 * Units.earthRadius
        let x = (lon - origin.lon) * .pi / 180 * Units.earthRadius * cos(origin.lat * .pi / 180)
        return (x, y)
    }

    static func fromLocal(x: Double, y: Double, origin: GeoPoint) -> GeoPoint {
        GeoPoint(lat: origin.lat + y / Units.earthRadius * 180 / .pi,
                 lon: origin.lon + x / (Units.earthRadius * cos(origin.lat * .pi / 180)) * 180 / .pi)
    }
}

nonisolated enum CoordFormat {
    /// Degrees and decimal minutes, e.g. 44°38.25'N.
    static func lat(_ v: Double) -> String { dm(abs(v), hemi: v >= 0 ? "N" : "S", degWidth: 2) }
    static func lon(_ v: Double) -> String { dm(abs(v), hemi: v >= 0 ? "E" : "W", degWidth: 3) }
    static func point(_ p: GeoPoint) -> String { "\(lat(p.lat))  \(lon(p.lon))" }

    private static func dm(_ v: Double, hemi: String, degWidth: Int) -> String {
        var d = Int(v)
        var m = (v - Double(d)) * 60
        if m >= 59.995 { d += 1; m = 0 }
        let ds = String(format: "%0\(degWidth)d", d)
        return "\(ds)°\(String(format: "%05.2f", m))'\(hemi)"
    }

    /// Parse "44 38.25 N", "44°38.25'N", "-63.5", "63 30 W" etc.
    static func parse(_ text: String, isLatitude: Bool) -> Double? {
        var s = text.uppercased().trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        var sign = 1.0
        for h in ["S", "W"] where s.contains(h) { sign = -1; s = s.replacingOccurrences(of: h, with: " ") }
        for h in ["N", "E"] { s = s.replacingOccurrences(of: h, with: " ") }
        // Also CANSARP's "50:48.5N" (degrees:minutes) and "50:48:30N".
        for c in ["°", "º", "'", "\"", "′", "″", ",", ":"] { s = s.replacingOccurrences(of: c, with: " ") }
        let words = s.split(separator: " ")
        let parts = words.compactMap { Double($0) }
        guard !parts.isEmpty, parts.count == words.count, parts.count <= 3 else { return nil }
        if parts.count > 1, !(0..<60).contains(parts[1]) { return nil }
        if parts.count > 2, !(0..<60).contains(parts[2]) { return nil }
        var value = abs(parts[0])
        if parts.count > 1 { value += parts[1] / 60 }
        if parts.count > 2 { value += parts[2] / 3600 }
        if parts[0] < 0 { sign = -1 }
        value *= sign
        let limit = isLatitude ? 90.0 : 180.0
        return abs(value) <= limit ? value : nil
    }
}

extension Date {
    /// CANSARP works in GMT; format as "2026-11-22 14:30Z".
    nonisolated var zulu: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd HH:mm'Z'"
        return f.string(from: self)
    }
}

extension Calendar {
    nonisolated static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
}
