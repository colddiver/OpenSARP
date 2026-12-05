import Foundation

/// Search-pattern geometry, ported from lib/patterns/pattern.c.
nonisolated struct PatternGeometry: Sendable {
    /// Outline of the area covered (box for parallel track / expanding square, circle for sector).
    var outline: [GeoPoint] = []
    /// The SRU track to fly / steam, starting at the CSP.
    var track: [GeoPoint] = []
    /// Sector centre, when applicable.
    var centre: GeoPoint?
    /// Effective coverage used for POD (pod.c): W/S, except sector (W / ½S) and custom track (1).
    var coverage: Double = 0
}

nonisolated enum PatternEngine {

    /// Corrected sweep width W (metres): uncorrected × Fw × Fv × Ff (set_sru_parameters).
    static func sweep(_ sru: SRU, settings: ScenarioSettings) -> Double {
        let (fw, fv) = corrections(sru, settings: settings)
        return Catalog.uncorrectedSweep(visibilityNM: settings.visibilityNM, sruType: sru.sruType, target: sru.searchTarget)
            * fw * fv * sru.ff
    }

    /// Corrected sweep width (metres) of an SRU for any search object type: the same tables
    /// and corrections, with the object type in place of the SRU's own search target. Used by
    /// the Monte Carlo search update, where each search object is detected with its own W.
    static func sweep(_ sru: SRU, targetType t: Int, visibilityNM vis: Double, seaStateFeet sea: Double) -> Double {
        let fw = sru.autoCorrections ? Catalog.fw(seaStateFeet: sea, target: t) : sru.fw
        let fv = sru.autoCorrections ? Catalog.fv(speedKnots: sru.speedKnots, sruType: sru.sruType, target: t) : sru.fv
        return Catalog.uncorrectedSweep(visibilityNM: vis, sruType: sru.sruType, target: t) * fw * fv * sru.ff
    }

    static func corrections(_ sru: SRU, settings: ScenarioSettings) -> (fw: Double, fv: Double) {
        guard sru.autoCorrections else { return (sru.fw, sru.fv) }
        return (Catalog.fw(seaStateFeet: settings.seaStateFeet, target: sru.searchTarget),
                Catalog.fv(speedKnots: sru.speedKnots, sruType: sru.sruType, target: sru.searchTarget))
    }

    /// Transit time (seconds) from start point to CSP and from end of search to recovery point.
    static func transitTime(_ sru: SRU, geometry: PatternGeometry) -> Double {
        guard sru.useTransit, sru.transitSpeedKnots > 0 else { return 0 }
        let speed = Units.mps(knots: sru.transitSpeedKnots)
        var d = 0.0
        if let s = sru.startPoint { d += s.distance(to: sru.pattern.csp) }
        if let r = sru.recoveryPoint, let end = geometry.track.last { d += end.distance(to: r) }
        return d / speed
    }

    /// On-scene search effort available (metres of track): V × ACF × (endurance − transit).
    static func availableTrack(_ sru: SRU, transit: Double) -> Double {
        Units.mps(knots: sru.speedKnots) * sru.safetyFactor * (sru.enduranceHours * 3600 - transit)
    }

    /// init_pattern(): size the pattern from endurance, sweep width and coverage.
    static func autoSized(_ sru: SRU, settings: ScenarioSettings) -> SearchPattern {
        var p = sru.pattern
        let w = sweep(sru, settings: settings)
        guard w > 0, sru.coverage > 0 else { return p }
        p.trackSpacing = w / sru.coverage
        // Transit time depends on the end point; iterate once using the current geometry.
        let transit = transitTime(sru, geometry: geometry(for: sru, pattern: p, sweep: w))
        p.totalTrack = availableTrack(sru, transit: transit)
        guard p.totalTrack > 0 else { return p }
        switch p.type {
        case .parallelTrack:
            p.trackCount = max(1, Int((p.totalTrack / p.trackSpacing).squareRoot().rounded()))
            p.trackLength = (p.totalTrack + p.trackSpacing) / Double(p.trackCount) - p.trackSpacing
        case .expandingSquare:
            sizeExpandingSquare(&p)
        case .customTrack:
            if p.customPoints.count < 2 {
                let leg = p.totalTrack / 2
                let p1 = p.csp.moved(bearing: 45, distance: leg)
                p.customPoints = [p.csp, p1, p1.moved(bearing: 135, distance: leg)]
            }
        case .sector:
            p.trackCount = 6
            let angle = 2 * Double.pi / 6
            p.trackLength = p.totalTrack / (6 + 12 * sin(angle / 2))
            // init_pattern(): CSP at the centre for vessels, on the perimeter for aircraft, unless
            // the user chose otherwise (sizing runs on every change, so it mustn't override that).
            p.sectorCSPAtCentre = p.sectorCSPChoice ?? Catalog.isSurfaceSRU(sru.sruType)
        }
        return p
    }

    /// expanding_square(): number of legs and outermost leg length for the available track.
    static func sizeExpandingSquare(_ p: inout SearchPattern) {
        guard p.trackSpacing > 0 else { return }
        var sum = 0.0, i = 1
        var ii = 1.0
        while true {
            ii = ceil(Double(i) / 2)
            sum += ii * p.trackSpacing
            if sum >= p.totalTrack || i > 2000 { break }
            i += 1
        }
        p.trackCount = i
        p.trackLength = ii * p.trackSpacing
    }

    static func geometry(for sru: SRU, settings: ScenarioSettings) -> PatternGeometry {
        let w = sweep(sru, settings: settings)
        let p = sru.pattern.autoSize ? autoSized(sru, settings: settings) : sru.pattern
        return geometry(for: sru, pattern: p, sweep: w)
    }

    static func geometry(for sru: SRU, pattern p: SearchPattern, sweep w: Double) -> PatternGeometry {
        geometry(pattern: p, sweep: w)
    }

    static func geometry(pattern p: SearchPattern, sweep w: Double) -> PatternGeometry {
        var g = PatternGeometry()
        let th = p.trackBearing
        let side = p.turnRight ? 90.0 : -90.0
        let back = p.turnRight ? -135.0 : 135.0
        let ts = p.trackSpacing, tl = p.trackLength
        switch p.type {
        case .parallelTrack:
            guard ts > 0, tl > 0, p.trackCount > 0 else { return g }
            let n = Double(p.trackCount)
            let l0 = p.csp.moved(bearing: th + back, distance: ts * 0.5.squareRoot())
            let l1 = l0.moved(bearing: th, distance: tl + ts)
            let l2 = l1.moved(bearing: th + side, distance: n * ts)
            let l3 = l2.moved(bearing: th, distance: -(tl + ts))
            g.outline = [l0, l1, l2, l3, l0]
            var pts = [p.csp]
            var cur = p.csp.moved(bearing: th, distance: tl)
            pts.append(cur)
            var forward = false
            for _ in 1..<max(1, p.trackCount) {
                cur = cur.moved(bearing: th + side, distance: ts); pts.append(cur)
                cur = cur.moved(bearing: th, distance: forward ? tl : -tl); pts.append(cur)
                forward.toggle()
            }
            g.track = pts
            g.coverage = w / ts
        case .expandingSquare:
            guard ts > 0, p.trackCount > 0 else { return g }
            let sidelen = Int((tl / ts).rounded()) % 2 > 0 ? tl - ts : tl
            let l0 = p.csp.moved(bearing: th + back, distance: (ts + sidelen) * 0.5.squareRoot())
            let l1 = l0.moved(bearing: th, distance: tl + ts)
            let l2 = l1.moved(bearing: th + side, distance: tl + ts)
            let l3 = l2.moved(bearing: th, distance: -(tl + ts))
            g.outline = [l0, l1, l2, l3, l0]
            var pts = [p.csp, p.csp.moved(bearing: th, distance: ts)]
            var sum = ts
            for i in 7..<(p.trackCount + 6) {
                let j = i - 5
                let ii = ceil(Double(j) / 2)
                sum += ii * ts
                var len = ii * ts
                if sum > p.totalTrack { len = p.totalTrack - (sum - ii * ts) }
                let leg = j % 4
                let bearing: Double, sign: Double
                switch leg {
                case 0: bearing = th + side; sign = -1
                case 1: bearing = th; sign = 1
                case 2: bearing = th + side; sign = 1
                default: bearing = th; sign = -1
                }
                pts.append(pts.last!.moved(bearing: bearing, distance: sign * max(0, len)))
                if sum > p.totalTrack { break }
            }
            g.track = pts
            g.coverage = w / ts
        case .sector:
            guard tl > 0 else { return g }
            let n = max(3, p.trackCount == 0 ? 6 : p.trackCount)
            let angle = 360.0 / Double(n)
            let spacing = 2 * tl * sin(angle * .pi / 180 / 2)
            let sign = p.turnRight ? 1.0 : -1.0
            let centre = p.sectorCSPAtCentre ? p.csp : p.csp.moved(bearing: th, distance: tl)
            g.centre = centre
            let outer = tl + w / 2
            var b = th + 180
            var outline: [GeoPoint] = []
            for _ in 0...n {
                outline.append(centre.moved(bearing: b, distance: outer))
                b += angle * sign
            }
            g.outline = outline
            let np = 2 * n + 3 + (p.sectorCSPAtCentre ? 1 : 0)
            let cspIndex = n + 2
            var pts = [p.csp]
            let turn = 90 + 0.5 * angle
            var heading = th
            for i in (cspIndex + 1)..<np {
                let len: Double
                if i % 2 == 0 { len = spacing }
                else if (i == cspIndex + 1 || i == np - 1) && p.sectorCSPAtCentre { len = tl }
                else { len = 2 * tl }
                pts.append(pts.last!.moved(bearing: heading, distance: len))
                heading += turn * sign
            }
            g.track = pts
            g.coverage = spacing > 0 ? w / (0.5 * spacing) : 0
        case .customTrack:
            g.track = p.customPoints.isEmpty ? [p.csp] : p.customPoints
            g.coverage = 1
        }
        return g
    }

    /// Whether two pattern outlines overlap: a corner of one inside the other or edges crossing
    /// (check_for_overlaps(), pattern_event_proc.c).
    static func outlinesOverlap(_ a: [GeoPoint], _ b: [GeoPoint]) -> Bool {
        guard a.count >= 3, b.count >= 3 else { return false }
        let o = a[0]
        let pa = a.map { $0.localXY(from: o) }, pb = b.map { $0.localXY(from: o) }
        func inside(_ p: (x: Double, y: Double), _ poly: [(x: Double, y: Double)]) -> Bool {
            var c = false
            var j = poly.count - 1
            for i in poly.indices {
                let (xi, yi) = (poly[i].x, poly[i].y), (xj, yj) = (poly[j].x, poly[j].y)
                if (yi > p.y) != (yj > p.y), p.x < (xj - xi) * (p.y - yi) / (yj - yi) + xi { c.toggle() }
                j = i
            }
            return c
        }
        func crosses(_ p1: (x: Double, y: Double), _ p2: (x: Double, y: Double), _ q1: (x: Double, y: Double), _ q2: (x: Double, y: Double)) -> Bool {
            func orient(_ a: (x: Double, y: Double), _ b: (x: Double, y: Double), _ c: (x: Double, y: Double)) -> Double {
                (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
            }
            return orient(p1, p2, q1) * orient(p1, p2, q2) < 0 && orient(q1, q2, p1) * orient(q1, q2, p2) < 0
        }
        if pa.contains(where: { inside($0, pb) }) || pb.contains(where: { inside($0, pa) }) { return true }
        for i in pa.indices {
            let a1 = pa[i], a2 = pa[(i + 1) % pa.count]
            for j in pb.indices where crosses(a1, a2, pb[j], pb[(j + 1) % pb.count]) { return true }
        }
        return false
    }

    static func trackLength(_ pts: [GeoPoint]) -> Double {
        zip(pts, pts.dropFirst()).reduce(0) { $0 + $1.0.distance(to: $1.1) }
    }
}

/// Probability of detection over the search area (pod.c).
nonisolated enum PODCalculator {
    struct SRUPOD: Sendable { var id: UUID; var coverage: Double; var pod: Double }
    struct Result: Sendable { var total: Double; var perSRU: [SRUPOD]; var usedPolygon: Bool }

    /// Rasterises the search polygon (or, without one, the union of pattern areas) and
    /// combines the SRUs covering each cell, as calc_area_intersect / calc_pod do.
    static func compute(scenario: Scenario, geometries: [UUID: PatternGeometry], sweeps: [UUID: Double]) -> Result {
        let srus = scenario.srus.filter { geometries[$0.id] != nil }
        let perSRU = srus.map { s -> SRUPOD in
            let c = geometries[s.id]!.coverage
            return SRUPOD(id: s.id, coverage: c, pod: Catalog.pod(coverage: c, searches: s.searchNumber))
        }
        guard !srus.isEmpty else { return Result(total: 0, perSRU: perSRU, usedPolygon: false) }
        let polygon = scenario.searchPolygon.count >= 3 ? scenario.searchPolygon : nil

        var all: [GeoPoint] = polygon ?? []
        if polygon == nil {
            for s in srus { all += geometries[s.id]!.outline + geometries[s.id]!.track }
        }
        guard !all.isEmpty else { return Result(total: 0, perSRU: perSRU, usedPolygon: polygon != nil) }
        let origin = GeoPoint(lat: all.map(\.lat).reduce(0, +) / Double(all.count),
                              lon: all.map(\.lon).reduce(0, +) / Double(all.count))
        func xy(_ p: GeoPoint) -> (Double, Double) { let v = p.localXY(from: origin); return (v.x, v.y) }

        struct Shape { var poly: [(Double, Double)]; var line: [(Double, Double)]; var halfWidth: Double }
        let shapes: [Shape] = srus.map { s in
            let g = geometries[s.id]!
            if s.pattern.type == .customTrack {
                return Shape(poly: [], line: g.track.map(xy), halfWidth: (sweeps[s.id] ?? 0) / 2)
            }
            return Shape(poly: g.outline.map(xy), line: [], halfWidth: 0)
        }
        let polyXY = polygon?.map(xy)
        var xs: [Double] = [], ys: [Double] = []
        if let pp = polyXY { xs = pp.map(\.0); ys = pp.map(\.1) } else {
            for sh in shapes {
                for v in sh.poly { xs.append(v.0); ys.append(v.1) }
                for v in sh.line { xs += [v.0 - sh.halfWidth, v.0 + sh.halfWidth]; ys += [v.1 - sh.halfWidth, v.1 + sh.halfWidth] }
            }
        }
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max(),
              maxX > minX, maxY > minY else { return Result(total: 0, perSRU: perSRU, usedPolygon: polygon != nil) }
        let n = 240
        let dx = (maxX - minX) / Double(n), dy = (maxY - minY) / Double(n)
        var areaCells = 0
        var combos: [[Int]: Int] = [:]
        for r in 0..<n {
            let y = minY + (Double(r) + 0.5) * dy
            for c in 0..<n {
                let x = minX + (Double(c) + 0.5) * dx
                if let pp = polyXY, !pointInPolygon(x, y, pp) { continue }
                var covering: [Int] = []
                for (i, sh) in shapes.enumerated() {
                    let inside = sh.poly.count >= 3 ? pointInPolygon(x, y, sh.poly)
                        : distanceToPolyline(x, y, sh.line) <= sh.halfWidth
                    if inside { covering.append(i) }
                }
                if polyXY != nil { areaCells += 1 }
                else if !covering.isEmpty { areaCells += 1 }
                if !covering.isEmpty { combos[covering, default: 0] += 1 }
            }
        }
        guard areaCells > 0 else { return Result(total: 0, perSRU: perSRU, usedPolygon: polygon != nil) }
        var total = 0.0
        for (combo, count) in combos {
            var covSum = 0.0, searches = 0
            for i in combo {
                covSum += Double(srus[i].searchNumber) * perSRU[i].coverage
                searches += srus[i].searchNumber
            }
            guard searches > 0 else { continue }
            total += Double(count) / Double(areaCells) * Catalog.pod(coverage: covSum / Double(searches), searches: searches)
        }
        return Result(total: total, perSRU: perSRU, usedPolygon: polygon != nil)
    }

    static func pointInPolygon(_ x: Double, _ y: Double, _ poly: [(Double, Double)]) -> Bool {
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let (xi, yi) = poly[i], (xj, yj) = poly[j]
            if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi) + xi { inside.toggle() }
            j = i
        }
        return inside
    }

    static func distanceToPolyline(_ x: Double, _ y: Double, _ line: [(Double, Double)]) -> Double {
        guard line.count > 1 else {
            return line.first.map { hypot(x - $0.0, y - $0.1) } ?? .infinity
        }
        var best = Double.infinity
        for (a, b) in zip(line, line.dropFirst()) {
            let vx = b.0 - a.0, vy = b.1 - a.1
            let len2 = vx * vx + vy * vy
            let t = len2 > 0 ? max(0, min(1, ((x - a.0) * vx + (y - a.1) * vy) / len2)) : 0
            best = min(best, hypot(x - (a.0 + t * vx), y - (a.1 + t * vy)))
        }
        return best
    }

    /// Polygon area in NM².
    static func areaNM2(_ pts: [GeoPoint]) -> Double {
        guard pts.count >= 3 else { return 0 }
        let o = pts[0]
        let v = pts.map { $0.localXY(from: o) }
        var a = 0.0
        for i in 0..<v.count {
            let j = (i + 1) % v.count
            a += v[i].x * v[j].y - v[j].x * v[i].y
        }
        return abs(a) / 2 / (Units.metresPerNM * Units.metresPerNM)
    }
}

