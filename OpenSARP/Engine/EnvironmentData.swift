import Foundation

/// Gridded wind / current retrieval from open data via the Open-Meteo APIs
/// (https://open-meteo.com — CC BY 4.0, free for non-commercial use; operational
/// agencies should use a subscription or self-host). Wind comes from ECCC GEM or
/// NOAA GFS/HRRR; ocean currents from the Open-Meteo Marine API (Mercator SMOC, documented by
/// Open-Meteo as "Eulerian, Waves and Tides": tidal currents and wave (Stokes) drift included),
/// or from ECCC CIOPS-East (ECCCOcean.swift).
enum OpenDataSource {
    enum WindModel: String, CaseIterable, Identifiable {
        case gem = "gem_seamless"
        case gfs = "gfs_seamless"
        case best = "best_match"
        var id: String { rawValue }
        var name: String {
            switch self {
            case .gem: "ECCC GEM (Canada)"
            case .gfs: "NOAA GFS / HRRR (US)"
            case .best: "Best available"
            }
        }
    }

    static let stationPrefix = "Open-Meteo"

    /// Where surface currents come from.
    enum CurrentSource: String, CaseIterable, Identifiable {
        case ciopsEast, openMeteo, openMeteoNoWaves
        var id: String { rawValue }
        var name: String {
            switch self {
            case .ciopsEast: "ECCC CIOPS-East (2 km)"
            case .openMeteo: "Open-Meteo / Mercator (8 km)"
            case .openMeteoNoWaves: "Open-Meteo, wave drift removed"
            }
        }
        /// Open-Meteo variant used on its own or to fill the hours CIOPS-East does not have
        /// (wave drift removed, like CIOPS's currents).
        var removesWaveDrift: Bool { self != .openMeteo }
    }

    /// Latitude/longitude box (degrees).
    struct Box: Equatable {
        var south: Double, north: Double, west: Double, east: Double

        init(south: Double, north: Double, west: Double, east: Double) {
            self.south = south; self.north = north; self.west = west; self.east = east
        }

        /// Box around points, enlarged by a margin and to at least 2 × `minHalfNM` across.
        init(around pts: [GeoPoint], marginNM: Double, minHalfNM: Double = 10) {
            let c = ParticleStats.centroid(pts) ?? GeoPoint(lat: 44.6, lon: -63.5)
            var s = pts.map(\.lat).min() ?? c.lat, n = pts.map(\.lat).max() ?? c.lat
            var w = pts.map(\.lon).min() ?? c.lon, e = pts.map(\.lon).max() ?? c.lon
            let dLat = marginNM / 60, dLon = marginNM / 60 / max(0.2, cos(c.lat * .pi / 180))
            s -= dLat; n += dLat; w -= dLon; e += dLon
            let minLat = minHalfNM / 60, minLon = minHalfNM / 60 / max(0.2, cos(c.lat * .pi / 180))
            let mLat = (s + n) / 2, mLon = (w + e) / 2
            south = min(s, mLat - minLat); north = max(n, mLat + minLat)
            west = min(w, mLon - minLon); east = max(e, mLon + minLon)
        }

        var centre: GeoPoint { GeoPoint(lat: (south + north) / 2, lon: (west + east) / 2) }
        var heightNM: Double { (north - south) * 60 }
        var widthNM: Double { (east - west) * 60 * cos(centre.lat * .pi / 180) }

        func contains(_ b: Box) -> Bool {
            b.south >= south && b.north <= north && b.west >= west && b.east <= east
        }
        func union(_ b: Box) -> Box {
            var u = self
            u.south = min(south, b.south); u.north = max(north, b.north)
            u.west = min(west, b.west); u.east = max(east, b.east)
            return u
        }
    }

    struct Request {
        var box: Box
        /// Target spacing between sample points; the grid is capped at `maxPerSide` per side.
        var spacingNM: Double = 6
        var maxPerSide = 9
        var start: Date
        var end: Date

        init(box: Box, start: Date, end: Date) {
            self.box = box; self.start = start; self.end = end
        }

        /// Square area of half-width `radiusNM` with a fixed n × n grid.
        init(centre: GeoPoint, radiusNM: Double, gridSize: Int, start: Date, end: Date) {
            box = Box(around: [centre], marginNM: radiusNM, minHalfNM: radiusNM)
            spacingNM = gridSize > 1 ? 2 * radiusNM / Double(gridSize - 1) : 1e9
            maxPerSide = max(1, gridSize)
            self.start = start; self.end = end
        }

