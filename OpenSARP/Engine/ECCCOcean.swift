import Foundation

/// Surface currents from ECCC's Coastal Ice Ocean Prediction System for the East Coast
/// (CIOPS-East): 1/36° (about 2 km) NEMO ocean model with tides, 48 h forecasts four times a
/// day, covering the Gulf of St. Lawrence, the Scotian Shelf, the Gulf of Maine and the
/// approaches (34.9–54.5° N, 77.0–37.0° W). Fetched from MSC GeoMet's WCS as small GeoTIFF
/// subsets of the 0.5 m velocity components (`CIOPS-East_2km_SeaWaterVelocityX_0.5m`, `…Y_0.5m`).
///
/// GeoMet keeps about a day of past runs; each hour is taken from the most recent run that
/// covers it, so past hours come from the first hours of their runs. Earlier hours are not
/// available here (the Datamart keeps 30 days, but as full-domain NetCDF-4 files).
///
/// CIOPS is an ocean model without waves: its currents are Eulerian, with no Stokes drift.
///
/// Data: Environment and Climate Change Canada, Data Server End-use Licence. Not an official
/// ECCC product; no endorsement implied.
extension OpenDataSource {
    static let ciopsPrefix = "ECCC CIOPS-East"
    private nonisolated static let geomet = "https://geo.weather.gc.ca/geomet"
    private nonisolated static let ciopsU = "CIOPS-East_2km_SeaWaterVelocityX_0.5m"
    private nonisolated static let ciopsV = "CIOPS-East_2km_SeaWaterVelocityY_0.5m"
    /// Model domain (GeoMet bounding box).
    static let ciopsDomain = Box(south: 34.87, north: 54.47, west: -77.015, east: -37.025)
    private static let userAgent = "OpenSARP (iPad SAR planning)"

    struct CIOPSAvailability: Sendable {
        /// Model runs available (reference times), oldest first.
        var runs: [Date]
        /// Last valid time of the latest run.
        var latest: Date
        /// First hour that can be taken from a run (first run + 1 h).
        var earliest: Date? { runs.first?.addingTimeInterval(3600) }
    }

    static func ciopsCovers(_ b: Box) -> Bool {
        b.south >= ciopsDomain.south && b.north <= ciopsDomain.north && b.west >= ciopsDomain.west && b.east <= ciopsDomain.east
    }