// MARK: - Editing patterns on the map

/// On-map handles of a search pattern.
nonisolated enum PatternHandle: Hashable, Sendable {
    /// Centre: drag to move the whole pattern.
    case move
    /// Beyond the leading edge: drag to turn the pattern about its centre.
    case rotate
    /// Parallel track: far end of the legs; drag to lengthen or shorten the legs.
    case length
    /// Parallel track: far side; drag to add or remove legs at the same track spacing.
    case width
    /// Expanding square: corner, drag to add or remove rings of legs. Sector: radius.
    case size
}

extension PatternEngine {
    /// The pattern as drawn: auto-sized from endurance or as stored.
    static func effectivePattern(_ sru: SRU, settings: ScenarioSettings) -> SearchPattern {
        sru.pattern.autoSize ? autoSized(sru, settings: settings) : sru.pattern
    }

    /// Pattern frame: centre, unit directions along the legs (`th`) and towards the side the
    /// pattern grows (`side`), and half extents in metres.
    struct Frame {
        var centre: GeoPoint
        var th: Double
        var side: Double
        var halfAlong: Double
        var halfAcross: Double
    }

    static func frame(_ p: SearchPattern, sweep w: Double) -> Frame? {
        let side = p.trackBearing + (p.turnRight ? 90 : -90)
        switch p.type {
        case .parallelTrack:
            let a = p.trackLength + p.trackSpacing, b = Double(p.trackCount) * p.trackSpacing
            guard a > 0, b > 0 else { return nil }
            let l0 = p.csp.moved(bearing: p.trackBearing + (p.turnRight ? -135.0 : 135.0), distance: p.trackSpacing * 0.5.squareRoot())
            let c = l0.moved(bearing: p.trackBearing, distance: a / 2).moved(bearing: side, distance: b / 2)
            return Frame(centre: c, th: p.trackBearing, side: side, halfAlong: a / 2, halfAcross: b / 2)
        case .expandingSquare:
            let g = geometry(pattern: p, sweep: w)
            guard g.outline.count >= 4 else { return nil }
            let c = GeoPoint(lat: (g.outline[0].lat + g.outline[2].lat) / 2, lon: (g.outline[0].lon + g.outline[2].lon) / 2)
            let half = (p.trackLength + p.trackSpacing) / 2
            return Frame(centre: c, th: p.trackBearing, side: side, halfAlong: half, halfAcross: half)
        case .sector:
            guard p.trackLength > 0 else { return nil }
            let c = p.sectorCSPAtCentre ? p.csp : p.csp.moved(bearing: p.trackBearing, distance: p.trackLength)
            let r = p.trackLength + w / 2
            return Frame(centre: c, th: p.trackBearing, side: side, halfAlong: r, halfAcross: r)
        case .customTrack:
            return nil
        }
    }

