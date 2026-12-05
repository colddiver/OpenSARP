import Foundation

/// Lateral range curve: probability of detecting an object passed at lateral range x on a
/// long straight leg.
///
/// SAROPS uses the USCG lateral range curves (Frost 2004, not public). In their place this is
/// Koopman's inverse-cube curve scaled to the CANSARP corrected sweep width W, so its area is W:
/// p(x) = 1 − exp(−W² / (4π x²)). Parallel sweeps at spacing S then give a POD of erf(√π·C/2),
/// C = W/S, within a few per cent of CANSARP's 1 − 1.05·e^(−1.56C) (0.79 vs 0.78 at C = 1).
nonisolated enum LateralRange {
    static func pod(range x: Double, sweep w: Double) -> Double {
        guard w > 0 else { return 0 }
        let x2 = x * x
        guard x2 > 0 else { return 1 }
        return 1 - exp(-w * w / (4 * .pi * x2))
    }
}

/// A search track with the time the SRU passes each point, at constant search speed.
nonisolated struct TimedTrack: Sendable {
    var points: [GeoPoint]
    var times: [Date]

    init(track: [GeoPoint], start: Date, speedKnots: Double) {
        points = track
        let v = max(0.1, Units.mps(knots: speedKnots))
        var t = start
        times = track.indices.map { i in
            if i > 0 { t = t.addingTimeInterval(track[i - 1].distance(to: track[i]) / v) }
            return t
        }
    }

    init(points: [GeoPoint], times: [Date]) {
        self.points = points
        self.times = times
    }

    var start: Date? { times.first }
    var end: Date? { times.last }

    /// Where the SRU is at `time`, nil before the start or after the end.
    func position(at time: Date) -> GeoPoint? {
        guard let s = start, let e = end, time >= s, time <= e else { return nil }
        return truncated(at: time).points.last
    }

    /// Index of the leg being flown at `time` (from 0), nil outside the track.
    func leg(at time: Date) -> Int? {
        guard points.count >= 2, let s = start, let e = end, time >= s, time < e else { return nil }
        return min(points.count - 2, times.lastIndex(where: { $0 <= time }) ?? 0)
    }

    /// The part of the track flown by `time`.
    func truncated(at time: Date) -> TimedTrack {
        var out = self
        guard let last = times.lastIndex(where: { $0 <= time }) else { out.points = []; out.times = []; return out }
        out.points = Array(points[...last]); out.times = Array(times[...last])
        if last + 1 < points.count {
            let span = times[last + 1].timeIntervalSince(times[last])
            let f = span > 0 ? time.timeIntervalSince(times[last]) / span : 0
            let a = points[last].localXY(from: points[last]), b = points[last + 1].localXY(from: points[last])
            out.points.append(GeoPoint.fromLocal(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f, origin: points[last]))
            out.times.append(time)
        }
        return out
    }
}

nonisolated extension MonteCarloEngine.Result {
    /// Every member's position at `time` in the local frame around `origin`, interpolated
    /// between snapshots; nil for members not yet released. Outside the simulated span the
    /// nearest snapshot is used.
    func localPositions(at time: Date, origin: GeoPoint) -> [(x: Double, y: Double)?] {
        var out = [(x: Double, y: Double)?](repeating: nil, count: memberCount)
        guard !snapshots.isEmpty else { return out }
        // Snapshots run in the direction of drift; search them in time order.
        let ascending = (snapshots.first!.time <= snapshots.last!.time)
        func at(_ k: Int) -> MonteCarloEngine.Snapshot { ascending ? snapshots[k] : snapshots[snapshots.count - 1 - k] }
        var lo = 0, hi = snapshots.count - 1
        if time <= at(0).time { hi = 0 } else if time >= at(hi).time { lo = hi } else {
            while hi - lo > 1 {
                let m = (lo + hi) / 2
                if at(m).time <= time { lo = m } else { hi = m }
            }
        }
        let a = at(lo), b = at(hi)
        let span = b.time.timeIntervalSince(a.time)
        let f = span > 0 ? max(0, min(1, time.timeIntervalSince(a.time) / span)) : 0
        for i in 0..<min(memberCount, max(a.positions.count, b.positions.count)) {
            switch (i < a.positions.count, i < b.positions.count) {
            case (true, true):
                let p = a.positions[i].localXY(from: origin), q = b.positions[i].localXY(from: origin)
                out[i] = (p.x + (q.x - p.x) * f, p.y + (q.y - p.y) * f)
            case (true, false): out[i] = a.positions[i].localXY(from: origin)
            case (false, true): out[i] = f > 0.5 ? b.positions[i].localXY(from: origin) : nil
            case (false, false): break
            }
        }
        return out
    }
}

