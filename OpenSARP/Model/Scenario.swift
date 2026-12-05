import Foundation

/// A scenario inside a case, the unit CANSARP loads and saves.
/// It combines what the C version stored in separate .dat files
/// (scene, targets, SRUs, wind, subjective currents, markers, polygon, waypoints, notes).
nonisolated struct Scenario: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var caseName: String
    var name: String
    var controller: String = ""
    var isTraining = false
    var created = Date()
    var modified = Date()

    /// Scenario clock (GMT). Drifts are calculated up to this time.
    var clock: Date
    var settings = ScenarioSettings()

    var targets: [Target] = []
    var srus: [SRU] = []
    var winds: [EnvObservation] = []
    var currents: [EnvObservation] = []
    var markers: [Marker] = []
    var searchPolygon: [GeoPoint] = []
    var waypoints = Waypoints()
    var notes: String = ""
    /// Unsuccessful searches (see `searches`). Optional so older files decode without it.
    var completedSearches: [CompletedSearch]?

    var displayName: String { "\(caseName) / \(name)" }

    init(caseName: String, name: String, clock: Date = Date()) {
        self.caseName = caseName
        self.name = name
        let comps = Calendar.utc.dateComponents([.year, .month, .day, .hour, .minute], from: clock)
        self.clock = Calendar.utc.date(from: comps) ?? clock
    }
}

nonisolated struct ScenarioSettings: Codable, Hashable, Sendable {
    /// On-scene visibility, NM.
    var visibilityNM: Double = 10
    /// Sea state (wave height), feet.
    var seaStateFeet: Double = 3
    /// Cloud ceiling, feet (nil: not reported). Not in CANSARP: used only to warn when an
    /// aircraft's search altitude is at or above it. Optional so older files decode.
    var cloudCeilingFeet: Double?
    /// Drift error confidence factor applied to accumulated drift distance (CANSARP default 0.3).
    var driftErrorFactor: Double = 0.3
    /// Safety factor applied to total probable error (CANSARP default 1.1).
    var safetyFactor: Double = 1.1
    /// Default search number for new SRUs.
    var searchNumber: Int = 1

    // Drift forces (sidebar "Current forces" / "Wind forces").
    var useSubjectiveCurrent = true
    /// When off (CANSARP default), subjective current replaces wind current where it is available.
    var addWindCurrentToSubjective = false
    var useWindCurrent = true
    var useLeeway = true
    /// Wind current: fraction of wind speed (CANSARP: 0.03) and deflection right of downwind (20°).
    var windCurrentFactor: Double = 0.03
    var windCurrentDeflection: Double = 20
    /// Wind current from the last 19 hours of wind (CANSARP's Ekman drift option, calc_ekman.c)
    /// instead of the factor and deflection. Optional so older files decode (nil: off).
    var windCurrentEkman: Bool?
    var useEkman: Bool { windCurrentEkman ?? false }
    /// Hold the last wind/current observation beyond the end of the record.
    var persistObservations = true

    /// Project drifts forward by this many hours beyond the clock (0 = off).
    var projectHours: Double = 0
    /// Integration step, minutes.
    var stepMinutes: Double = 15

    var driftModel: DriftModel = .both
    var monteCarlo = MonteCarloSettings()
}

nonisolated enum DriftModel: String, Codable, CaseIterable, Sendable {
    case cansarp = "CANSARP (deterministic)"
    case monteCarlo = "Monte Carlo"
    case both = "Both"
    var usesCANSARP: Bool { self != .monteCarlo }
    var usesMonteCarlo: Bool { self != .cansarp }
}