    static func handles(_ p: SearchPattern, sweep w: Double) -> [(PatternHandle, GeoPoint)] {
        guard let f = frame(p, sweep: w) else { return [] }
        let reach = f.halfAlong + max(Units.metres(nm: 0.5), 0.5 * max(f.halfAlong, f.halfAcross))
        var out: [(PatternHandle, GeoPoint)] = [
            (.move, f.centre),
            (.rotate, f.centre.moved(bearing: f.th, distance: reach)),
        ]
        switch p.type {
        case .parallelTrack:
            out.append((.length, f.centre.moved(bearing: f.th, distance: f.halfAlong)))
            out.append((.width, f.centre.moved(bearing: f.side, distance: f.halfAcross)))
        case .expandingSquare:
            out.append((.size, f.centre.moved(bearing: f.th, distance: f.halfAlong).moved(bearing: f.side, distance: f.halfAcross)))
        case .sector:
            out.append((.size, f.centre.moved(bearing: f.side, distance: f.halfAcross)))
        case .customTrack: break
        }
        return out
    }

    /// Pattern after dragging `handle` to `q`. Resizing adds or removes legs where the pattern
    /// has discrete legs (parallel track width, expanding square) and keeps the track spacing;
    /// leg length (parallel track) and sector radius change continuously. Rotation is about
    /// the pattern centre; resizing keeps the CSP side fixed (sector: keeps the centre).
    static func edited(_ p0: SearchPattern, handle: PatternHandle, to q: GeoPoint, sweep w: Double) -> SearchPattern {
        var p = p0
        p.autoSize = false
        guard let f = frame(p0, sweep: w) else { return p }
        func project(_ q: GeoPoint, from o: GeoPoint, bearing: Double) -> Double {
            let v = q.localXY(from: o)
            let r = bearing * .pi / 180
            return v.x * sin(r) + v.y * cos(r)
        }
        let ts = p.trackSpacing
        switch handle {
        case .move:
            let d = q.localXY(from: f.centre)
            p.csp = shifted(p.csp, dx: d.x, dy: d.y)
            p.customPoints = p.customPoints.map { shifted($0, dx: d.x, dy: d.y) }
            return p
        case .rotate:
            p.trackBearing = (f.centre.bearing(to: q) + 360).truncatingRemainder(dividingBy: 360)
            if let f1 = frame(p, sweep: w) {
                let d = f.centre.localXY(from: f1.centre)
                p.csp = shifted(p.csp, dx: d.x, dy: d.y)
            }
        case .length:
            guard p.type == .parallelTrack, ts > 0 else { return p }
            let back = f.centre.moved(bearing: f.th, distance: -f.halfAlong)
            let a = project(q, from: back, bearing: f.th)
            p.trackLength = max(Units.metres(nm: 0.1), a - ts)
        case .width:
            guard p.type == .parallelTrack, ts > 0 else { return p }
            let near = f.centre.moved(bearing: f.side, distance: -f.halfAcross)
            let b = project(q, from: near, bearing: f.side)
            p.trackCount = max(1, min(500, Int((b / ts).rounded())))
        case .size:
            switch p.type {
            case .expandingSquare:
                guard ts > 0 else { return p }
                let half = max(abs(project(q, from: f.centre, bearing: f.th)), abs(project(q, from: f.centre, bearing: f.side)))
                // Outline side = (k + 1)·S for k complete rings of legs (1,1,2,2,…,k,k)·S.
                let k = max(1, min(200, Int((2 * half / ts).rounded()) - 1))
                let cspOffset = p.csp.localXY(from: f.centre)
                p.totalTrack = ts * Double(k * (k + 1)) - 0.001
                sizeExpandingSquare(&p)
                // Keep the pattern centred where it was.
                if let f1 = frame(p, sweep: w) {
                    let now = p.csp.localXY(from: f1.centre)
                    p.csp = shifted(p.csp, dx: cspOffset.x - now.x, dy: cspOffset.y - now.y)
                }
                return p
            case .sector:
                p.trackLength = max(Units.metres(nm: 0.1), f.centre.distance(to: q) - w / 2)
                if !p.sectorCSPAtCentre { p.csp = f.centre.moved(bearing: p.trackBearing, distance: -p.trackLength) }
            default: return p
            }
        }
        if p.type != .expandingSquare {
            p.totalTrack = trackLength(geometry(pattern: p, sweep: w).track)
        }
        return p
    }

