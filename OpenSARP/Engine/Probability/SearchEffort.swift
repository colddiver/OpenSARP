import Foundation

/// Effect of unsuccessful searches on the Monte Carlo particles (SAROPS §2.4): each particle's
/// prior probability is multiplied by the probability that every search so far missed it
/// (Eq. 1 over legs, Eq. 2 over SRUs and searches) and the weights are normalised again
/// (Bayes' rule). Particles in well searched water lose probability; the rest gain.
///
/// Each search object is detected with its own sweep width (a raft is far easier to see than
/// a person in the water), so the same search lowers the raft's probabilities much more.
/// A search counts as far as the SRU has flown it at the time asked: whole legs from the
/// stored per-leg misses, the leg in progress up to the SRU's position.
///
/// Planned searches (visible SRUs with a search start, not yet recorded) are kept too, so
/// the map can show what the grid becomes if they find nothing; they count only when asked.
nonisolated struct SearchEffort: Sendable {
    struct Applied: Sendable {
        var searchID: UUID
        /// A planned search (SRU id), not a recorded one.
        var planned = false
        var track: TimedTrack
        var sweep: Double
        var start: Date
        var end: Date
        /// Probability that legs 0…k all missed each ensemble member.
        var legMiss: [[Double]]
        var miss: [Double] { legMiss.last ?? [] }
    }

    /// Per search object, the searches in order of their start time.
    private(set) var applied: [UUID: [Applied]] = [:]
    private var ensembles: [UUID: MonteCarloEngine.Result] = [:]

    /// - Parameter geometries: tracks of the visible SRUs, for the planned searches.
    static func compute(scenario s: Scenario, ensembles: [UUID: MonteCarloEngine.Result],
                        geometries: [UUID: PatternGeometry] = [:]) -> SearchEffort {
        var out = SearchEffort()
        out.ensembles = ensembles
        struct Run { var id: UUID; var planned: Bool; var track: TimedTrack; var sweep: (Int) -> Double }
        var runs: [Run] = s.searches.filter(\.included).map { c in
            Run(id: c.id, planned: false, track: TimedTrack(track: c.track, start: c.start, speedKnots: c.sru.speedKnots),
                sweep: { c.sweep(forTargetType: $0) })
        }
        for sru in s.srus where sru.visible {
            // Without a start of its own the search starts at the clock, wherever it is.
            guard let start = sru.searchStart, let g = geometries[sru.id], g.track.count >= 2,
                  !s.searches.contains(where: { $0.sru.id == sru.id && abs($0.start.timeIntervalSince(start)) < 60 }) else { continue }
            runs.append(Run(id: sru.id, planned: true, track: TimedTrack(track: g.track, start: start, speedKnots: sru.speedKnots),
                            sweep: { PatternEngine.sweep(sru, targetType: $0, visibilityNM: s.settings.visibilityNM,
                                                         seaStateFeet: s.settings.seaStateFeet) }))
        }
        guard !runs.isEmpty else { return out }
        runs.sort { ($0.track.start ?? .distantPast) < ($1.track.start ?? .distantPast) }
        for t in s.targets where !t.deactivated {
            guard let e = ensembles[t.id], !e.reverse else { continue }
            out.applied[t.id] = runs.compactMap { r in
                guard let a = r.track.start, let b = r.track.end else { return nil }
                let w = r.sweep(t.type)
                return Applied(searchID: r.id, planned: r.planned, track: r.track, sweep: w, start: a, end: b,
                               legMiss: SearchDetection.missByLeg(track: r.track, sweep: w, ensemble: e))
            }
        }
        return out
    }

    /// Probability that the part of the search flown by `time` missed each member; nil before
    /// it starts.
    private func miss(_ a: Applied, target: UUID, at time: Date) -> [Double]? {
        guard time > a.start, !a.legMiss.isEmpty else { return nil }
        guard time < a.end, let k = a.track.leg(at: time) else { return a.miss }
        var m = k > 0 ? a.legMiss[min(k, a.legMiss.count) - 1] : []
        // The leg in progress, from its start to the SRU's position.
        if let e = ensembles[target], let here = a.track.position(at: time), time > a.track.times[k] {
            let piece = TimedTrack(points: [a.track.points[k], here], times: [a.track.times[k], time])
            let p = SearchDetection.missProbabilities(track: piece, sweep: a.sweep, ensemble: e)
            if m.isEmpty { m = p } else { for i in 0..<min(m.count, p.count) { m[i] *= p[i] } }
        }
        return m.isEmpty ? nil : m
    }

    /// Searches under way or finished by `time` for a target.
    func searches(for target: UUID, by time: Date, planned: Bool = false) -> [Applied] {
        (applied[target] ?? []).filter { $0.start < time && (planned || !$0.planned) }
    }

    /// Posterior weights of the first `count` members (those released at `time`), the
    /// cumulative POS of the searches flown by then, and how many searches that was.
    /// - Parameter planned: also count the planned searches, as if they found nothing.
    func posterior(target: UUID, count: Int, at time: Date, planned: Bool = false)
        -> (weights: [Double], cumulativePOS: Double, applied: Int) {
        guard count > 0 else { return ([], 0, 0) }
        var w = [Double](repeating: 1, count: count)
        var n = 0
        for a in searches(for: target, by: time, planned: planned) {
            guard let m = miss(a, target: target, at: time) else { continue }
            n += 1
            for i in 0..<min(count, m.count) { w[i] *= m[i] }
        }
        // Σ prior × P(missed) = probability that the object is still unfound.
        let unfound = w.reduce(0, +) / Double(count)
        guard unfound > 0 else {
            return (Array(repeating: 1 / Double(count), count: count), 1, n)
        }
        let sum = unfound * Double(count)
        return (w.map { $0 / sum }, 1 - unfound, n)
    }

    /// POD of one whole search against a target: the probability that this search alone
    /// would have found it, over the prior (unsearched) particle distribution.
    func pod(of search: UUID, target: UUID) -> Double? {
        guard let a = applied[target]?.first(where: { $0.searchID == search }), !a.miss.isEmpty else { return nil }
        return 1 - a.miss.reduce(0, +) / Double(a.miss.count)
    }
}

