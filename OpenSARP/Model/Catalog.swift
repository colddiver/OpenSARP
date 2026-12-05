import Foundation

/// Reference tables ported from CANSARP 5 (search_target.c, leedata.c, sru_type.c,
/// naverrorui.c, new_target_ed_ui.c, sru_ed_ui.c).
nonisolated enum Catalog {

    // MARK: Search targets (search_target.c)

    static let searchTargets: [String] = [
        "Person in water (PIW)", "PIW with PFD/surfboard",
        "1 person raft", "4 person raft", "6 person raft", "8 person raft",
        "10 person raft", "15 person raft", "20 person raft", "25 person raft",
        "Power boat < 15 ft", "Power boat 15-25 ft", "Power boat 26-40 ft",
        "Power boat 41-65 ft", "Power boat 66-90 ft",
        "Sailboat 15 ft", "Sailboat 20 ft", "Sailboat 25 ft", "Sailboat 30 ft",
        "Sailboat 40 ft", "Sailboat 50 ft", "Sailboat 65-75 ft", "Sailboat 76-90 ft",
        "Ship 91-150 ft", "Ship 151-300 ft", "Ship > 300 ft",
    ]

    // MARK: Leeway (leedata.c) — L = U% × wind + C (kn, applied above 5 kn), divergence ±D°

    private static let leewayU: [[Double]] = [
        [0.0, 2.0, 3.7, 3.7, 3.7, 3.7, 3.7, 3.7, 3.7, 3.7, 7.0, 7.0, 5.0, 5.0, 4.0,
         7.0, 7.0, 4.0, 4.0, 4.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0],
        [0.0, 2.0, 2.8, 2.8, 2.8, 2.8, 2.8, 3.1, 3.1, 3.1, 5.0, 5.0, 5.0, 5.0, 4.0,
         5.0, 5.0, 4.0, 4.0, 4.0, 3.0, 3.0, 3.0, 3.0, 3.0, 3.0],
    ]
    private static let leewayD: [Double] = [
        0, 60, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 45, 45, 45,
        35, 35, 45, 45, 45, 45, 45, 45, 45, 45, 45,
    ]
    private static let leewayC: [[Double]] = [
        [0, 0, -0.04, -0.04, -0.04, -0.04, -0.04, -0.04, -0.04, -0.04, 0.04, 0.04, 0, 0, 0,
         0.04, 0.04, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        [0, 0, -0.12, -0.12, -0.12, -0.12, -0.12, -0.12, -0.12, -0.12, -0.12, -0.12, 0, 0, 0,
         -0.12, -0.12, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    ]

    static func defaultLeeway(targetType: Int, drogued: Bool) -> LeewayParameters {
        let t = min(max(targetType, 0), searchTargets.count - 1)
        let g = drogued ? 1 : 0
        return LeewayParameters(percentOfWind: leewayU[g][t],
                                divergenceLeft: leewayD[t],
                                divergenceRight: leewayD[t],
                                plusKnots: leewayC[g][t])
    }

    /// Suggested Allen (2005) leeway class for a CANSARP target type (adjustable per target).
    static func suggestedLeewayClass(targetType t: Int, drogued: Bool) -> Int {
        switch t {
        case 0: return 1                                   // PIW-1
        case 1: return 2                                   // PIW-2, vertical PFD
        case 2...6: return drogued ? 12 : 9                // 4-14 person deep-ballast raft
        case 7...9: return drogued ? 17 : 16               // 15-50 person deep-ballast raft
        case 10: return 44                                 // Skiff
        case 11: return 48                                 // Sport boat
        case 12: return 49                                 // Sport fisher
        case 13, 14, 23: return 50                         // Fishing vessel, general
        case 15...22: return 57                            // Sailboat mono-hull
        default: return 56                                 // Coastal freighter
        }
    }

    // MARK: SRU types (sru_type.c)

    static let sruTypes: [String] = [
        "Fixed wing, 300 ft", "Fixed wing, 500 ft", "Fixed wing, 750 ft", "Fixed wing, 1000 ft",
        "Fixed wing, 1500 ft", "Fixed wing, 2000 ft", "Fixed wing, 2500 ft", "Fixed wing, 3000 ft",
        "Helicopter, 300 ft", "Helicopter, 500 ft", "Helicopter, 750 ft", "Helicopter, 1000 ft",
        "Helicopter, 1500 ft", "Helicopter, 2000 ft", "Helicopter, 2500 ft", "Helicopter, 3000 ft",
        "Vessel (more than 65 ft)", "Small boat (less than 65 ft)",
    ]

    static func isSurfaceSRU(_ type: Int) -> Bool { type >= 16 }
    /// Search altitude (ft) of an aircraft SRU type; nil for surface units.
    static func searchAltitudeFeet(sruType: Int) -> Double? {
        isSurfaceSRU(sruType) ? nil : [300, 500, 750, 1000, 1500, 2000, 2500, 3000][max(0, sruType) % 8]
    }
    /// Correction factor on on-scene endurance (sru_ed_ui.c): 0.85 for aircraft, which lose
    /// time to turns, navigation and checking sightings; 1.0 for vessels.
    static func defaultCorrectionFactor(sruType: Int) -> Double { isSurfaceSRU(sruType) ? 1.0 : 0.85 }
    /// Class of SRU for defaults: fixed wing, helicopter, surface (sru_ed_ui.c).
    static func sruClass(_ type: Int) -> Int { type <= 7 ? 0 : (type <= 15 ? 1 : 2) }
    /// Search speed set when the SRU class changes (sru_ed_ui.c): 140, 50 and 5 kn.
    static func defaultSearchSpeed(sruType: Int) -> Double { [140.0, 50, 5][sruClass(sruType)] }
    static func isHelicopter(_ type: Int) -> Bool { (8...15).contains(type) }

    // MARK: Navigation error (naverrorui.c)

    static let navErrors: [(name: String, nm: Double)] = [
        ("GPS", 0.1), ("Radar", 1.0), ("Loran C", 1.0), ("Inertial (INS)", 0.5),
        ("Visual fix (3 lines)", 1.0), ("Celestial fix (3 lines)", 2.0),
        ("Marine radio beacon (3 beacons)", 4.0),
    ]

    // MARK: Fix / DR error (new_target_ed_ui.c)

    /// Fix error when the navigation system is known.
    static let fixErrorKnown: [(name: String, nm: Double)] = [
        ("GPS", 0.1), ("INS", 0.5), ("Radar", 1.0), ("Loran C", 1.0),
        ("Visual fix", 1.0), ("Celestial fix", 2.0), ("Marine radio beacon", 4.0), ("VOR", 0.5),
    ]
    /// Fix error when the navigation system is unknown, by craft type.
    static let fixErrorUnknown: [(name: String, nm: Double)] = [
        ("Ship / vessel", 5.0), ("Submarine", 5.0), ("Aircraft, more than 2 engines", 5.0),
        ("Aircraft, twin engine", 10.0), ("Aircraft, single engine", 15.0),
        ("Submersible", 15.0), ("Boat < 65 ft", 15.0),
    ]
    /// DR error as a percentage of DR distance.
    static let drErrorPercent: [(name: String, percent: Double)] = [
        ("Ship", 5), ("Submarine", 5), ("Aircraft, more than 2 engines", 5),
        ("Aircraft, twin engine", 10), ("Aircraft, single engine", 15),
        ("Submersible", 15), ("Boat < 65 ft", 15),
    ]

    // MARK: Sweep width & corrections (sru_ed_ui.c)

    /// Uncorrected sweep width in metres for visibility (NM), SRU type and search target.
    static func uncorrectedSweep(visibilityNM vis: Double, sruType: Int, target: Int) -> Double {
        let row = SweepTables.sweepWidth[clampSRU(sruType)][clampTarget(target)].map(Double.init)
        return Units.metres(nm: interpolate(vis, xs: SweepTables.visibilityNM, ys: row) / 10)
    }

    /// Speed correction Fv (calc_fv). Surface SRUs have flat tables.
    static func fv(speedKnots: Double, sruType: Int, target: Int) -> Double {
        let row = SweepTables.fvCorrection[clampSRU(sruType)][clampTarget(target)].map(Double.init)
        return interpolate(speedKnots, xs: SweepTables.sruSpeedKnots, ys: row) / 10
    }

    /// Weather correction Fw (calc_fw); sea state in feet.
    static func fw(seaStateFeet sea: Double, target: Int) -> Double {
        if sea < 2 { return 1.0 }
        if target > 12 { return 0.9 }
        if sea > 4 { return 0.25 }
        return 0.5
    }

    /// Same piecewise-linear scheme as CANSARP: clamp outside the table, linear inside.
    private static func interpolate(_ x: Double, xs: [Double], ys: [Double]) -> Double {
        var i = 0
        while i < xs.count && !(x < xs[i]) { i += 1 }
        if i > 0 && i < xs.count {
            let t1 = ys[i], t2 = ys[i - 1]
            return t1 - (t1 - t2) * (xs[i] - x) / (xs[i] - xs[i - 1])
        }
        return ys[i == xs.count ? i - 1 : i]
    }

    private static func clampSRU(_ v: Int) -> Int { min(max(v, 0), sruTypes.count - 1) }
    private static func clampTarget(_ v: Int) -> Int { min(max(v, 0), searchTargets.count - 1) }

    /// Cumulative POD (pod.c, pod_func).
    static func pod(coverage: Double, searches: Int) -> Double {
        guard coverage > 0, searches > 0 else { return 0 }
        return max(0, min(1, 1 - pow(1.05 * exp(-1.56 * coverage), Double(searches))))
    }

    // MARK: Display colours

    static let palette: [String] = [
        "red", "orange", "yellow", "green", "mint", "teal", "cyan", "blue",
        "indigo", "purple", "pink", "brown", "black", "white",
    ]

    /// First palette colour not yet used (so a duplicate stands out from its original), or
    /// the least used one when all are taken.
    static func nextColour(after used: [String]) -> String {
        palette.min { a, b in used.filter { $0 == a }.count < used.filter { $0 == b }.count } ?? "blue"
    }
}

nonisolated struct LeewayParameters: Codable, Hashable, Sendable {
    /// Leeway rate as a percentage of the wind speed.
    var percentOfWind: Double
    /// Divergence to the left of downwind, degrees.
    var divergenceLeft: Double
    /// Divergence to the right of downwind, degrees.
    var divergenceRight: Double
    /// Constant added (knots) when wind exceeds 5 kn.
    var plusKnots: Double
}