    private static func shifted(_ g: GeoPoint, dx: Double, dy: Double) -> GeoPoint {
        let v = g.localXY(from: g)
        return GeoPoint.fromLocal(x: v.x + dx, y: v.y + dy, origin: g)
    }

    /// Short description for the drag readout, e.g. "8 legs · 12.0 × 6.4 NM · 104 NM of track".
    static func summary(_ p: SearchPattern, sweep w: Double) -> String {
        let track = Units.nm(trackLength(geometry(pattern: p, sweep: w).track))
        switch p.type {
        case .parallelTrack:
            return String(format: "%d legs × %.1f NM · S %.2f NM · %.0f NM of track · %03.0f°T",
                          p.trackCount, Units.nm(p.trackLength), Units.nm(p.trackSpacing), track, p.trackBearing)
        case .expandingSquare:
            return String(format: "%d legs · %.1f NM square · S %.2f NM · %.0f NM of track · %03.0f°T",
                          p.trackCount, Units.nm(p.trackLength + p.trackSpacing), Units.nm(p.trackSpacing), track, p.trackBearing)
        case .sector:
            return String(format: "Radius %.1f NM · %.0f NM of track · %03.0f°T", Units.nm(p.trackLength), track, p.trackBearing)
        case .customTrack:
            return String(format: "%.0f NM of track", track)
        }
    }
}
