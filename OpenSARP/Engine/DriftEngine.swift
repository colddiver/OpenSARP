import Foundation

/// Status of a drift force for the sidebar lights (green / yellow / red in CANSARP).
nonisolated enum ForceAvailability: Sendable {
    case notSelected, unavailable, partial, available
}

nonisolated struct ForceReport: Sendable {
    var subjectiveCurrent: ForceAvailability = .notSelected
    var windCurrent: ForceAvailability = .notSelected
    var leeway: ForceAvailability = .notSelected
}

/// One time-step row of a drift track.
nonisolated struct DriftStep: Sendable {
    var time: Date
    var positions: [GeoPoint]
    /// Accumulated drift distance per particle (metres) — "perror" in CANSARP.
    var driftDistance: [Double]
    /// Accumulated leeway divergence error per particle (metres).
    var leewayError: [Double]
}

nonisolated struct DriftResult: Sendable {
    var targetID: UUID
    /// Time-ordered in the direction of drift (decreasing times for a reverse drift).
    var steps: [DriftStep]
    var particleCount: Int { steps.first?.positions.count ?? 1 }
    var reverse: Bool
    /// Initial position error X (metres).
    var initialError: Double
    /// When each particle reached the shore (nil while it is afloat). A stranded particle stays
    /// where it met the coast and its drift distance stops growing.
    var strandedAt: [Date?] = []

    /// When the datum particle reached the shore.
    var datumStranded: Date? { strandedAt.first ?? nil }

    /// Drift state at any time inside the calculated span, interpolated linearly between
    /// integration steps. Nil before the LKP (or after it, for a reverse drift) and beyond the
    /// calculated span.
    func state(at time: Date) -> DriftStep? {
        guard let first = steps.first, let last = steps.last else { return nil }
        let sign: Double = reverse ? -1 : 1
        let fromStart = time.timeIntervalSince(first.time) * sign
        let toEnd = last.time.timeIntervalSince(time) * sign
        guard fromStart >= -1, toEnd >= -1 else { return nil }
        if fromStart <= 0 { return first }
        if toEnd <= 0 { return last }
        // Binary search for the step pair that brackets `time`.
        var lo = 0, hi = steps.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if steps[mid].time.timeIntervalSince(time) * sign <= 0 { lo = mid } else { hi = mid }
        }
        let a = steps[lo], b = steps[hi]
        let span = b.time.timeIntervalSince(a.time)
        let f = span == 0 ? 0 : time.timeIntervalSince(a.time) / span
        var out = a
        out.time = time
        for i in out.positions.indices {
            out.positions[i] = GeoPoint(lat: a.positions[i].lat + (b.positions[i].lat - a.positions[i].lat) * f,
                                        lon: a.positions[i].lon + (b.positions[i].lon - a.positions[i].lon) * f)
            out.driftDistance[i] = a.driftDistance[i] + (b.driftDistance[i] - a.driftDistance[i]) * f
            out.leewayError[i] = a.leewayError[i] + (b.leewayError[i] - a.leewayError[i]) * f
        }
        return out
    }

    /// Steps up to (and including the interpolated state at) `time`, for drawing the track so far.
    func steps(through time: Date) -> [DriftStep] {
        guard let now = state(at: time) else { return [] }
        let sign: Double = reverse ? -1 : 1
        return steps.filter { now.time.timeIntervalSince($0.time) * sign > 0 } + [now]
    }

    /// Total probable error radius (metres) for particle `i` of a drift state
    /// E = fs · sqrt( (De·k + Le)² + X² + Y² )  — new_repaint.c / sightings.c.
    func errorRadius(particle i: Int, in s: DriftStep, settings: ScenarioSettings, navError: Double) -> Double {
        let e = s.driftDistance[i] * settings.driftErrorFactor + s.leewayError[i]
        let y2 = (i == 0 && particleCount > 1) || particleCount == 1 ? navError * navError : 0
        return settings.safetyFactor * sqrt(e * e + initialError * initialError + y2)
    }

    func errorRadius(particle i: Int, step j: Int, settings: ScenarioSettings, navError: Double) -> Double {
        errorRadius(particle: i, in: steps[j], settings: settings, navError: navError)
    }

    /// Datum (particle 0, the standard method) at a given time.
    func datum(at time: Date) -> GeoPoint? { state(at: time)?.positions.first }

    func datumRadius(at time: Date, settings: ScenarioSettings, navError: Double) -> Double? {
        guard let s = state(at: time) else { return nil }
        return errorRadius(particle: 0, in: s, settings: settings, navError: navError)
    }
}