        var columns: Int { Swift.min(maxPerSide, Swift.max(2, Int((box.widthNM / spacingNM).rounded(.up)) + 1)) }
        var rows: Int { Swift.min(maxPerSide, Swift.max(2, Int((box.heightNM / spacingNM).rounded(.up)) + 1)) }
    }

    /// Fixed square request around the targets (manual area) covering the timeline.
    static func defaultRequest(for s: Scenario, radiusNM: Double? = nil, gridSize: Int = 3) -> Request {
        let pts = s.targets.filter { !$0.deactivated }.map(\.position) + s.searchPolygon
        let centre: GeoPoint = ParticleStats.centroid(pts) ?? GeoPoint(lat: 44.6, lon: -63.5)
        let spread = pts.map { Units.nm(centre.distance(to: $0)) }.max() ?? 0
        let tl = Timeline.natural(for: s)
        return Request(centre: centre, radiusNM: radiusNM ?? max(15, spread + 15), gridSize: gridSize,
                       start: tl.lowerBound.addingTimeInterval(-3600), end: tl.upperBound.addingTimeInterval(3600))
    }

    static func grid(_ r: Request) -> [GeoPoint] {
        if r.maxPerSide == 1 { return [r.box.centre] }
        let nx = r.columns, ny = r.rows
        var out: [GeoPoint] = []
        for i in 0..<nx {
            for j in 0..<ny {
                let fx = Double(i) / Double(nx - 1), fy = Double(j) / Double(ny - 1)
                out.append(GeoPoint(lat: r.box.south + (r.box.north - r.box.south) * fy,
                                    lon: r.box.west + (r.box.east - r.box.west) * fx))
            }
        }
        return out
    }

    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private static let hourFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }()

    private struct Response: Decodable {
        var latitude: Double
        var longitude: Double
        var hourly: [String: [Value]]?
        enum Value: Decodable {
            case number(Double), text(String), null
            init(from d: Decoder) throws {
                let c = try d.singleValueContainer()
                if c.decodeNil() { self = .null }
                else if let v = try? c.decode(Double.self) { self = .number(v) }
                else { self = .text(try c.decode(String.self)) }
            }
        }
    }

    static func fetchWind(_ r: Request, model: WindModel) async throws -> [EnvObservation] {
        // The forecast API keeps about three months of past model runs; older cases use the
        // historical forecast archive (same models, from 2022).
        let old = r.start < Date().addingTimeInterval(-85 * 86400)
        return try await fetch(r, host: old ? "https://historical-forecast-api.open-meteo.com/v1/forecast" : "https://api.open-meteo.com/v1/forecast",
                        variables: ["wind_speed_10m", "wind_direction_10m"],
                        extra: [URLQueryItem(name: "wind_speed_unit", value: "kn"), URLQueryItem(name: "models", value: model.rawValue)],
                        label: "wind", speedToKnots: 1)
    }

    /// Open-Meteo marine currents. With `removeWaveDrift`, an estimate of the surface Stokes
    /// drift is taken off each value, leaving about the Eulerian current that leeway
    /// coefficients are measured against (OpenDrift's Leeway model keeps Stokes drift off for
    /// that reason; Sutherland 2024, cited there, argues for adding it). The estimate is the surface
    /// Stokes drift of a monochromatic wave with the significant height and mean period,
    /// π³·Hs²/(g·T³), towards the mean wave direction (OpenDrift `stokes_transport_monochromatic`,
    /// Breivik et al. 2014). It is a rough, usually low, estimate.
    static func fetchCurrents(_ r: Request, removeWaveDrift: Bool = false) async throws -> [EnvObservation] {
        var vars = ["ocean_current_velocity", "ocean_current_direction"]
        if removeWaveDrift { vars += ["wave_height", "wave_period", "wave_direction"] }
        let series = try await fetchSeries(r, host: "https://marine-api.open-meteo.com/v1/marine", variables: vars, extra: [])
        var out: [EnvObservation] = []
        for (k, sr) in series.enumerated() {
            for (i, t) in sr.times.enumerated() {
                // Marine API velocities are km/h.
                guard let kmh = sr.values[vars[0]]?[i], let dir = sr.values[vars[1]]?[i] else { continue }
                var u = kmh / 3.6 * sin(dir * .pi / 180), v = kmh / 3.6 * cos(dir * .pi / 180)
                var label = "current"
                if removeWaveDrift, let hs = sr.values["wave_height"]?[i], let tm = sr.values["wave_period"]?[i],
                   let wd = sr.values["wave_direction"]?[i], tm > 0.5 {
                    let us = pow(.pi, 3) * hs * hs / (9.81 * pow(tm, 3))
                    let toward = (wd + 180) * .pi / 180   // wave direction is where waves come from
                    u -= us * sin(toward); v -= us * cos(toward)
                    label = "current (wave drift removed)"
                }
                var d = atan2(u, v) * 180 / .pi
                if d < 0 { d += 360 }
                out.append(EnvObservation(station: "\(stationPrefix) \(label) \(k + 1)", position: sr.position, time: t,
                                          speedKnots: Units.knots(hypot(u, v)), directionDeg: d))
            }
        }
        return out
    }

    private struct Series {
        var position: GeoPoint
        var times: [Date]
        var values: [String: [Double?]]
    }

    private static func fetch(_ r: Request, host: String, variables: [String], extra: [URLQueryItem],
                              label: String, speedToKnots: Double) async throws -> [EnvObservation] {
        var out: [EnvObservation] = []
        for (k, sr) in try await fetchSeries(r, host: host, variables: variables, extra: extra).enumerated() {
            for (i, t) in sr.times.enumerated() {
                guard let sp = sr.values[variables[0]]?[i], let dir = sr.values[variables[1]]?[i] else { continue }
                out.append(EnvObservation(station: "\(stationPrefix) \(label) \(k + 1)", position: sr.position, time: t,
                                          speedKnots: sp * speedToKnots, directionDeg: dir))
            }
        }
        return out
    }

    /// Hourly values of `variables` at the request's grid points, within the request's span.
    private static func fetchSeries(_ r: Request, host: String, variables: [String], extra: [URLQueryItem]) async throws -> [Series] {
        let pts = grid(r)
        var c = URLComponents(string: host)!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: pts.map { String(format: "%.4f", $0.lat) }.joined(separator: ",")),
            URLQueryItem(name: "longitude", value: pts.map { String(format: "%.4f", $0.lon) }.joined(separator: ",")),
            URLQueryItem(name: "hourly", value: variables.joined(separator: ",")),
            URLQueryItem(name: "timezone", value: "GMT"),
            URLQueryItem(name: "start_date", value: dayFormat.string(from: r.start)),
            // Forecasts reach about 16 days ahead.
            URLQueryItem(name: "end_date", value: dayFormat.string(from: max(r.start, min(r.end, Date().addingTimeInterval(15 * 86400))))),
        ] + extra
        let (data, resp) = try await URLSession.shared.data(from: c.url!)
        guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard http.statusCode == 200 else {
            let reason = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["reason"] as? String
            throw NSError(domain: "OpenMeteo", code: http.statusCode,
                          userInfo: [NSLocalizedDescriptionKey: reason ?? "Open-Meteo returned HTTP \(http.statusCode)."])
        }
        let responses: [Response]
        if pts.count == 1 { responses = [try JSONDecoder().decode(Response.self, from: data)] }
        else { responses = try JSONDecoder().decode([Response].self, from: data) }

        var out: [Series] = []
        for resp in responses {
            guard let h = resp.hourly, let times = h["time"] else { continue }
            var sr = Series(position: GeoPoint(lat: resp.latitude, lon: resp.longitude), times: [], values: [:])
            var keep: [Int] = []
            for i in times.indices {
                guard case .text(let ts) = times[i], let t = hourFormat.date(from: ts),
                      t >= r.start.addingTimeInterval(-3600), t <= r.end.addingTimeInterval(3600) else { continue }
                sr.times.append(t); keep.append(i)
            }
            for v in variables {
                let col = h[v] ?? []
                sr.values[v] = keep.map { i in
                    if i < col.count, case .number(let x) = col[i] { return x }
                    return nil
                }
            }
            out.append(sr)
        }
        return out
    }
}
