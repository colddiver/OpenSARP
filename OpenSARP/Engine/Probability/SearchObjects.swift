import Foundation

/// The search objects of a scenario as alternative answers to "what is out there": the vessel
/// still afloat, everyone in the raft, people in the water… SAROPS calls this the distribution
/// on object type. Each object has a prior likelihood (Target.likelihood, relative).
///
/// An unsuccessful search shifts likelihood between the objects as well as within each one's
/// particle cloud: an object the search would probably have detected becomes less likely,
/// the others more. Posterior share of object k at time t:
///     π′ₖ = πₖ · (1 − POSₖ) / Σⱼ πⱼ · (1 − POSⱼ),
/// POSₖ the cumulative probability that the searches finished by t would have found object k.
/// The probability map and the overall POS use these shares.
nonisolated struct ObjectShares: Sendable {
    /// Prior shares (sum 1).
    var prior: [UUID: Double] = [:]
    /// Shares after the searches (sum 1).
    var posterior: [UUID: Double] = [:]
    /// Probability that the searches done would have found whatever is out there:
    /// 1 − Σ πₖ (1 − POSₖ).
    var cumulativePOS = 0.0

    init() {}

    init(prior: [UUID: Double], cumulativePOS cum: [UUID: Double]) {
        self.prior = prior
        var unfound = 0.0
        for (id, p) in prior { unfound += p * (1 - (cum[id] ?? 0)) }
        cumulativePOS = 1 - unfound
        for (id, p) in prior {
            posterior[id] = unfound > 0 ? p * (1 - (cum[id] ?? 0)) / unfound : p
        }
    }

    /// Normalised likelihoods of the given search objects.
    static func priors(_ s: Scenario, among ids: Set<UUID>) -> [UUID: Double] {
        let ts = s.targets.filter { ids.contains($0.id) }
        let total = ts.map { max(0, $0.likelihood) }.reduce(0, +)
        var out: [UUID: Double] = [:]
        for t in ts { out[t.id] = total > 0 ? max(0, t.likelihood) / total : 1 / Double(ts.count) }
        return out
    }
}

nonisolated extension Target {
    /// Relative prior likelihood that this is what is out there (1 unless set).
    var likelihood: Double {
        get { scenarioWeight ?? 1 }
        set { scenarioWeight = newValue == 1 ? nil : max(0, newValue) }
    }
}