nonisolated extension Scenario {
    /// Time of the datum: the scenario clock plus the projection (CANSARP "project forward").
    var datumTime: Date { clock.addingTimeInterval(max(0, settings.projectHours) * 3600) }
}

/// Span over which drifts are calculated. The map's time slider moves the scenario clock
/// inside it; the drift is integrated once over the whole span, so scrubbing never
/// re-runs the models. Forward drifts run to the end, reverse drifts back to the start.
nonisolated enum Timeline {
    static func natural(for s: Scenario, extraHours: Double = 0, now: Date = Date()) -> ClosedRange<Date> {
        let times = s.targets.filter { !$0.deactivated }.map(\.time)
        let start = min(times.min() ?? s.clock, s.clock)
        var end = max(times.max() ?? s.clock, s.datumTime)
        // Searches done and planned: the particles must be followed through them.
        for c in s.searches where c.included { end = max(end, c.end) }
        for sru in s.srus where sru.visible {
            end = max(end, sru.plannedStart(in: s).addingTimeInterval(max(0, sru.enduranceHours) * 3600))
        }
        // Live case: run the timeline up to the present (within 10 days of the LKP).
        if now > start && now < start.addingTimeInterval(10 * 86400) {
            let hour = (now.timeIntervalSinceReferenceDate / 3600).rounded(.up) * 3600
            end = max(end, Date(timeIntervalSinceReferenceDate: hour))
        }
        end = max(end.addingTimeInterval(max(0, extraHours) * 3600), start.addingTimeInterval(3600))
        return start...end
    }
}

/// Current sources in CANSARP's order of precedence (calc_posn in calcs.c): a measured
/// current preempts everything; a model current (here the open-data grids, as CANSARP's Grand
/// Banks and IML models) preempts subjective and wind current, since it already includes the
/// wind-driven current; a subjective current preempts the wind current unless it is set to be
/// added to it. Each applies only where it has data (range of influence and time).
nonisolated struct CurrentSources: Sendable {
    let measured: ObservationField, model: ObservationField, subjective: ObservationField

    init(_ observations: [EnvObservation], persist: Bool) {
        measured = ObservationField(observations.filter { !$0.isOpenData && $0.isMeasured }, persist: persist, directionIsFrom: false)
        model = ObservationField(observations.filter(\.isOpenData), persist: persist, directionIsFrom: false)
        subjective = ObservationField(observations.filter { !$0.isOpenData && !$0.isMeasured }, persist: persist, directionIsFrom: false)
    }

    var isEmpty: Bool { measured.isEmpty && model.isEmpty && subjective.isEmpty }

    struct Frame: Sendable {
        let measured: ObservationField.Frame, model: ObservationField.Frame, subjective: ObservationField.Frame

        /// Current at `p` and whether it excludes the wind current (`additive`: subjective
        /// current is added to the wind current).
        func value(at p: GeoPoint, additive: Bool) -> (speed: Double, toward: Double, exclusive: Bool)? {
            if let c = measured.value(at: p) ?? model.value(at: p) { return (c.speed, c.toward, true) }
            if let c = subjective.value(at: p) { return (c.speed, c.toward, !additive) }
            return nil
        }
    }

    func frame(at t: Date) -> Frame {
        Frame(measured: measured.frame(at: t), model: model.frame(at: t), subjective: subjective.frame(at: t))
    }
}