/// Parameters of the ensemble model (Breivik & Allen 2008; OpenDrift Leeway defaults).
nonisolated struct MonteCarloSettings: Codable, Hashable, Sendable {
    /// 2,500 is the smallest of the counts the USCG uses (2,500, 5,000, 10,000; Hillier 2008).
    var particles: Int = 2500
    /// Wind perturbation σ per component, m/s (Breivik & Allen 2008, Eq. 8).
    var windSigma: Double = 2.6
    /// Current perturbation σ per component, m/s (0 = off, as in the operational model).
    var currentSigma: Double = 0
    /// Probability per hour that a member changes side of downwind (OpenDrift default 4 %).
    var jibePercentPerHour: Double = 4
    /// Continuous release window, hours (0 = instantaneous release).
    var releaseWindowHours: Double = 0
    /// Density grid resolution (cells across the cloud).
    var gridCells: Int = 40
    var seed: Int = 1
    /// Capsizing in strong wind (OpenDrift Leeway `processes:capsizing`, off by default):
    /// probability per hour 0.5 + 0.5·tanh((W − threshold)/σ), after which leeway is × 0.4.
    /// Optional keys so older files decode.
    var capsizing: Bool?
    var capsizeWindThreshold: Double?   // m/s, default 30
    var showParticles = true
    var showHull = true
    var showDensity = true
}

nonisolated enum TargetStatus: String, Codable, CaseIterable, Sendable { case active, deactivated }

nonisolated struct Target: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var label: String = ""
    var type: Int = 0
    var color: String = "red"
    var position: GeoPoint
    /// Last known position time (start of drift), GMT.
    var time: Date
    var fixErrorNM: Double = 0.1
    var drErrorNM: Double = 0
    var drogued = false
    var reverseDrift = false
    var deactivated = false
    var useLeeway = false
    var leeway: LeewayParameters
    /// Allen (2005) / OpenDrift leeway object class used by the Monte Carlo model.
    var leewayClassID: Int = 1
    /// Optional end of a continuous release (Monte Carlo): particles are seeded along
    /// the line from `position` to `releaseEnd` over the release window.
    var releaseEnd: GeoPoint?
    /// Relative prior likelihood of this search object among the scenario's objects (see
    /// `likelihood`). Optional so older files decode without it.
    var scenarioWeight: Double?
    /// Monte Carlo area scenario: particles start uniformly inside this polygon instead of
    /// around the LKP (SAROPS "Area"; OpenDrift seeding within a polygon). Optional.
    var seedArea: [GeoPoint]?
    /// Voyage: initial position error (NM) at the end of the release line, the error growing
    /// linearly from X at the LKP (OpenDrift `seed_cone`). Nil: X all along. Optional.
    var releaseEndErrorNM: Double?
    /// Deployed along the track line (TARGET_WAYPOINT): redeploying replaces these. Optional.
    var fromTrackline: Bool?

    /// Initial position error X = fix error + DR error (new_target_ed_ui.c).
    var initialErrorNM: Double { fixErrorNM + drErrorNM }

    var typeName: String { Catalog.searchTargets[min(max(type, 0), Catalog.searchTargets.count - 1)] }
    var displayName: String { label.isEmpty ? typeName : "\(label) – \(typeName)" }

    init(type: Int, position: GeoPoint, time: Date, color: String = "red") {
        self.type = type
        self.position = position
        self.time = time
        self.color = color
        self.leeway = Catalog.defaultLeeway(targetType: type, drogued: false)
        self.useLeeway = type != 0
        self.leewayClassID = Catalog.suggestedLeewayClass(targetType: type, drogued: false)
    }

    mutating func applyDefaultLeeway() {
        leeway = Catalog.defaultLeeway(targetType: type, drogued: drogued)
        useLeeway = type != 0
        leewayClassID = Catalog.suggestedLeewayClass(targetType: type, drogued: drogued)
    }

    var leewayClass: LeewayClass {
        LeewayTaxonomy.classes.first { $0.id == leewayClassID } ?? LeewayTaxonomy.classes[0]
    }
}

