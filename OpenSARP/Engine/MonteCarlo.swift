import Foundation

/// Monte Carlo (ensemble) drift model after Breivik & Allen (2008),
/// "An operational search and rescue model for the Norwegian Sea and the North Sea",
/// J. Marine Systems 69, 99–113 (arXiv:1111.1102).
///
/// - Seeding: circular normal distribution, σ = r/2, with r the initial position error;
///   optional continuous release over a time window (t0…t1).
/// - Leeway: downwind and crosswind components from the Allen (2005) taxonomy (see
///   LeewayTaxonomy, taken from MET Norway's OpenDrift), with a per-member perturbation fixed
///   for the whole run, aₙ = a + εₙ/20, bₙ = b + εₙ/2, εₙ = N(0,1)·Syx (Eqs. 6–7). Half the members
///   drift right of downwind (CWL+), half left (CWL−); jibing at a fixed hourly probability
///   follows OpenDrift's leeway.py.
/// - Wind: Markov-0 perturbation drawn every time step, u′ ~ N(0, σ_W) per component (σ_W = 2.6 m/s, Eq. 8),
///   applied before computing leeway and wind current (Eq. 9).
/// - Current: optional Markov-0 perturbation, N(0, σ_C) per component.
/// - Integration: second-order Runge–Kutta (Heun), as in the deterministic CANSARP model.
///
/// This file only moves the particles. What they mean — weights after unsuccessful searches,
/// the probability grid, POS, hull and centroid — is in `Engine/Probability/`.
nonisolated enum MonteCarloEngine {

    struct Member: Sendable {
        var position: GeoPoint
        var released: Bool
        /// Aground on the shore: stays where it met the coast.
        var stranded = false
    }

    struct Snapshot: Sendable {
        var time: Date
        /// Released members only. Members are released in index order (the release times
        /// increase with the index), so `positions[i]` is always member i.
        var positions: [GeoPoint]
        /// How many of them are aground.
        var stranded = 0
    }

    struct Result: Sendable {
        var targetID: UUID
        /// Ensemble state through the timeline (every integration step, thinned for long
        /// drifts), ordered in the direction of drift.
        var snapshots: [Snapshot]
        /// Members in the ensemble (released or not).
        var memberCount: Int
        var reverse: Bool

        /// Snapshot nearest to `time`, or nil outside the simulated span / before any release.
        func snapshot(at time: Date) -> Snapshot? {
            guard let first = snapshots.first, let last = snapshots.last else { return nil }
            let lo = min(first.time, last.time), hi = max(first.time, last.time)
            guard time >= lo.addingTimeInterval(-1), time <= hi.addingTimeInterval(1) else { return nil }
            let s = snapshots.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
            return s?.positions.isEmpty == false ? s : nil
        }

    }

    /// - Parameters:
    ///   - coast: shoreline to strand members on (nil: drift over land).
    ///   - progress: fraction done (0…1) over all targets, reported in steps of about 1 %.
    /// Stops early when the calling task is cancelled; the partial result is then meaningless.
    static func run(_ scenario: Scenario, timeline: ClosedRange<Date>? = nil, coast: Coastline? = nil,
                    progress: ((Double) -> Void)? = nil) -> [UUID: Result] {
        var out: [UUID: Result] = [:]
        let s = scenario.settings
        let wind = ObservationField(scenario.winds, persist: s.persistObservations, directionIsFrom: true)
        let curr = CurrentSources(scenario.currents, persist: s.persistObservations)
        let range = timeline ?? Timeline.natural(for: scenario)
        let targets = scenario.targets.filter { !$0.deactivated }
        var reported = -1.0
        for (k, t) in targets.enumerated() {
            let stop = t.reverseDrift ? range.lowerBound : range.upperBound
            out[t.id] = simulate(t, until: stop, settings: s, wind: wind, current: curr, coast: coast) { f in
                let p = (Double(k) + f) / Double(targets.count)
                if p - reported >= 0.01 { reported = p; progress?(p) }
            }
            if Task.isCancelled { break }
        }
        return out
    }

    static func simulate(_ target: Target, until stop: Date, settings s: ScenarioSettings,
                         wind: ObservationField, current: CurrentSources, coast: Coastline? = nil,
                         progress: ((Double) -> Void)? = nil) -> Result {
        let mc = s.monteCarlo
        var rng = SplitMix64(seed: seed(for: target.id, salt: UInt64(mc.seed)))
        let n = max(10, mc.particles)
        let reverse = target.reverseDrift
        let dirSign: Double = reverse ? -1 : 1
        let window = max(0, mc.releaseWindowHours) * 3600
        let r = Units.metres(nm: target.initialErrorNM)
        let sigma = r / 2
        let sigmaEnd = target.releaseEndErrorNM.map { Units.metres(nm: $0) / 2 } ?? sigma
        let area = (target.seedArea?.count ?? 0) >= 3 ? AreaSampler(target.seedArea!) : nil

        // Per-member leeway coefficients, fixed for the run (OpenDrift leeway.py seeding):
        // DWL = (a + ε/20)·W + b + ε/2, ε = N(0,1)·Syx (cm/s), redrawn if the slope would go negative.
        // Even members drift right of downwind (CWL+ coefficients), odd members left (CWL−).
        let useLee = s.useLeeway && target.useLeeway
        let lc = target.leewayClass
        var dwSlope = [Double](), dwOffset = [Double](), cwSlope = [Double](), cwOffset = [Double]()
        var releaseTimes = [Date]()
        var members = [Member]()
        let end = target.releaseEnd ?? target.position
        for i in 0..<n {
            var eps = rng.normal() * lc.dwStd
            var tries = 0
            while lc.dwSlope + eps / 20 < 0 && tries < 100 { eps = rng.normal() * lc.dwStd; tries += 1 }
            dwSlope.append(lc.dwSlope + eps / 20)
            dwOffset.append(lc.dwOffset + eps / 2)
            let right = i % 2 == 0
            let ceps = rng.normal() * (right ? lc.cwRightStd : lc.cwLeftStd)
            cwSlope.append((right ? lc.cwRightSlope : lc.cwLeftSlope) + ceps / 20)
            cwOffset.append((right ? lc.cwRightOffset : lc.cwLeftOffset) + ceps / 2)
            // Continuous release between t0 and t1, position interpolated from start to end.
            let f = n > 1 ? Double(i) / Double(n - 1) : 0
            releaseTimes.append(target.time.addingTimeInterval(dirSign * f * window))
            let centre = GeoPoint(lat: target.position.lat + (end.lat - target.position.lat) * f,
                                  lon: target.position.lon + (end.lon - target.position.lon) * f)
            // Voyage: the spread grows from σ at the LKP to σ_end at the end of the line.
            let sd = target.releaseEnd == nil ? sigma : sigma + (sigmaEnd - sigma) * f
            func draw() -> GeoPoint {
                if let area { return area.sample(&rng) }
                return centre.displaced(east: rng.normal() * sd, north: rng.normal() * sd)
            }
            var p = draw()
            // Seed at sea (OpenDrift's ocean_only): redraw members that land ashore. If the LKP
            // itself is on land, they stay there, aground.
            var ashore = coast?.isLand(p) ?? false
            var redraws = 0
            while ashore && redraws < 20 {
                p = draw()
                ashore = coast!.isLand(p); redraws += 1
            }
            if ashore { p = centre; ashore = coast!.isLand(p) }
            members.append(Member(position: p, released: window == 0, stranded: ashore))
        }

        // Capsizing (OpenDrift Leeway): forward drifts only; irreversible.
        let capsizeOn = (mc.capsizing ?? false) && !reverse && useLee
        let capsizeThreshold = mc.capsizeWindThreshold ?? 30, capsizeSigma = 5.0, capsizedLeeway = 0.4
        var capsized = [Bool](repeating: false, count: n)
        let windSigma = mc.windSigma
        let currSigma = mc.currentSigma
        let p = min(0.999, max(0, mc.jibePercentPerHour / 100))
        let jibeRate = -log(1 - p) / 3600

        func velocity(_ i: Int, _ p: GeoPoint, _ current: CurrentSources.Frame, _ wind: ObservationField.Frame,
                      _ ekman: [ObservationField.Frame],
                      _ noise: (wu: Double, wv: Double, cu: Double, cv: Double)) -> (Double, Double) {
            var u = 0.0, v = 0.0
            var exclusive = false
            if s.useSubjectiveCurrent, let c = current.value(at: p, additive: s.addWindCurrentToSubjective) {
                let rr = c.toward * .pi / 180
                u += c.speed * sin(rr) + noise.cu
                v += c.speed * cos(rr) + noise.cv
                exclusive = c.exclusive
            }
            guard useLee || s.useWindCurrent, let w = wind.value(at: p) else { return (u, v) }
            let tr = w.toward * .pi / 180
            let wu = w.speed * sin(tr) + noise.wu
            let wv = w.speed * cos(tr) + noise.wv
            let ws = hypot(wu, wv)
            let downwind = atan2(wv, wu)   // CCW from east
            if useLee && ws > 0 {
                // Slopes in %, offsets in cm/s → m/s.
                let k = capsized[i] ? capsizedLeeway : 1
                let dwl = (dwSlope[i] * ws + dwOffset[i]) * 0.01 * k
                let cwl = (cwSlope[i] * ws + cwOffset[i]) * 0.01 * k
                let du = wu / ws, dv = wv / ws        // downwind unit vector
                let ru = dv, rv = -du                 // right of downwind
                u += dwl * du + cwl * ru
                v += dwl * dv + cwl * rv
            }
            if s.useWindCurrent && !exclusive && s.useEkman {
                // Ekman drift from the unperturbed wind history (the wind perturbation is per step).
                let e = Ekman.current(at: p, frames: ekman)
                u += e.u
                v += e.v
            } else if s.useWindCurrent && !exclusive {
                let speed = ws * s.windCurrentFactor
                // To the right of downwind, to the left south of the equator (as DriftEngine).
                let ang = downwind - (p.lat < 0 ? -1 : 1) * s.windCurrentDeflection * .pi / 180
                u += speed * cos(ang)
                v += speed * sin(ang)
            }
            return (u, v)
        }

        var snapshots: [Snapshot] = []
        var t = target.time
        var timeLeft = reverse ? target.time.timeIntervalSince(stop) : stop.timeIntervalSince(target.time)
        let nominal = max(60, s.stepMinutes * 60)
        // Snapshot every step so the time slider shows the cloud at any time; thin to about
        // 600 snapshots for long drifts to bound memory.
        let totalSteps = Int((max(0, timeLeft) / nominal).rounded(.up))
        let snapEvery = max(1, Int((Double(totalSteps) / 600).rounded(.up)))
        var stepCount = 0
        func snap() {
            let out = members.filter(\.released)
            snapshots.append(Snapshot(time: t, positions: out.map(\.position), stranded: out.count { $0.stranded }))
        }
        while timeLeft > 0 {
            if Task.isCancelled { break }
            progress?(Double(stepCount) / Double(max(1, totalSteps)))
            if stepCount % snapEvery == 0 { snap() }
            stepCount += 1
            let dt = min(nominal, timeLeft)
            let h = dirSign * dt
            let t1 = t.addingTimeInterval(h)
            // All members share the field at t and t1.
            let c0 = current.frame(at: t), w0 = wind.frame(at: t)
            let c1 = current.frame(at: t1), w1 = wind.frame(at: t1)
            let useEk = s.useWindCurrent && s.useEkman
            let e0 = useEk ? Ekman.frames(wind, at: t) : [], e1 = useEk ? Ekman.frames(wind, at: t1) : []
            for i in 0..<n {
                if !members[i].released {
                    if reverse ? releaseTimes[i] >= t1 : releaseTimes[i] <= t1 { members[i].released = true } else { continue }
                }
                if members[i].stranded { continue }
                // Markov-0: one perturbation per member per time step.
                let noise = (rng.normal() * windSigma, rng.normal() * windSigma, rng.normal() * currSigma, rng.normal() * currSigma)
                let p0 = members[i].position
                let v0 = velocity(i, p0, c0, w0, e0, noise)
                let mid = p0.displaced(east: h * v0.0, north: h * v0.1)
                let v1 = velocity(i, mid, c1, w1, e1, noise)
                let du = h * 0.5 * (v0.0 + v1.0), dv = h * 0.5 * (v0.1 + v1.1)
                let p1 = p0.displaced(east: du, north: dv)
                if let coast, let hit = coast.firstShoreCrossing(from: p0, to: p1) {
                    // Aground (OpenDrift's "stranding"): stop just short of the shoreline.
                    let f = max(0, hit - 0.01)
                    members[i].position = p0.displaced(east: f * du, north: f * dv)
                    members[i].stranded = true
                    continue
                }
                members[i].position = p1
                if capsizeOn, !capsized[i], let w = w0.value(at: p0) {
                    let ws = hypot(w.speed * sin(w.toward * .pi / 180) + noise.0, w.speed * cos(w.toward * .pi / 180) + noise.1)
                    let perHour = 0.5 + 0.5 * tanh((ws - capsizeThreshold) / capsizeSigma)
                    if rng.uniform() < perHour * dt / 3600 { capsized[i] = true }
                }
                // Jibing as in OpenDrift: crosswind slope changes sign.
                if jibeRate > 0, rng.uniform() < 1 - exp(-jibeRate * dt) { cwSlope[i] = -cwSlope[i] }
            }
            t = t1
            timeLeft -= dt
        }
        snap()
        return Result(targetID: target.id, snapshots: snapshots, memberCount: n, reverse: reverse)
    }

    // MARK: - Random numbers

    /// Uniform positions inside a polygon (area scenario), by rejection from its bounding box
    /// in a local plane.
    struct AreaSampler {
        let origin: GeoPoint
        let poly: [(Double, Double)]
        let minX, maxX, minY, maxY: Double

        init(_ pts: [GeoPoint]) {
            origin = ParticleStats.centroid(pts)!
            poly = pts.map { let v = $0.localXY(from: ParticleStats.centroid(pts)!); return (v.x, v.y) }
            minX = poly.map(\.0).min()!; maxX = poly.map(\.0).max()!
            minY = poly.map(\.1).min()!; maxY = poly.map(\.1).max()!
        }

        func sample(_ rng: inout SplitMix64) -> GeoPoint {
            for _ in 0..<10_000 {
                let x = minX + (maxX - minX) * rng.uniform(), y = minY + (maxY - minY) * rng.uniform()
                if PODCalculator.pointInPolygon(x, y, poly) { return GeoPoint.fromLocal(x: x, y: y, origin: origin) }
            }
            return origin
        }
    }

    private static func seed(for id: UUID, salt: UInt64) -> UInt64 {
        let u = id.uuid
        let bytes = [u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7, u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15]
        return bytes.reduce(salt &* 0x9E37_79B9_7F4A_7C15) { ($0 &* 31) &+ UInt64($1) }
    }
}

/// Deterministic, seedable generator so the ensemble does not change on every redraw.
nonisolated struct SplitMix64 {
    private var state: UInt64
    private var spare: Double?
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// Uniform in [0, 1).
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    /// Standard normal (Box–Muller).
    mutating func normal() -> Double {
        if let s = spare { spare = nil; return s }
        var u1 = uniform()
        while u1 <= .ulpOfOne { u1 = uniform() }
        let u2 = uniform()
        let r = (-2 * log(u1)).squareRoot()
        spare = r * sin(2 * .pi * u2)
        return r * cos(2 * .pi * u2)
    }
}
