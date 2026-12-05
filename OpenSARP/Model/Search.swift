import Foundation

/// A search that has been carried out without finding the search objects. It is kept with the
/// scenario so the Monte Carlo particles can be reweighted (Bayesian update for unsuccessful
/// search, as in SAROPS: Kratzke, Stone & Frost, "Search and Rescue Optimal Planning System").
///
/// The record is a frozen copy of the SRU and of the conditions at the time, so re-planning
/// the SRU for the next search period does not change what was searched.
nonisolated struct CompletedSearch: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    /// The SRU as it was tasked (type, speed, corrections, pattern).
    var sru: SRU
    /// Commence search time (at the CSP).
    var start: Date
    /// The track searched, starting at the CSP, flown at the SRU's search speed.
    var track: [GeoPoint]
    /// On-scene conditions used for the sweep widths.
    var visibilityNM: Double
    var seaStateFeet: Double
    /// Excluded searches are kept but do not change the probabilities.
    var included = true
    var notes: String = ""

    var name: String { sru.name }

    /// Time to run the track at search speed.
    var duration: TimeInterval {
        let v = Units.mps(knots: sru.speedKnots)
        return v > 0 ? PatternEngine.trackLength(track) / v : 0
    }
    var end: Date { start.addingTimeInterval(duration) }

    /// Corrected sweep width (metres) of this SRU for a search object type, in the conditions
    /// recorded with the search.
    func sweep(forTargetType type: Int) -> Double {
        PatternEngine.sweep(sru, targetType: type, visibilityNM: visibilityNM, seaStateFeet: seaStateFeet)
    }
}

nonisolated extension Scenario {
    /// Unsuccessful searches carried out so far (stored as an optional key so that scenario
    /// files written before searches were recorded still open).
    var searches: [CompletedSearch] {
        get { completedSearches ?? [] }
        set { completedSearches = newValue.isEmpty ? nil : newValue }
    }
}

nonisolated extension SRU {
    /// Commence search time of the planned search: the stored time or, by default, the datum
    /// time the patterns are drawn for.
    func plannedStart(in s: Scenario) -> Date { searchStart ?? s.datumTime }
}
