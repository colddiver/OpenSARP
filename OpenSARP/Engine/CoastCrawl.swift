import Foundation

/// Coast crawl: a custom track following the shoreline W/2 off it, as CANSARP 5's coast crawl
/// (custtrack_ed_ui.c, coastcrawl() / get_coast_points()).
///
/// CANSARP took the shoreline from its display list, offset it to seaward by W/2 along the
/// bisector at each vertex, smoothed it, removed the loops narrower than the sweep and cut it at
/// the available track. The app's coastline (GSHHG) is stored as loose segments, so the same
/// line is traced instead: from the CSP, each step goes as far towards the land side as it can
/// while keeping W/2 from the nearest shore. Inlets narrower than W are crossed rather than
/// entered, as CANSARP's loop removal did. The trace stops at the available track, back at
/// its start (an island circled once, as single_loop()), or where it can't go on.
nonisolated enum CoastCrawl {
    enum Failure: Error {
        case noCoastline
        case tooFarFromCoast(maxNM: Double)
        case onLand
    }

    /// Turning points of the crawl from `csp`, `sweep` (W, metres) wide, for `totalTrack`
    /// metres, with the land on the right (`landOnRight`) or left.
    static func track(from csp: GeoPoint, sweep: Double, totalTrack: Double, landOnRight: Bool,
                      coast: Coastline? = Coastline.shared) throws -> [GeoPoint] {
        guard let coast else { throw Failure.noCoastline }
        guard !coast.isLand(csp) else { throw Failure.onLand }
        let offset = max(20, sweep / 2)
        // The CSP must be near the coast (CANSARP: within W/2; here more leeway).
        let reach = max(Units.metres(nm: 2), 2 * sweep)
        guard let near = coast.nearestShore(to: csp, within: reach) else {
            throw Failure.tooFarFromCoast(maxNM: Units.nm(reach))
        }
        let step = max(25, min(offset / 2, Units.metres(nm: 0.2)))
        // Toward land = +1 to the right of the heading, −1 to the left.
        let side: Double = landOnRight ? 1 : -1
        // Heading along the coast: perpendicular to the direction to the nearest shore point.
        var heading = csp.bearing(to: near.point) - side * 90
        var pts = [csp]
        var p = csp
        // A CSP closer than W/2 to the shore: move out to W/2 first.
        if near.distance < offset {
            let out = near.point.moved(bearing: near.point.bearing(to: csp), distance: offset * 1.05)
            if !coast.isLand(out), coast.firstShoreCrossing(from: csp, to: out) == nil,
               coast.nearestShore(to: out, within: offset) == nil {
                p = out
                pts.append(out)
            }
        }
        let start = p
        var length = 0.0
        let maxSteps = Int(totalTrack / step) * 3 + 50
        var steps = 0
        while length < totalTrack, steps < maxSteps {
            steps += 1
            var next: (GeoPoint, Double)?
            // Lost the shore (start, or past a headland wider than the search): head back to it
            // rather than turning in circles.
            if coast.nearestShore(to: p, within: offset + 2 * step) == nil {
                guard let n = coast.nearestShore(to: p, within: reach + length) else { break }
                heading = p.bearing(to: n.point) - side * 45
            }
            // Most landward heading that keeps W/2 from the shore and doesn't cross it.
            for a in stride(from: 90.0, through: -180.0, by: -7.5) {
                let h = heading + side * a
                let q = p.moved(bearing: h, distance: step)
                if coast.nearestShore(to: q, within: offset) != nil { continue }
                if coast.firstShoreCrossing(from: p, to: q) != nil { continue }
                next = (q, h)
                break
            }
            guard let (q, h) = next else { break }
            heading = h
            length += step
            p = q
            pts.append(q)
            // Back at the start after going round an island.
            if length > 10 * step, q.distance(to: start) < step * 1.5 {
                pts.append(start)
                break
            }
        }
        return simplify(pts, tolerance: max(10, sweep / 8))
    }

    /// Douglas–Peucker simplification (metres), so the track has a manageable number of points.
    static func simplify(_ pts: [GeoPoint], tolerance: Double) -> [GeoPoint] {
        guard pts.count > 2 else { return pts }
        let o = pts[0]
        let xy = pts.map { $0.localXY(from: o) }
        var keep = [Bool](repeating: false, count: pts.count)
        keep[0] = true; keep[pts.count - 1] = true
        var stack = [(0, pts.count - 1)]
        while let (a, b) = stack.popLast() {
            guard b > a + 1 else { continue }
            let ax = xy[a].x, ay = xy[a].y, dx = xy[b].x - ax, dy = xy[b].y - ay
            let len = hypot(dx, dy)
            var worst = -1.0, wi = a
            for i in (a + 1)..<b {
                let ex: Double = xy[i].x - ax, ey: Double = xy[i].y - ay
                let d: Double = len > 0 ? abs(ex * dy - ey * dx) / len : hypot(ex, ey)
                if d > worst { worst = d; wi = i }
            }
            if worst > tolerance { keep[wi] = true; stack.append((a, wi)); stack.append((wi, b)) }
        }
        return pts.indices.filter { keep[$0] }.map { pts[$0] }
    }
}
