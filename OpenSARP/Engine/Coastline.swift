import Foundation

/// World shoreline used to strand drifts on the coast: GSHHG 2.3.7 full resolution, level 1
/// (land/ocean boundary; lakes count as land, Antarctica south of 60° S is not included),
/// built into `Coastline.bin` by `tools/build-coastline.py`.
///
/// The file holds the shoreline segments of each 1° tile and whether the tile's reference
/// point (its south-west corner, offset half a quantum) is on land. A tile is decoded on first
/// use and split into 16 × 16 cells, each with its segments and the land state of its own
/// reference point; a point is on land when the number of shoreline crossings between it and
/// its cell's reference point has the other parity.
nonisolated final class Coastline: @unchecked Sendable {
    static let shared: Coastline? = Bundle.main.url(forResource: "Coastline", withExtension: "bin")
        .flatMap { try? Coastline(url: $0) }

    private static let half = 0.5e-5          // half a quantum (1e-5°)
    private static let sub = 16                // cells per tile side
    private static let cellSize = 1.0 / Double(sub)
    static let southLimit = -60.0

    private struct Tile {
        var x1: [Float] = [], y1: [Float] = [], x2: [Float] = [], y2: [Float] = []   // degrees from the corner
        var cells: [[Int32]] = []          // segment indices per cell, row-major
        var refLand: [Bool] = []           // per cell, at its reference point
        var uniform: Bool?                 // a tile without shoreline is all land or all water
    }

    private let data: Data
    private let landBits: Data
    private let directory: [Int: Range<Int>]
    private let lock = NSLock()
    private var cache: [Int: Tile] = [:]

    init(url: URL) throws {
        let d = try Data(contentsOf: url, options: .mappedIfSafe)
        guard d.count >= 8112, d.prefix(4) == Data("CSLM".utf8) else { throw CocoaError(.fileReadCorruptFile) }
        func u32(_ o: Int) -> Int { Int(d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: o, as: UInt32.self).littleEndian }) }
        var dir: [Int: Range<Int>] = [:]
        let n = u32(8108)
        for k in 0..<n {
            let o = 8112 + 12 * k
            let off = u32(o + 4)
            dir[u32(o)] = off..<(off + u32(o + 8))
        }
        data = d
        landBits = d.subdata(in: 8..<8108)
        directory = dir
    }

    // MARK: Queries

    /// Whether a point is on land.
    func isLand(_ p: GeoPoint) -> Bool {
        guard let (index, x, y) = Self.locate(p) else { return false }
        let t = tile(index)
        if let u = t.uniform { return u }
        let i = min(Self.sub - 1, Int(x / Self.cellSize)), j = min(Self.sub - 1, Int(y / Self.cellSize))
        let c = j * Self.sub + i
        let rx = Double(i) * Self.cellSize + Self.half, ry = Double(j) * Self.cellSize + Self.half
        var land = t.refLand[c]
        for s in t.cells[c] where Self.cross(rx, ry, x, y, t, Int(s)) != nil { land.toggle() }
        return land
    }

    /// Fraction (0…1) of the way from `a` to `b` at which the path first meets the shoreline,
    /// or nil if it stays clear.
    func firstShoreCrossing(from a: GeoPoint, to b: GeoPoint) -> Double? {
        guard abs(b.lon - a.lon) < 180, min(a.lat, b.lat) >= Self.southLimit, max(a.lat, b.lat) < 90 else { return nil }
        let ax = Self.wrap(a.lon), bx = ax + (b.lon - a.lon)
        var best: Double?
        for col in Int(floor(min(ax, bx)))...Int(floor(max(ax, bx))) {
            for row in Int(floor(min(a.lat, b.lat)))...Int(floor(max(a.lat, b.lat))) {
                let wrapped = (col + 180 + 360) % 360
                let index = (row + 90) * 360 + wrapped
                let t = tile(index)
                if t.uniform != nil { continue }
                // Path in this tile's frame.
                let x0 = ax - Double(col), y0 = a.lat - Double(row)
                let x1 = bx - Double(col), y1 = b.lat - Double(row)
                func cell(_ v: Double) -> Int { max(0, min(Self.sub - 1, Int(floor(v / Self.cellSize)))) }
                for j in cell(min(y0, y1))...cell(max(y0, y1)) {
                    for i in cell(min(x0, x1))...cell(max(x0, x1)) {
                        for s in t.cells[j * Self.sub + i] {
                            if let f = Self.cross(x0, y0, x1, y1, t, Int(s)), f < (best ?? .infinity) { best = f }
                        }
                    }
                }
            }
        }
        return best
    }

    /// Nearest shoreline point to `p` and its distance (metres), if closer than `r` metres.
    func nearestShore(to p: GeoPoint, within r: Double) -> (distance: Double, point: GeoPoint)? {
        guard p.lat >= Self.southLimit, p.lat < 89 else { return nil }
        let rad = Double.pi / 180
        let ky = rad * Units.earthRadius, kx = ky * max(0.01, cos(p.lat * rad))
        let dLat = r / ky, dLon = r / kx
        let lon = Self.wrap(p.lon)
        var best: (Double, Double, Double)?   // (d², lon, lat)
        for col in Int(floor(lon - dLon))...Int(floor(lon + dLon)) {
            for row in max(-90, Int(floor(p.lat - dLat)))...min(89, Int(floor(p.lat + dLat))) {
                let wrapped = (col + 180 + 360) % 360
                let t = tile((row + 90) * 360 + wrapped)
                if t.uniform != nil { continue }
                // Point in this tile's frame, metres per degree.
                let x0 = lon - Double(col), y0 = p.lat - Double(row)
                func cell(_ v: Double) -> Int { max(0, min(Self.sub - 1, Int(floor(v / Self.cellSize)))) }
                var seen = Set<Int32>()
                for j in cell(y0 - dLat)...cell(y0 + dLat) {
                    for i in cell(x0 - dLon)...cell(x0 + dLon) {
                        for sIdx in t.cells[j * Self.sub + i] where seen.insert(sIdx).inserted {
                            let s = Int(sIdx)
                            let ax = (Double(t.x1[s]) - x0) * kx, ay = (Double(t.y1[s]) - y0) * ky
                            let bx = (Double(t.x2[s]) - x0) * kx, by = (Double(t.y2[s]) - y0) * ky
                            let dx = bx - ax, dy = by - ay
                            let len2 = dx * dx + dy * dy
                            let f = len2 > 0 ? max(0, min(1, -(ax * dx + ay * dy) / len2)) : 0
                            let qx = ax + f * dx, qy = ay + f * dy
                            let d2 = qx * qx + qy * qy
                            if d2 < r * r, d2 < (best?.0 ?? .infinity) {
                                best = (d2, p.lon + qx / kx, p.lat + qy / ky)
                            }
                        }
                    }
                }
            }
        }
        return best.map { ($0.0.squareRoot(), GeoPoint(lat: $0.2, lon: $0.1)) }
    }

    // MARK: Internals

    private static func wrap(_ lon: Double) -> Double {
        var l = lon.truncatingRemainder(dividingBy: 360)
        if l < -180 { l += 360 } else if l >= 180 { l -= 360 }
        return l
    }

    /// Tile index and position inside the tile (degrees from its corner).
    private static func locate(_ p: GeoPoint) -> (Int, Double, Double)? {
        guard p.lat >= southLimit, p.lat < 90 else { return nil }
        let lon = wrap(p.lon)
        let col = Int(floor(lon)), row = Int(floor(p.lat))
        return ((row + 90) * 360 + col + 180, lon - Double(col), p.lat - Double(row))
    }

    /// Where segment (ax, ay)→(bx, by) crosses shoreline segment `s` (fraction along the
    /// first), counting a shared vertex once.
    @inline(__always)
    private static func cross(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double, _ t: Tile, _ s: Int) -> Double? {
        let cx = Double(t.x1[s]), cy = Double(t.y1[s])
        let sx = Double(t.x2[s]) - cx, sy = Double(t.y2[s]) - cy
        let rx = bx - ax, ry = by - ay
        let den = rx * sy - ry * sx
        guard den != 0 else { return nil }
        let qx = cx - ax, qy = cy - ay
        let f = (qx * sy - qy * sx) / den
        let u = (qx * ry - qy * rx) / den
        return f >= 0 && f <= 1 && u >= 0 && u < 1 ? f : nil
    }

    private func tile(_ index: Int) -> Tile {
        lock.lock(); defer { lock.unlock() }
        if let t = cache[index] { return t }
        let t = build(index)
        cache[index] = t
        return t
    }

    private func build(_ index: Int) -> Tile {
        let land = landBits[index >> 3] >> (index & 7) & 1 == 1
        guard let range = directory[index],
              let raw = try? (data.subdata(in: range) as NSData).decompressed(using: .zlib) as Data
        else { return Tile(uniform: land) }

        var t = Tile()
        raw.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            var o = 0
            func varint() -> Int {
                var v = 0, shift = 0
                while o < b.count {
                    let byte = Int(b[o]); o += 1
                    v |= (byte & 0x7F) << shift
                    if byte < 0x80 { break }
                    shift += 7
                }
                return v
            }
            func zigzag() -> Int { let v = varint(); return (v >> 1) ^ -(v & 1) }
            for _ in 0..<varint() {
                let n = varint()
                var x = 0, y = 0
                var px: Float = 0, py: Float = 0
                for k in 0..<n {
                    x += zigzag(); y += zigzag()
                    let fx = Float(Double(x) * 1e-5), fy = Float(Double(y) * 1e-5)
                    if k > 0 { t.x1.append(px); t.y1.append(py); t.x2.append(fx); t.y2.append(fy) }
                    px = fx; py = fy
                }
            }
        }

        let sub = Self.sub, cs = Self.cellSize
        t.cells = Array(repeating: [], count: sub * sub)
        func cell(_ v: Float) -> Int { max(0, min(sub - 1, Int(floor(Double(v) / cs)))) }
        for s in t.x1.indices {
            for j in cell(min(t.y1[s], t.y2[s]))...cell(max(t.y1[s], t.y2[s])) {
                for i in cell(min(t.x1[s], t.x2[s]))...cell(max(t.x1[s], t.x2[s])) {
                    t.cells[j * sub + i].append(Int32(s))
                }
            }
        }
        // Land state of every cell's reference point, walked from the tile's reference point.
        func flips(_ ax: Double, _ ay: Double, _ bx: Double, _ by: Double) -> Bool {
            var odd = false
            let minX = Float(min(ax, bx)), maxX = Float(max(ax, bx)), minY = Float(min(ay, by)), maxY = Float(max(ay, by))
            for s in t.x1.indices {
                if max(t.x1[s], t.x2[s]) < minX || min(t.x1[s], t.x2[s]) > maxX
                    || max(t.y1[s], t.y2[s]) < minY || min(t.y1[s], t.y2[s]) > maxY { continue }
                if Self.cross(ax, ay, bx, by, t, s) != nil { odd.toggle() }
            }
            return odd
        }
        t.refLand = Array(repeating: false, count: sub * sub)
        let h = Self.half
        for j in 0..<sub {
            for i in 0..<sub {
                let x = Double(i) * cs + h, y = Double(j) * cs + h
                if i == 0 && j == 0 { t.refLand[0] = land; continue }
                if i == 0 {
                    t.refLand[j * sub] = t.refLand[(j - 1) * sub] != flips(h, y - cs, h, y)
                } else {
                    t.refLand[j * sub + i] = t.refLand[j * sub + i - 1] != flips(x - cs, y, x, y)
                }
            }
        }
        return t
    }
}