/// A time-stamped wind or current observation at a location.
/// Wind: direction is FROM (meteorological). Current: direction is TOWARDS (set).
nonisolated struct EnvObservation: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var station: String = ""
    var position: GeoPoint
    var time: Date
    var speedKnots: Double
    var directionDeg: Double
    /// Series settings, kept on every observation of a series (optional so older files
    /// decode; nil means the default).
    /// Off: the series is kept but not used (CANSARP "turn off").
    var active: Bool?
    /// Range of influence in space (NM) and time (hours either side of the record);
    /// defaults `defaultRangeNM` / `defaultTimeRangeHours`. Open-data grids ignore them.
    var rangeNM: Double?
    var timeRangeHours: Double?
    /// Current only: a measured current (from an on-scene drift measurement) preempts the
    /// model and subjective currents; otherwise it is a subjective current (calcs.c order).
    var measured: Bool?

    var isActive: Bool { active ?? true }
    var isMeasured: Bool { measured ?? false }

    /// CANSARP defaults (wind_man_ui.h, env_manager_ui.h): wind 100 NM, current 10 NM, ±3 h.
    static func defaultRangeNM(wind: Bool) -> Double { wind ? 100 : 10 }
    static let defaultTimeRangeHours = 3.0

    /// Station names of open-data model grids (Open-Meteo, ECCC).
    static let openDataPrefixes = ["Open-Meteo", "ECCC"]
    /// A model grid point fetched from open data, as opposed to an observation.
    var isOpenData: Bool { Self.openDataPrefixes.contains { station.hasPrefix($0) } }

    /// A time series is a station ID at a position (CANSARP: a series is identified by its
    /// ID and position), so observations with the same name at different places stay apart.
    var seriesKey: String {
        station.trimmingCharacters(in: .whitespaces).lowercased()
            + String(format: "@%.4f,%.4f", position.lat, position.lon)
    }

    /// First unused "Obs n" name, so each new hand-entered observation is its own series.
    static func newStationName(among list: [EnvObservation]) -> String {
        let used = Set(list.map { $0.station.lowercased() })
        var n = 1
        while used.contains("obs \(n)") { n += 1 }
        return "Obs \(n)"
    }
}

nonisolated enum PatternType: Int, Codable, CaseIterable, Identifiable, Sendable {
    case parallelTrack, expandingSquare, customTrack, sector
    var id: Int { rawValue }
    var name: String {
        switch self {
        case .parallelTrack: "Parallel track"
        case .expandingSquare: "Expanding square"
        case .customTrack: "Track line (custom)"
        case .sector: "Sector search"
        }
    }
}

nonisolated struct SearchPattern: Codable, Hashable, Sendable {
    var type: PatternType = .parallelTrack
    /// Commence search point.
    var csp: GeoPoint
    /// Track bearing / orientation of the pattern, degrees true.
    var trackBearing: Double = 0
    /// true = turns to the right (CANSARP "orientation" 1).
    var turnRight = true
    var trackSpacing: Double = 0   // metres
    var trackLength: Double = 0    // metres
    var trackCount: Int = 0
    var totalTrack: Double = 0     // metres
    /// Custom track line waypoints (custom pattern only).
    var customPoints: [GeoPoint] = []
    /// Sector: CSP at centre (vessels) or on the perimeter (aircraft).
    var sectorCSPAtCentre = false
    /// The user's choice of CSP at the centre or on the perimeter; nil uses the SRU type's
    /// default when the pattern is sized from endurance. Optional so older files decode.
    var sectorCSPChoice: Bool?
    /// When true, pattern geometry is derived from SRU endurance/coverage (init_pattern).
    var autoSize = true
}