/// Probability of success of the planned searches (visible SRUs) against the particles,
/// weighted by the earlier unsuccessful searches (SAROPS Eq. 3: POS = Σ w(p)·POS(p)).
nonisolated struct PlannedPOS: Sendable {
    /// Per search object: all planned SRUs together.
    var perTarget: [UUID: Double] = [:]
    /// Per SRU, per search object.
    var perSRU: [UUID: [UUID: Double]] = [:]
    /// Over the search objects, weighted by their likelihood when the searches start (after
    /// the earlier searches, see `ObjectShares`).
    var overall: Double?
    var shares = ObjectShares()

    static func compute(scenario s: Scenario, ensembles: [UUID: MonteCarloEngine.Result], effort: SearchEffort?,
                        geometries: [UUID: PatternGeometry]) -> PlannedPOS {
        var out = PlannedPOS()
        let srus = s.srus.filter { $0.visible && (geometries[$0.id]?.track.count ?? 0) >= 2 }
        guard !srus.isEmpty else { return out }
        // Probabilities as they stand when the first planned search starts.
        let first = srus.map { $0.plannedStart(in: s) }.min()!
        var cumulative: [UUID: Double] = [:]
        for t in s.targets where !t.deactivated {
            guard let e = ensembles[t.id], !e.reverse,
                  let snap = e.snapshot(at: first) ?? e.snapshots.last else { continue }
            let n = snap.positions.count
            guard n > 0 else { continue }
            let post = effort?.posterior(target: t.id, count: n, at: first)
            let w = post?.weights ?? Array(repeating: 1 / Double(n), count: n)
            cumulative[t.id] = post?.cumulativePOS ?? 0
            var allMiss = [Double](repeating: 1, count: n)
            for sru in srus {
                let track = TimedTrack(track: geometries[sru.id]!.track, start: sru.plannedStart(in: s), speedKnots: sru.speedKnots)
                let sweep = PatternEngine.sweep(sru, targetType: t.type, visibilityNM: s.settings.visibilityNM,
                                                seaStateFeet: s.settings.seaStateFeet)
                let miss = SearchDetection.missProbabilities(track: track, sweep: sweep, ensemble: e)
                var pos = 0.0
                for i in 0..<n {
                    let m = i < miss.count ? miss[i] : 1
                    pos += w[i] * (1 - m)
                    allMiss[i] *= m
                }
                out.perSRU[sru.id, default: [:]][t.id] = pos
            }
            out.perTarget[t.id] = zip(w, allMiss).reduce(0) { $0 + $1.0 * (1 - $1.1) }
        }
        guard !out.perTarget.isEmpty else { return out }
        out.shares = ObjectShares(prior: ObjectShares.priors(s, among: Set(out.perTarget.keys)), cumulativePOS: cumulative)
        out.overall = out.perTarget.reduce(0) { $0 + (out.shares.posterior[$1.key] ?? 0) * $1.value }
        return out
    }
}
