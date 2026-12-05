import Foundation

/// Self-locating datum marker buoy (SLDMB) tracks turned into measured currents, as CANSARP 5's
/// SLDMB manager (new_sldmb.c, load_dmb_data()): each pair of successive fixes gives one
/// current station, speed = distance ÷ time and set from the earlier fix toward the later one,
/// placed at the later fix and its time, with a ±0.5 h time range. SLDMB currents take
/// precedence over model and subjective currents (calc_posn order), so they are imported as
/// measured currents.
nonisolated enum SLDMB {
    struct Fix: Hashable {
        var time: Date
        var position: GeoPoint
    }

    /// CANSARP's SLDMB time of influence (hours) and the current range of influence (NM).
    static let timeRangeHours = 0.5
    static let rangeNM = 10.0
    /// Segments faster than this (knots) are taken as bad fixes and skipped.
    static let maxSpeedKnots = 10.0

    /// Reads fixes from CANSARP's GPS file ("epoch id class YYYY-MM-DD HH:MM:SS lat lon", newest
    /// first, longitudes east 0–360) or from a CSV/text export with a date-time (ISO,
    /// YYYY-MM-DD HH:MM[:SS], UTC) and latitude and longitude in decimal degrees. With a header
    /// row, the columns named lat…/lon… and id/imei/buoy are used; otherwise the last two numbers
    /// on the line are latitude and longitude.
    static func parse(_ text: String) -> (id: String?, fixes: [Fix]) {
        let dateRx = #/(\d{4})[-\/](\d{1,2})[-\/](\d{1,2})[T ]+(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?/#
        var latCol: Int?, lonCol: Int?, idCol: Int?
        var id: String?
        var fixes: [Fix] = []
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        func columns(_ line: String) -> [String] {
            let sep: Character = line.contains(",") ? "," : (line.contains(";") ? ";" : (line.contains("\t") ? "\t" : " "))
            return line.split(separator: sep, omittingEmptySubsequences: sep == " ")
                .map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\""))) }
        }
        for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let m = line.firstMatch(of: dateRx) else {
                // Header row.
                let cols = columns(line).map { $0.lowercased() }
                if cols.contains(where: { $0.hasPrefix("lat") }) {
                    latCol = cols.firstIndex { $0.hasPrefix("lat") }
                    lonCol = cols.firstIndex { $0.hasPrefix("lon") || $0.hasPrefix("lng") }
                    idCol = cols.firstIndex { ["id", "imei", "buoy", "platform", "esn", "device"].contains($0) || $0.hasSuffix(" id") }
                }
                continue
            }
            var c = DateComponents()
            c.calendar = Calendar.utc
            c.timeZone = TimeZone(identifier: "UTC")
            c.year = Int(m.1); c.month = Int(m.2); c.day = Int(m.3)
            c.hour = Int(m.4); c.minute = Int(m.5); c.second = m.6.flatMap { Int($0) } ?? 0
            guard let time = c.date else { continue }
            var lat: Double?, lon: Double?
            if let latCol, let lonCol {
                let cols = columns(line)
                if latCol < cols.count, lonCol < cols.count { lat = Double(cols[latCol]); lon = Double(cols[lonCol]) }
                if id == nil, let idCol, idCol < cols.count, !cols[idCol].isEmpty { id = cols[idCol] }
            } else {
                var rest = line
                rest.replaceSubrange(m.range, with: " ")
                let tokens = rest.split(whereSeparator: { " ,;\t".contains($0) }).map(String.init)
                let numbers = tokens.compactMap { Double($0) }
                if numbers.count >= 2 { lat = numbers[numbers.count - 2]; lon = numbers[numbers.count - 1] }
                // CANSARP's format: "epoch id class date time lat lon".
                if id == nil, tokens.count >= 4, Int(tokens[0]) != nil { id = tokens[1] }
            }
            guard var la = lat, var lo = lon, abs(la) <= 90, lo >= -180, lo <= 360 else { continue }
            if lo > 180 { lo -= 360 }
            la = min(90, max(-90, la))
            fixes.append(Fix(time: time, position: GeoPoint(lat: la, lon: lo)))
        }
        // Oldest first, one fix per time.
        var seen = Set<Date>()
        fixes = fixes.sorted { $0.time < $1.time }.filter { seen.insert($0.time).inserted }
        return (id, fixes)
    }

    /// Measured current stations from successive fixes, and the number of segments skipped
    /// (shorter than a minute, or faster than `maxSpeedKnots`).
    static func currents(_ fixes: [Fix], id: String) -> (observations: [EnvObservation], skipped: Int) {
        var out: [EnvObservation] = []
        var skipped = 0
        for (a, b) in zip(fixes, fixes.dropFirst()) {
            let dt = b.time.timeIntervalSince(a.time)
            guard dt >= 60 else { skipped += 1; continue }
            let knots = a.position.distance(to: b.position) / dt / Units.mps(knots: 1)
            guard knots <= maxSpeedKnots else { skipped += 1; continue }
            var o = EnvObservation(station: "SLDMB \(id)", position: b.position, time: b.time,
                                   speedKnots: knots, directionDeg: a.position.bearing(to: b.position))
            o.measured = true
            o.rangeNM = rangeNM
            o.timeRangeHours = timeRangeHours
            out.append(o)
        }
        return (out, skipped)
    }
}
