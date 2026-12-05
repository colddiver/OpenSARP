import Foundation

/// One search object's Monte Carlo ensemble at one time, with the probability of each
/// particle after the unsuccessful searches finished by then.
///
/// The particles come from `MonteCarloEngine` (drift only); the weights from `SearchEffort`
/// (Bayesian update). Everything shown or computed from the cloud — grid, centroid, POS —
/// uses the weights, as SAROPS does with its weighted particles.
nonisolated struct EnsembleFrame: Sendable {
    var targetID: UUID
    var time: Date
    /// Released particles; `positions[i]` is ensemble member i.
    var positions: [GeoPoint]
    /// Probability of each particle; sums to 1.
    var weights: [Double]
    var hull: [GeoPoint]
    /// Probability-weighted centre of the cloud.
    var centroid: GeoPoint?
    /// Particles aground at this time.
    var stranded = 0
    /// Unsuccessful searches applied (finished by `time`).
    var searchesApplied = 0
    /// Probability that those searches would have detected the object, had it been where the
    /// particles say (cumulative probability of success, from the prior particle weights).
    var cumulativePOS = 0.0
    /// Planned searches flown by `time` and counted in `weights` as if they found nothing
    /// (preview), and the cumulative POS with them.
    var plannedApplied = 0
    var cumulativePOSWithPlanned = 0.0

    /// The ensemble at `time` (nearest snapshot), weighted by `effort`.
    /// - Parameter planned: weigh in the planned searches flown by `time` too (preview).
    init?(_ result: MonteCarloEngine.Result, at time: Date, effort: SearchEffort?, planned: Bool = false) {
        guard let s = result.snapshot(at: time) else { return nil }
        targetID = result.targetID
        self.time = s.time
        positions = s.positions
        stranded = s.stranded
        // Searches count from their end time against the requested time, not the snapshot's
        // (snapshots are an integration step apart).
        let post = effort?.posterior(target: result.targetID, count: s.positions.count, at: time)
        weights = post?.weights ?? Array(repeating: 1 / Double(s.positions.count), count: s.positions.count)
        searchesApplied = post?.applied ?? 0
        cumulativePOS = post?.cumulativePOS ?? 0
        cumulativePOSWithPlanned = cumulativePOS
        if planned, let effort, effort.searches(for: result.targetID, by: time, planned: true).count > searchesApplied {
            let all = effort.posterior(target: result.targetID, count: s.positions.count, at: time, planned: true)
            weights = all.weights
            plannedApplied = all.applied - searchesApplied
            cumulativePOSWithPlanned = all.cumulativePOS
        }
        hull = ParticleStats.convexHull(s.positions)
        centroid = ParticleStats.centroid(s.positions, weights: weights)
    }
}

nonisolated enum ParticleStats {
    static func centroid(_ pts: [GeoPoint]) -> GeoPoint? {
        guard !pts.isEmpty else { return nil }
        return GeoPoint(lat: pts.map(\.lat).reduce(0, +) / Double(pts.count),
                        lon: pts.map(\.lon).reduce(0, +) / Double(pts.count))
    }

    static func centroid(_ pts: [GeoPoint], weights w: [Double]) -> GeoPoint? {
        guard !pts.isEmpty, w.count == pts.count else { return centroid(pts) }
        let total = w.reduce(0, +)
        guard total > 0 else { return centroid(pts) }
        var lat = 0.0, lon = 0.0
        for (p, wi) in zip(pts, w) { lat += p.lat * wi; lon += p.lon * wi }
        return GeoPoint(lat: lat / total, lon: lon / total)
    }

    /// Monotone-chain convex hull (Breivik & Allen use the hull as the search area outline).
    static func convexHull(_ pts: [GeoPoint]) -> [GeoPoint] {
        guard pts.count > 2, let o = centroid(pts) else { return pts }
        var xy: [(Double, Double, GeoPoint)] = []
        for p in pts {
            let v = p.localXY(from: o)
            xy.append((v.x, v.y, p))
        }
        xy.sort { (a: (Double, Double, GeoPoint), b: (Double, Double, GeoPoint)) -> Bool in
            a.0 == b.0 ? a.1 < b.1 : a.0 < b.0
        }
        func cross(_ a: (Double, Double, GeoPoint), _ b: (Double, Double, GeoPoint), _ c: (Double, Double, GeoPoint)) -> Double {
            (b.0 - a.0) * (c.1 - a.1) - (b.1 - a.1) * (c.0 - a.0)
        }
        var lower: [(Double, Double, GeoPoint)] = [], upper: [(Double, Double, GeoPoint)] = []
        for p in xy {
            while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
            lower.append(p)
        }
        for p in xy.reversed() {
            while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
            upper.append(p)
        }
        return (lower.dropLast() + upper.dropLast()).map(\.2)
    }
}