/// Detection of drifting particles by a search (SAROPS §2.4).
nonisolated enum SearchDetection {
    /// Longest piece of a leg over which particle motion is taken as straight, seconds.
    static let pieceSeconds: TimeInterval = 600

    /// Probability that the search misses each member of the ensemble:
    /// Π over legs of (1 − p(dₖ)), dₖ the closest approach of the SRU to the drifting particle
    /// on leg k and p the lateral range curve (SAROPS Eq. 1). Members not yet in the water
    /// during the search are not exposed to it. Reverse drifts are not updated (all 1).
    static func missProbabilities(track: TimedTrack, sweep w: Double, ensemble e: MonteCarloEngine.Result) -> [Double] {
        missByLeg(track: track, sweep: w, ensemble: e).last ?? [Double](repeating: 1, count: e.memberCount)
    }

    /// Miss probabilities after each leg: element k is the probability that legs 0…k all missed
    /// each member, so a search can be applied as far as the SRU has flown.
    static func missByLeg(track: TimedTrack, sweep w: Double, ensemble e: MonteCarloEngine.Result) -> [[Double]] {
        var miss = [Double](repeating: 1, count: e.memberCount)
        var out: [[Double]] = []
        guard !e.reverse, w > 0, track.points.count >= 2, let origin = track.points.first else { return out }
        let s = track.points.map { $0.localXY(from: origin) }
        var cpa = [Double](repeating: .infinity, count: e.memberCount)
        for k in 0..<(s.count - 1) {
            let t0 = track.times[k], t1 = track.times[k + 1]
            let dur = t1.timeIntervalSince(t0)
            let n = max(1, Int((dur / pieceSeconds).rounded(.up)))
            for i in cpa.indices { cpa[i] = .infinity }
            var prev = e.localPositions(at: t0, origin: origin)
            var sPrev = s[k]
            for j in 1...n {
                let f = Double(j) / Double(n)
                let tj = t0.addingTimeInterval(dur * f)
                let cur = e.localPositions(at: tj, origin: origin)
                let ax: Double = s[k].x, ay: Double = s[k].y
                let bx: Double = s[k + 1].x, by: Double = s[k + 1].y
                let sCur: (x: Double, y: Double) = (ax + (bx - ax) * f, ay + (by - ay) * f)
                for i in cpa.indices {
                    guard let p0 = prev[i], let p1 = cur[i] else { continue }
                    // Relative position SRU − particle, linear over the piece; closest approach.
                    let d0x = sPrev.x - p0.x, d0y = sPrev.y - p0.y
                    let ddx = (sCur.x - p1.x) - d0x, ddy = (sCur.y - p1.y) - d0y
                    let dd = ddx * ddx + ddy * ddy
                    let u = dd > 0 ? max(0, min(1, -(d0x * ddx + d0y * ddy) / dd)) : 0
                    let d = hypot(d0x + u * ddx, d0y + u * ddy)
                    if d < cpa[i] { cpa[i] = d }
                }
                prev = cur
                sPrev = sCur
            }
            for i in cpa.indices where cpa[i].isFinite {
                miss[i] *= 1 - LateralRange.pod(range: cpa[i], sweep: w)
            }
            out.append(miss)
        }
        return out
    }
}