nonisolated struct SRU: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String = "SRU"
    var color: String = "blue"
    var sruType: Int = 16
    var searchTarget: Int = 0
    var speedKnots: Double = 10
    var navErrorType: Int = 0
    var navErrorNM: Double = 0.1
    var searchNumber: Int = 1
    var fw: Double = 1
    var fv: Double = 1
    var ff: Double = 1
    var autoCorrections = true
    var enduranceHours: Double = 4
    /// Correction factor on on-scene endurance (CANSARP "safety factor"): 0.85 aircraft,
    /// 1.0 vessels (`Catalog.defaultCorrectionFactor`). The default SRU type is a vessel.
    var safetyFactor: Double = 1.0
    var coverage: Double = 1
    var visible = true

    // Transit
    var useTransit = false
    var transitSpeedKnots: Double = 15
    var startPoint: GeoPoint?
    var recoveryPoint: GeoPoint?

    var pattern: SearchPattern
    /// Commence search time of the planned search (nil: the datum time). Optional so older
    /// files decode without it.
    var searchStart: Date?
    /// CANSARP's "Permit overlap?" (parallel track and expanding square): false asks for a
    /// warning when this pattern overlaps another that doesn't permit overlap either. Optional
    /// so older files decode (nil: permitted).
    var permitOverlap: Bool?

    // Resource details (sru2 in the C version)
    var registration: String = ""
    var owner: String = ""
    var pob: String = ""
    var details: String = ""

    var typeName: String { Catalog.sruTypes[min(max(sruType, 0), Catalog.sruTypes.count - 1)] }
}

nonisolated enum MarkerLabelPosition: String, Codable, CaseIterable, Sendable {
    case top, bottom, leading, trailing
}

nonisolated struct Marker: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var label: String
    var symbol: String = "flag.fill"
    var color: String = "orange"
    var position: GeoPoint
    var time: Date?
    var showLabel = true
    var showSymbol = true
    var labelPosition: MarkerLabelPosition = .trailing
}

nonisolated enum WaypointDeployment: String, Codable, CaseIterable, Sendable {
    case atWaypoints = "At waypoints"
    case equallySpaced = "Equally spaced"
}

nonisolated struct Waypoints: Codable, Hashable, Sendable {
    var points: [GeoPoint] = []
    /// Start time at the first waypoint.
    var startTime: Date?
    var speedKnots: Double = 6
    var deployment: WaypointDeployment = .atWaypoints
    var targetCount: Int = 5
    var showLabels = true

    // Optional so older files decode (nil: CANSARP's defaults).
    /// Timing "by time" (start and end time; speed from the line's length) instead of by speed.
    var byTime: Bool?
    /// Time at the last waypoint, for timing by time.
    var endTime: Date?
    /// Initial position error given to deployed objects (waypoints_ui.c dtw fix / DR entries).
    var fixErrorNM: Double?
    var drErrorNM: Double?
    /// DR error growth (dr_calc): fixed, plus a percentage of the distance since the previous
    /// waypoint, or plus a percentage of the distance along the line from WP1.
    var drGrowth: DRGrowth?
    /// Craft (Catalog.drErrorPercent) giving the DR percentage.
    var drCraft: Int?

    /// Speed along the line, m/s: from start and end time when timed by time, else the target
    /// speed (compute_waypoint_times()). Nil when the times give no usable speed.
    func speed(start: Date) -> Double? {
        if byTime == true {
            guard let end = endTime, end.timeIntervalSince(start) >= 30 else { return nil }
            let d = PatternEngine.trackLength(points)
            return d > 0 ? d / end.timeIntervalSince(start) : nil
        }
        return speedKnots > 0 ? Units.mps(knots: speedKnots) : nil
    }

    /// Time at each waypoint.
    func times(start: Date) -> [Date] {
        guard !points.isEmpty else { return [] }
        guard let v = speed(start: start) else { return [start] }
        var t = start
        var out = [t]
        for (a, b) in zip(points, points.dropFirst()) {
            t = t.addingTimeInterval(a.distance(to: b) / v)
            out.append(t)
        }
        return out
    }
}

nonisolated enum DRGrowth: Int, Codable, CaseIterable, Sendable {
    case fixed, sincePreviousWaypoint, alongLine
    var name: String {
        switch self {
        case .fixed: "Fixed"
        case .sincePreviousWaypoint: "Grows from each waypoint"
        case .alongLine: "Grows from WP1"
        }
    }
}

/// A user-saved map view (View Manager).
nonisolated struct SavedView: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var center: GeoPoint
    var spanLat: Double
    var spanLon: Double
    var isDefault = false
}