    /// Runs and times GeoMet holds now (layer-filtered WMS GetCapabilities).
    static func ciopsAvailability() async throws -> CIOPSAvailability {
        var c = URLComponents(string: geomet)!
        c.queryItems = [.init(name: "SERVICE", value: "WMS"), .init(name: "VERSION", value: "1.3.0"),
                        .init(name: "REQUEST", value: "GetCapabilities"), .init(name: "LAYER", value: ciopsU)]
        let xml = String(decoding: try await get(c.url!), as: UTF8.self)
        func dimension(_ name: String) -> String? {
            guard let r = xml.range(of: "<Dimension name=\"\(name)\""),
                  let s = xml[r.upperBound...].range(of: ">"), let e = xml[s.upperBound...].range(of: "</Dimension>") else { return nil }
            return String(xml[s.upperBound..<e.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let ref = dimension("reference_time"), let time = dimension("time") else {
            throw NSError(domain: "CIOPS", code: 1, userInfo: [NSLocalizedDescriptionKey: "GeoMet did not list CIOPS-East times."])
        }
        let runs = expand(ref)
        guard !runs.isEmpty, let latest = expand(time).last else {
            throw NSError(domain: "CIOPS", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not read CIOPS-East run times."])
        }
        return CIOPSAvailability(runs: runs, latest: latest)
    }

    /// Hourly surface currents over `box` for the hours of [start, end] that CIOPS-East has,
    /// on at most `maxPerSide` × `maxPerSide` points (native 2 km where the area is small).
    /// Points on land are dropped. Returns the observations and the span covered.
    static func fetchCIOPS(box: Box, start: Date, end: Date, maxPerSide: Int = 28, coast: Coastline?,
                           progress: ((String) -> Void)? = nil) async throws -> (obs: [EnvObservation], span: ClosedRange<Date>?) {
        guard ciopsCovers(box) else { return ([], nil) }
        let avail = try await ciopsAvailability()
        guard let earliest = avail.earliest else { return ([], nil) }
        // Hours wanted and the freshest run for each (lead ≥ 1 h, ≤ 48 h).
        func hour(_ d: Date, up: Bool) -> Date {
            let h = d.timeIntervalSinceReferenceDate / 3600
            return Date(timeIntervalSinceReferenceDate: (up ? h.rounded(.up) : h.rounded(.down)) * 3600)
        }
        var jobs: [(Date, Date)] = []   // (valid time, run)
        var t = hour(max(start, earliest), up: false)
        let last = min(end, avail.latest)
        while t <= last {
            if let run = avail.runs.last(where: { $0 <= t.addingTimeInterval(-3600) && t <= $0.addingTimeInterval(48 * 3600) }) {
                jobs.append((t, run))
            }
            t = t.addingTimeInterval(3600)
        }
        guard !jobs.isEmpty else { return ([], nil) }

        // Native spacing 0.0303° × 0.02°; fewer points if the area is large.
        let nx = max(2, min(maxPerSide, Int(((box.east - box.west) / 0.0303).rounded(.up))))
        let ny = max(2, min(maxPerSide, Int(((box.north - box.south) / 0.02).rounded(.up))))
        let (west, east, south, north) = (box.west, box.east, box.south, box.north)
        let request: @Sendable (String, Date, Date) -> URL = { layer, time, run in
            ciopsRequest(layer, time, run, west: west, east: east, south: south, north: north, nx: nx, ny: ny)
        }

        // A few requests at a time (GeoMet's usage policy asks for moderation).
        var grids: [Date: (GeoGrid, GeoGrid)] = [:]
        var done = 0
        try await withThrowingTaskGroup(of: (Date, GeoGrid, GeoGrid).self) { group in
            var next = 0
            func add() {
                guard next < jobs.count else { return }
                let (time, run) = jobs[next]; next += 1
                group.addTask {
                    async let u = get(request(ciopsU, time, run))
                    async let v = get(request(ciopsV, time, run))
                    return (time, try GeoGrid(tiff: try await u), try GeoGrid(tiff: try await v))
                }
            }
            for _ in 0..<4 { add() }
            while let (time, u, v) = try await group.next() {
                grids[time] = (u, v)
                done += 1
                if done % 12 == 0 { progress?("CIOPS-East: \(done) of \(jobs.count) hours…") }
                add()
            }
        }

        // Points: those of the first grid that are at sea.
        guard let (u0, _) = grids[jobs[0].0] else { return ([], nil) }
        var sea: [(Int, GeoPoint)] = []
        for j in 0..<u0.height {
            for i in 0..<u0.width {
                let p = u0.centre(i, j)
                if coast?.isLand(p) == true { continue }
                sea.append((j * u0.width + i, p))
            }
        }
        var out: [EnvObservation] = []
        for (time, _) in jobs {
            guard let (u, v) = grids[time], u.values.count == u0.values.count, v.values.count == u0.values.count else { continue }
            for (k, (idx, p)) in sea.enumerated() {
                let uu = Double(u.values[idx]), vv = Double(v.values[idx])
                // Land / masked cells are exactly zero in both components.
                guard uu.isFinite, vv.isFinite, abs(uu) < 10, abs(vv) < 10, uu != 0 || vv != 0 else { continue }
                var dir = atan2(uu, vv) * 180 / .pi
                if dir < 0 { dir += 360 }
                out.append(EnvObservation(station: "\(ciopsPrefix) \(k + 1)", position: p, time: time,
                                          speedKnots: Units.knots(hypot(uu, vv)), directionDeg: dir))
            }
        }
        let times = out.map(\.time)
        guard let a = times.min(), let b = times.max() else { return ([], nil) }
        return (out, a...b)
    }

    private nonisolated static func ciopsRequest(_ layer: String, _ time: Date, _ run: Date, west: Double, east: Double,
                                             south: Double, north: Double, nx: Int, ny: Int) -> URL {
        var c = URLComponents(string: geomet)!
        c.queryItems = [
            .init(name: "SERVICE", value: "WCS"), .init(name: "VERSION", value: "2.0.1"), .init(name: "REQUEST", value: "GetCoverage"),
            .init(name: "COVERAGEID", value: layer), .init(name: "SUBSETTINGCRS", value: "EPSG:4326"), .init(name: "OUTPUTCRS", value: "EPSG:4326"),
            .init(name: "SUBSET", value: String(format: "x(%.4f,%.4f)", west, east)),
            .init(name: "SUBSET", value: String(format: "y(%.4f,%.4f)", south, north)),
            .init(name: "SIZE", value: "x(\(nx))"), .init(name: "SIZE", value: "y(\(ny))"),
            .init(name: "FORMAT", value: "image/tiff"),
            .init(name: "TIME", value: iso.string(from: time)), .init(name: "DIM_REFERENCE_TIME", value: iso.string(from: run)),
        ]
        return c.url!
    }

    // ISO8601DateFormatter is thread-safe.
    private nonisolated(unsafe) static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Times of an ISO 8601 "start/end/PTnH" interval (or a comma list).
    private static func expand(_ s: String) -> [Date] {
        if s.contains(",") { return s.split(separator: ",").compactMap { iso.date(from: String($0)) } }
        let p = s.split(separator: "/").map(String.init)
        guard p.count == 3, let a = iso.date(from: p[0]), let b = iso.date(from: p[1]) else { return iso.date(from: s).map { [$0] } ?? [] }
        var step = 3600.0
        if p[2].hasPrefix("PT"), p[2].hasSuffix("H"), let h = Double(p[2].dropFirst(2).dropLast()) { step = h * 3600 }
        else if p[2].hasPrefix("PT"), p[2].hasSuffix("M"), let m = Double(p[2].dropFirst(2).dropLast()) { step = m * 60 }
        var out: [Date] = []
        var t = a
        while t <= b && out.count < 10_000 { out.append(t); t = t.addingTimeInterval(step) }
        return out
    }

    private static func get(_ url: URL) async throws -> Data {
        var r = URLRequest(url: url, timeoutInterval: 60)
        r.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: r)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw NSError(domain: "GeoMet", code: (resp as? HTTPURLResponse)?.statusCode ?? 0,
                          userInfo: [NSLocalizedDescriptionKey: "GeoMet returned HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)."])
        }
        // GeoMet reports errors as XML with HTTP 200.
        if data.starts(with: Data("<?xml".utf8)), String(decoding: data.prefix(400), as: UTF8.self).contains("ServiceException") {
            let text = String(decoding: data, as: UTF8.self)
            let msg = text.range(of: "<ogc:ServiceException[^>]*>", options: .regularExpression)
                .flatMap { r in text[r.upperBound...].range(of: "</ogc:ServiceException>").map { String(text[r.upperBound..<$0.lowerBound]) } }
            throw NSError(domain: "GeoMet", code: 3, userInfo: [NSLocalizedDescriptionKey: "GeoMet: " + (msg ?? "service exception").trimmingCharacters(in: .whitespacesAndNewlines)])
        }
        return data
    }
}

/// A single-band float32 GeoTIFF on a lat/lon grid (what GeoMet's WCS returns): little-endian,
/// uncompressed strips, ModelPixelScale + ModelTiepoint georeferencing (pixel is area).
nonisolated struct GeoGrid: Sendable {
    var width: Int, height: Int
    var values: [Float]          // row-major from the top row
    var west: Double, north: Double, dLon: Double, dLat: Double

    func centre(_ i: Int, _ j: Int) -> GeoPoint {
        GeoPoint(lat: north - (Double(j) + 0.5) * dLat, lon: west + (Double(i) + 0.5) * dLon)
    }

    init(tiff d: Data) throws {
        let b = [UInt8](d)
        func fail(_ m: String) -> Error { NSError(domain: "GeoTIFF", code: 1, userInfo: [NSLocalizedDescriptionKey: m]) }
        guard b.count > 8, b[0] == 0x49, b[1] == 0x49 else { throw fail("Not a little-endian TIFF.") }
        func u16(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        func f64(_ o: Int) -> Double {
            var v: UInt64 = 0
            for k in 0..<8 { v |= UInt64(b[o + k]) << (8 * UInt64(k)) }
            return Double(bitPattern: v)
        }
        let ifd = u32(4)
        guard ifd + 2 <= b.count else { throw fail("Bad TIFF directory.") }
        var w = 0, h = 0, bps = 0, fmt = 1, comp = 1
        var offsets: [Int] = [], counts: [Int] = []
        var scale: [Double] = [], tie: [Double] = []
        let typeSize = [1: 1, 2: 1, 3: 2, 4: 4, 5: 8, 11: 4, 12: 8, 16: 8]
        for k in 0..<u16(ifd) {
            let e = ifd + 2 + 12 * k
            guard e + 12 <= b.count else { throw fail("Truncated TIFF.") }
            let tag = u16(e), type = u16(e + 2), n = u32(e + 4)
            let size = (typeSize[type] ?? 1) * n
            let at = size <= 4 ? e + 8 : u32(e + 8)
            guard at + size <= b.count else { throw fail("Truncated TIFF.") }
            func ints() -> [Int] { (0..<n).map { type == 3 ? u16(at + 2 * $0) : u32(at + 4 * $0) } }
            switch tag {
            case 256: w = ints()[0]
            case 257: h = ints()[0]
            case 258: bps = ints()[0]
            case 259: comp = ints()[0]
            case 273: offsets = ints()
            case 279: counts = ints()
            case 339: fmt = ints()[0]
            case 33550: scale = (0..<n).map { f64(at + 8 * $0) }
            case 33922: tie = (0..<n).map { f64(at + 8 * $0) }
            default: break
            }
        }
        guard w > 0, h > 0, bps == 32, fmt == 3, comp == 1, scale.count >= 2, tie.count >= 6,
              offsets.count == counts.count, !offsets.isEmpty else { throw fail("Unsupported GeoTIFF (expected uncompressed float32).") }
        var raw: [UInt8] = []
        raw.reserveCapacity(w * h * 4)
        for (o, c) in zip(offsets, counts) {
            guard o + c <= b.count else { throw fail("Truncated TIFF data.") }
            raw += b[o..<(o + c)]
        }
        guard raw.count >= w * h * 4 else { throw fail("Short TIFF data.") }
        values = (0..<(w * h)).map { i in
            Float(bitPattern: UInt32(raw[4 * i]) | UInt32(raw[4 * i + 1]) << 8 | UInt32(raw[4 * i + 2]) << 16 | UInt32(raw[4 * i + 3]) << 24)
        }
        width = w; height = h
        dLon = scale[0]; dLat = scale[1]
        // Tie point: raster (I, J) ↔ model (X, Y).
        west = tie[3] - tie[0] * dLon
        north = tie[4] + tie[1] * dLat
    }
}