/// A field the map's animated streaks can sample.
nonisolated protocol FlowField: Sendable {
    var isEmpty: Bool { get }
    var typicalSpacing: Double? { get }
    func value(at p: GeoPoint, within limit: Double) -> (speed: Double, toward: Double)?
}

extension ObservationField.Frame: FlowField {}

extension CurrentSources.Frame: FlowField {
    var isEmpty: Bool { measured.isEmpty && model.isEmpty && subjective.isEmpty }
    var typicalSpacing: Double? { model.typicalSpacing ?? subjective.typicalSpacing ?? measured.typicalSpacing }
    /// The current the drift uses, in the same order of precedence; `limit` bounds how far
    /// the model grid is extended (hand-entered stations have their own range).
    func value(at p: GeoPoint, within limit: Double) -> (speed: Double, toward: Double)? {
        if let c = measured.value(at: p) { return c }
        if !model.isEmpty, let c = model.value(at: p, within: limit) { return c }
        return subjective.value(at: p)
    }
}

/// Space/time interpolation of observations (wind or current).
///
/// Hand-entered stations follow CANSARP (calcselect and find_time in wind.c,
/// interpolate_data2 in calcs.c): a station applies within its range of influence (default
/// 100 NM for wind, 10 NM for current) and within its time range (default 3 h) of its record;
/// gaps longer than twice the time range are not bridged. Around a position, the nearest
/// station in each of eight octants within range is weighted by inverse distance squared.
///
/// Departure from CANSARP for open-data model grids: they have no range limit, and only
/// the four nearest grid points (with data at that time) contribute, so a drifting object
/// moves through the changing wind and current field instead of an area average. A held
/// grid value (`persist`) applies beyond the end of the record.
nonisolated struct ObservationField: Sendable {
    private struct Station: Sendable {
        var position: GeoPoint
        var obs: [EnvObservation]   // sorted by time
        /// Point of a model grid (open data) rather than an observation.
        var gridded = false
        /// Range of influence: metres (infinite for grids) and seconds either side.
        var range = Double.infinity
        var reach: TimeInterval = .infinity
    }
    private var stations: [Station]
    private let persist: Bool
    /// Wind is stored FROM direction; current TOWARDS.
    private let directionIsFrom: Bool
    static let neighbours = 4

    var isEmpty: Bool { stations.isEmpty }

    init(_ observations: [EnvObservation], persist: Bool, directionIsFrom: Bool) {
        self.persist = persist
        self.directionIsFrom = directionIsFrom
        var groups: [String: [EnvObservation]] = [:]
        for o in observations where o.isActive {
            groups[o.seriesKey, default: []].append(o)
        }
        let defaultRange = EnvObservation.defaultRangeNM(wind: directionIsFrom)
        stations = groups.values.map { obs in
            let sorted = obs.sorted { $0.time < $1.time }
            let last = sorted.last!
            if last.isOpenData { return Station(position: last.position, obs: sorted, gridded: true) }
            return Station(position: last.position, obs: sorted, gridded: false,
                           range: Units.metres(nm: max(0, last.rangeNM ?? defaultRange)),
                           reach: max(0, last.timeRangeHours ?? EnvObservation.defaultTimeRangeHours) * 3600)
        }
    }

    /// Station vectors at one time, ready for fast spatial lookups (all particles of a
    /// time step share one frame).
    struct Frame: Sendable {
        fileprivate var lat: [Double] = [], lon: [Double] = [], u: [Double] = [], v: [Double] = []
        /// Range of influence per station, metres (infinite for model grid points).
        fileprivate var range: [Double] = []
        /// Model grid points and hand-entered stations.
        private var grid: [Int] = [], hand: [Int] = []
        var isEmpty: Bool { u.isEmpty }

        /// Bucket index for dense model grids: grid points by cell of a regular lat/lon grid.
        private var buckets: [Int: [Int]] = [:]
        private var lat0 = 0.0, lon0 = 0.0, dLat = 0.0, dLon = 0.0, nLat = 0, nLon = 0

        fileprivate mutating func index() {
            grid = u.indices.filter { range[$0].isInfinite }
            hand = u.indices.filter { !range[$0].isInfinite }
            let gl = grid.map { lat[$0] }, gn = grid.map { lon[$0] }
            guard grid.count > 32, let la0 = gl.min(), let la1 = gl.max(), let lo0 = gn.min(), let lo1 = gn.max() else { return }
            let m = max(1, Int((Double(grid.count) / 2).squareRoot()))
            lat0 = la0; lon0 = lo0
            dLat = max(1e-6, (la1 - la0) / Double(m)); dLon = max(1e-6, (lo1 - lo0) / Double(m))
            nLat = m + 1; nLon = m + 1
            for i in grid {
                buckets[key(Int((lat[i] - lat0) / dLat), Int((lon[i] - lon0) / dLon)), default: []].append(i)
            }
        }
        private func key(_ r: Int, _ c: Int) -> Int { r * 100_003 + c }

        /// Indices of candidate stations, nearest first enough to hold the `k` nearest.
        private func candidates(_ p: GeoPoint, kx: Double, ky: Double, k: Int) -> [Int]? {
            guard !buckets.isEmpty else { return nil }
            let r0 = Int(floor((p.lat - lat0) / dLat)), c0 = Int(floor((p.lon - lon0) / dLon))
            let cellM = min(dLat * ky, dLon * kx)
            var out: [Int] = []
            var best: [Double] = []
            let maxRing = max(nLat, nLon) + abs(r0) + abs(c0)
            for ring in 0...maxRing {
                for r in (r0 - ring)...(r0 + ring) {
                    for c in (c0 - ring)...(c0 + ring) where abs(r - r0) == ring || abs(c - c0) == ring {
                        guard let b = buckets[key(r, c)] else { continue }
                        for i in b {
                            out.append(i)
                            best.append(hypot((lon[i] - p.lon) * kx, (lat[i] - p.lat) * ky))
                        }
                    }
                }
                // Anything in a farther ring is at least `ring` cells away.
                if best.count >= k {
                    let kth = best.sorted()[k - 1]
                    if Double(ring) * cellM >= kth { break }
                }
            }
            return out
        }

        /// Typical distance between neighbouring stations (median nearest-neighbour), metres;
        /// nil with fewer than two stations.
        var typicalSpacing: Double? {
            guard u.count >= 2 else { return nil }
            let rad = Double.pi / 180
            var d: [Double] = []
            for i in u.indices {
                let kx = cos(lat[i] * rad) * rad * Units.earthRadius, ky = rad * Units.earthRadius
                var best = Double.infinity
                for j in u.indices where j != i {
                    best = min(best, hypot((lon[j] - lon[i]) * kx, (lat[j] - lat[i]) * ky))
                }
                d.append(best)
            }
            return d.sorted()[d.count / 2]
        }

        /// As `value(at:)`, but nil farther than `limit` metres from the nearest station.
        func value(at p: GeoPoint, within limit: Double) -> (speed: Double, toward: Double)? {
            let rad = Double.pi / 180
            let kx = cos(p.lat * rad) * rad * Units.earthRadius, ky = rad * Units.earthRadius
            var near = Double.infinity
            for i in u.indices {
                near = min(near, hypot((lon[i] - p.lon) * kx, (lat[i] - p.lat) * ky))
            }
            return near <= limit ? value(at: p) : nil
        }

        /// (speed m/s, direction TOWARDS in degrees true) or nil when no data applies.
        func value(at p: GeoPoint) -> (speed: Double, toward: Double)? {
            guard !u.isEmpty else { return nil }
            let rad = Double.pi / 180
            let kx = cos(p.lat * rad) * rad * Units.earthRadius, ky = rad * Units.earthRadius
            // Model grid: keep the nearest points (squared distance, index), sorted ascending.
            var near: [(Double, Int)] = []
            near.reserveCapacity(ObservationField.neighbours + 1)
            for i in candidates(p, kx: kx, ky: ky, k: ObservationField.neighbours) ?? grid {
                let dx = (lon[i] - p.lon) * kx, dy = (lat[i] - p.lat) * ky
                let d2 = dx * dx + dy * dy
                if near.count == ObservationField.neighbours, d2 >= near[near.count - 1].0 { continue }
                var k = near.count
                while k > 0 && near[k - 1].0 > d2 { k -= 1 }
                near.insert((d2, i), at: k)
                if near.count > ObservationField.neighbours { near.removeLast() }
            }
            // Hand-entered stations (calcselect): within their range, the nearest in each octant.
            var octant = [(Double, Int)?](repeating: nil, count: 8)
            for i in hand {
                let dx = (lon[i] - p.lon) * kx, dy = (lat[i] - p.lat) * ky
                let d2 = dx * dx + dy * dy
                guard d2 <= range[i] * range[i] else { continue }
                var k = dy < 0 ? 4 : 0
                if dx < 0 { k += 2 }
                if dy * dy < dx * dx { k += 1 }
                if octant[k] == nil || d2 <= octant[k]!.0 { octant[k] = (d2, i) }
            }
            near += octant.compactMap { $0 }
            guard !near.isEmpty else { return nil }
            if let (d2, i) = near.min(by: { $0.0 < $1.0 }), d2 < 1 { return (hypot(u[i], v[i]), ObservationField.direction(u[i], v[i])) }
            var sumW = 0.0, sumU = 0.0, sumV = 0.0, sumS = 0.0
            for (d2, i) in near {
                let w = 1 / d2
                sumW += w; sumU += w * u[i]; sumV += w * v[i]; sumS += w * hypot(u[i], v[i])
            }
            return (sumS / sumW, ObservationField.direction(sumU, sumV))
        }
    }

    func frame(at t: Date) -> Frame {
        var f = Frame()
        var values: [(Station, Double, Double, Bool)] = []
        var griddedLive = false
        for st in stations {
            guard let (u, v, held) = stationVector(st, at: t) else { continue }
            values.append((st, u, v, held))
            if st.gridded && !held { griddedLive = true }
        }
        for (st, u, v, held) in values {
            // A model grid that has ended (one source taking over from another) is not held
            // over the one that has data now.
            if st.gridded && held && griddedLive { continue }
            f.lat.append(st.position.lat); f.lon.append(st.position.lon)
            f.u.append(u); f.v.append(v); f.range.append(st.range)
        }
        f.index()
        return f
    }

    /// Returns (speed m/s, direction TOWARDS in degrees true) or nil when no data applies.
    func value(at p: GeoPoint, time t: Date) -> (speed: Double, toward: Double)? {
        frame(at: t).value(at: p)
    }

    fileprivate static func direction(_ u: Double, _ v: Double) -> Double {
        var d = atan2(u, v) * 180 / .pi
        if d < 0 { d += 360 }
        return d
    }

    /// Station vector (east, north) in m/s, flow-towards convention, and whether it is a
    /// value held beyond the station's record.
    private func stationVector(_ st: Station, at t: Date) -> (Double, Double, Bool)? {
        func vec(_ o: EnvObservation) -> (Double, Double) {
            let toward = directionIsFrom ? o.directionDeg + 180 : o.directionDeg
            let s = Units.mps(knots: o.speedKnots)
            let r = toward * .pi / 180
            return (s * sin(r), s * cos(r))
        }
        guard let first = st.obs.first, let last = st.obs.last else { return nil }
        func live(_ v: (Double, Double)) -> (Double, Double, Bool) { (v.0, v.1, false) }
        func held(_ v: (Double, Double)) -> (Double, Double, Bool) { (v.0, v.1, true) }
        if !st.gridded {
            // find_time: the nearest end of the record within the time range; a gap is
            // interpolated only when both sides are within range. `persist` holds the last
            // value beyond the end of the record.
            let r = st.reach
            if t < first.time {
                // Holding applies beyond the end of the record, not before its start.
                return first.time.timeIntervalSince(t) <= r ? live(vec(first)) : nil
            }
            if t >= last.time {
                if t == last.time || t.timeIntervalSince(last.time) <= r { return live(vec(last)) }
                return persist ? held(vec(last)) : nil
            }
            var lo = 0, hi = st.obs.count - 1
            while hi - lo > 1 {
                let mid = (lo + hi) / 2
                if st.obs[mid].time > t { hi = mid } else { lo = mid }
            }
            let a = st.obs[lo], b = st.obs[hi]
            let nearA = t.timeIntervalSince(a.time) <= r, nearB = b.time.timeIntervalSince(t) <= r
            if nearA && nearB {
                let f = t.timeIntervalSince(a.time) / b.time.timeIntervalSince(a.time)
                let va = vec(a), vb = vec(b)
                return live((va.0 + (vb.0 - va.0) * f, va.1 + (vb.1 - va.1) * f))
            }
            if nearA { return live(vec(a)) }
            if nearB { return live(vec(b)) }
            return nil
        }
        if st.obs.count == 1 || t <= first.time {
            if t < first.time {
                // Before the record starts: no data (CANSARP's ENDUR condition).
                return st.obs.count == 1 && persist ? held(vec(first)) : nil
            }
            // A single observation applies from its time on (as before); t == first is live.
            return t == first.time ? live(vec(first)) : held(vec(first))
        }
        if t >= last.time { return t == last.time ? live(vec(last)) : (persist ? held(vec(last)) : nil) }
        // Binary search for the first observation after t.
        var lo = 0, hi = st.obs.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if st.obs[mid].time > t { hi = mid } else { lo = mid }
        }
        let a = st.obs[lo], b = st.obs[hi]
        let f = t.timeIntervalSince(a.time) / b.time.timeIntervalSince(a.time)
        let va = vec(a), vb = vec(b)
        return (va.0 + (vb.0 - va.0) * f, va.1 + (vb.1 - va.1) * f, false)
    }
}

