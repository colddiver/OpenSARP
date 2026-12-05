import Foundation

/// Wind-driven surface current from the recent wind history: CANSARP 5's `ekman_drift()`
/// (calc_ekman.c), after Madsen (1977), "A Realistic Model of the Wind-Induced Ekman Boundary
/// Layer", J. Phys. Oceanogr. 7(2), 248–255, Eq. 21. The alternative to the fixed factor and
/// deflection (wind_param) when "Ekman drift" is chosen.
///
/// Check from the C source: a steady 10 m/s wind toward north gives u = 0.070, v = 0.257 m/s.
nonisolated enum Ekman {
    /// Hours of wind history (EKMAN_DRIFT_LIMIT).
    static let historyHours = 19
    private static let rcd = 1.8e-6      // density of air × drag coefficient (1.2e-3 × 1.5e-3)
    private static let eps = 0.005       // convergence
    private static let kappa = 0.4       // von Kármán constant
    private static let z = 1.0           // depth, metres

    /// Current (east, north; m/s) at the present time from the winds `history[k]`, k hours
    /// earlier (toward-east and toward-north components, m/s; nil where there is no wind).
    /// - Parameter south: south of the equator. CANSARP fixes f = 1e-4 s⁻¹ (Northern
    ///   Hemisphere); the sign is reversed in the south so the current turns left (departure).
    static func current(history: [(u: Double, v: Double)?], south: Bool) -> (u: Double, v: Double) {
        let f = south ? -1e-4 : 1e-4
        var wr = 0.0, wi = 0.0
        var tsum = 0.0
        let dtMain = 3600.0
        for k in 0..<min(history.count, historyHours + 1) {
            guard let w = history[k] else { continue }
            let uw = w.u, vw = w.v
            let spd = hypot(uw, vw)
            let tbase = Double(k) * dtMain
            let dt = k == 0 ? 0.5 * dtMain : dtMain
            // stress = RCD·|W|·W; u* = √RCD·W (+ 1e-4 to avoid zero).
            let sr = rcd * spd * uw, si = rcd * spd * vw
            let usr = rcd.squareRoot() * uw + 0.0001, usi = rcd.squareRoot() * vw
            let ustar = hypot(usr, usi)
            let tau = tbase + 0.5 * dt
            let arg1 = k == 0 ? 1.0 : tbase - 0.5 * dt
            let arg2 = k == 0 ? dt : arg1 + dt
            let t1 = log(arg2) - log(arg1)
            tsum += t1
            if t1 / tsum < eps { break }
            let t2 = 0.5 * (1 + exp(-z / (kappa * ustar * tau)))
            let qt = t1 * t2
            let qr = qt * cos(-f * tau), qi = qt * sin(-f * tau)
            // w += stress · q / (κ·|u*|)
            wr += (sr * qr - si * qi) / (kappa * ustar)
            wi += (sr * qi + si * qr) / (kappa * ustar)
        }
        return (wr, wi)
    }

    /// The wind field now and each of the previous `historyHours` hours.
    static func frames(_ wind: ObservationField, at t: Date) -> [ObservationField.Frame] {
        (0...historyHours).map { wind.frame(at: t.addingTimeInterval(-Double($0) * 3600)) }
    }

    /// Current (east, north; m/s) at `p` from the wind history in `frames` (see `frames(_:at:)`).
    static func current(at p: GeoPoint, frames: [ObservationField.Frame]) -> (u: Double, v: Double) {
        let history = frames.map { f in
            f.value(at: p).map { w in (u: w.speed * sin(w.toward * .pi / 180), v: w.speed * cos(w.toward * .pi / 180)) }
        }
        return current(history: history, south: p.lat < 0)
    }
}