nonisolated enum DriftEngine {
    /// Number of particles used when leeway divergence is modelled (calcs.c: multip = 12).
    static let leewayParticles = 12

    struct Output: Sendable {
        var results: [UUID: DriftResult]
        var forces: ForceReport
        var warnings: [String]
    }

    /// - Parameter coast: shoreline to strand particles on (nil: drift over land).
    static func run(_ scenario: Scenario, timeline: ClosedRange<Date>? = nil, coast: Coastline? = nil) -> Output {
        let s = scenario.settings
        let range = timeline ?? Timeline.natural(for: scenario)
        let wind = ObservationField(scenario.winds, persist: s.persistObservations, directionIsFrom: true)
        let curr = CurrentSources(scenario.currents, persist: s.persistObservations)
        var tally = Tally()
        var results: [UUID: DriftResult] = [:]
        var warnings: [String] = []
        for target in scenario.targets where !target.deactivated {
            let stop = target.reverseDrift ? range.lowerBound : range.upperBound
            let span = target.reverseDrift ? target.time.timeIntervalSince(stop) : stop.timeIntervalSince(target.time)
            if span > 180 * 86400 {
                warnings.append("\(target.displayName): drift longer than 180 days was not calculated.")
                continue
            }
            if span > 10 * 86400 {
                warnings.append("\(target.displayName): drift is longer than 10 days.")
            }
            let r = drift(target, until: stop, settings: s, wind: wind, current: curr, coast: coast, tally: &tally)
            results[target.id] = r
            if let t = r.datumStranded {
                warnings.append(t == target.time
                    ? "\(target.displayName): the LKP is on land, so it does not drift."
                    : "\(target.displayName): the datum reaches the shore at \(t.zulu).")
            }
        }

        var report = ForceReport()
        report.subjectiveCurrent = s.useSubjectiveCurrent ? tally.status(\.curr) : .notSelected
        report.windCurrent = s.useWindCurrent ? tally.status(\.windCurr) : .notSelected
        report.leeway = s.useLeeway ? tally.status(\.lee) : .notSelected
        return Output(results: results, forces: report, warnings: warnings)
    }

    struct Tally {
        struct Count { var used = 0; var missing = 0 }
        var curr = Count(), windCurr = Count(), lee = Count()
        func status(_ kp: KeyPath<Tally, Count>) -> ForceAvailability {
            let c = self[keyPath: kp]
            if c.used == 0 && c.missing == 0 { return .notSelected }
            if c.used == 0 { return .unavailable }
            return c.missing == 0 ? .available : .partial
        }
    }

    private struct Velocity { var u = 0.0, v = 0.0, verror = 0.0 }

    static func drift(_ target: Target, until stop: Date, settings s: ScenarioSettings,
                      wind: ObservationField, current: CurrentSources, coast: Coastline? = nil,
                      tally: inout Tally) -> DriftResult {
        let useLee = s.useLeeway && target.useLeeway
        let np = useLee ? leewayParticles : 1
        let x0 = Units.metres(nm: target.initialErrorNM)
        var steps = [DriftStep(time: target.time,
                               positions: Array(repeating: target.position, count: np),
                               driftDistance: Array(repeating: 0, count: np),
                               leewayError: Array(repeating: 0, count: np))]
        let reverse = target.reverseDrift
        var stranded = [Date?](repeating: nil, count: np)
        if let coast, coast.isLand(target.position) { stranded = Array(repeating: target.time, count: np) }
        var timeLeft = reverse ? target.time.timeIntervalSince(stop) : stop.timeIntervalSince(target.time)
        guard timeLeft > 0 else {
            return DriftResult(targetID: target.id, steps: steps, reverse: reverse, initialError: x0, strandedAt: stranded)
        }
        let nominal = max(60, s.stepMinutes * 60)
        let lee = target.leeway
        let leeFactor = lee.percentOfWind / 100
        let leeL = lee.divergenceLeft * .pi / 180
        let leeR = lee.divergenceRight * .pi / 180
        let leePlus = Units.mps(knots: lee.plusKnots)
        let fiveKnots = Units.mps(knots: 5)

        /// calc_subj + calc_wind for all particles at time t.
        func velocities(_ pts: [GeoPoint], at t: Date, record: Bool) -> [Velocity] {
            var out = [Velocity](repeating: Velocity(), count: np)
            let currentNow = current.frame(at: t)
            let windNow = wind.frame(at: t)
            let ekmanFrames = s.useWindCurrent && s.useEkman ? Ekman.frames(wind, at: t) : []
            let k = np / 2
            for ip in 0..<np {
                var exclusive = false
                if s.useSubjectiveCurrent && !current.isEmpty {
                    if let c = currentNow.value(at: pts[ip], additive: s.addWindCurrentToSubjective) {
                        let r = c.toward * .pi / 180
                        out[ip].u += c.speed * sin(r)
                        out[ip].v += c.speed * cos(r)
                        exclusive = c.exclusive
                        if record && ip == 0 { tally.curr.used += 1 }
                    } else if record && ip == 0 { tally.curr.missing += 1 }
                } else if s.useSubjectiveCurrent && record && ip == 0 { tally.curr.missing += 1 }

                let needWind = useLee || s.useWindCurrent
                guard needWind else { continue }
                guard let w = windNow.value(at: pts[ip]) else {
                    if record && ip == 0 {
                        if useLee { tally.lee.missing += 1 }
                        if s.useWindCurrent { tally.windCurr.missing += 1 }
                    }
                    continue
                }
                let spd = w.speed
                // Downwind direction as a CCW angle from east (CANSARP convention).
                let dir = (90 - w.toward) * .pi / 180
                if useLee {
                    if record && ip == 0 { tally.lee.used += 1 }
                    var speed = spd * leeFactor
                    if spd > fiveKnots { speed += leePlus }
                    let j = ip % np
                    if j == 0 {
                        // Standard (US) method: mean of left/right divergence + divergence error.
                        let pu = speed * cos(dir + leeL), pv = speed * sin(dir + leeL)
                        let mu = speed * cos(dir - leeR), mv = speed * sin(dir - leeR)
                        out[ip].u += 0.5 * (pu + mu)
                        out[ip].v += 0.5 * (pv + mv)
                        out[ip].verror += 0.5 * hypot(pu - mu, pv - mv)
                    } else {
                        // "Sausage" method: particles spread evenly across the divergence.
                        var frac = (leeL + leeR) * 0.5
                        let centre = dir + leeL - frac
                        frac *= Double(j - k) / Double(k - 1)
                        out[ip].u += speed * cos(centre + frac)
                        out[ip].v += speed * sin(centre + frac)
                    }
                }
                if s.useWindCurrent {
                    if record && ip == 0 { tally.windCurr.used += 1 }
                    if exclusive { continue }
                    // CANSARP: 3% of wind speed, deflected 20° to the right (wind_param).
                    // Departure: deflected to the left south of the equator (Coriolis); CANSARP
                    // only served the Northern Hemisphere.
                    if s.useEkman {
                        // calc_wind(): USE_EKMAN replaces the factor and deflection.
                        let e = Ekman.current(at: pts[ip], frames: ekmanFrames)
                        out[ip].u += e.u
                        out[ip].v += e.v
                        continue
                    }
                    let speed = spd * s.windCurrentFactor
                    let a = dir - (pts[ip].lat < 0 ? -1 : 1) * s.windCurrentDeflection * .pi / 180
                    out[ip].u += speed * cos(a)
                    out[ip].v += speed * sin(a)
                }
            }
            return out
        }

        var t = target.time
        var cur = steps[0]
        while timeLeft > 0 {
            let dtAbs = min(nominal, timeLeft)
            let h = reverse ? -dtAbs : dtAbs
            let v0 = velocities(cur.positions, at: t, record: true)
            let mid = (0..<np).map { cur.positions[$0].displaced(east: h * v0[$0].u, north: h * v0[$0].v) }
            let t1 = t.addingTimeInterval(h)
            let v1 = velocities(mid, at: t1, record: false)
            var next = cur
            next.time = t1
            for i in 0..<np where stranded[i] == nil {
                let u = h * 0.5 * (v0[i].u + v1[i].u)
                let v = h * 0.5 * (v0[i].v + v1[i].v)
                var f = 1.0
                let end = cur.positions[i].displaced(east: u, north: v)
                if let coast, let hit = coast.firstShoreCrossing(from: cur.positions[i], to: end) {
                    // Aground: stop just short of the shoreline (about 1 % of the step).
                    f = max(0, hit - 0.01)
                    stranded[i] = t.addingTimeInterval(h * hit)
                }
                next.positions[i] = f == 1 ? end : cur.positions[i].displaced(east: f * u, north: f * v)
                next.driftDistance[i] = cur.driftDistance[i] + f * hypot(u, v)
                next.leewayError[i] = cur.leewayError[i] + f * 0.5 * dtAbs * (v0[i].verror + v1[i].verror)
            }
            steps.append(next)
            cur = next
            t = t1
            timeLeft -= dtAbs
        }
        return DriftResult(targetID: target.id, steps: steps, reverse: reverse, initialError: x0, strandedAt: stranded)
    }
}
