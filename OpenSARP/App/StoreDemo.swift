#if DEBUG
import SwiftUI

/// Demo mode for the App Store screenshots (app-store-kit's screenshots lane), DEBUG builds only.
///
/// Launched with `-StoreDemo YES`, the app opens an invented training scenario held in memory
/// (never saved, the saved map options untouched), with hand-entered winds and currents and the
/// NOAA's online ENC chart (public domain) over the base map.
/// Nothing else is fetched (no open data), and no permission is asked. `-StoreScreen <name>` opens the manager for that screenshot:
/// `map` (no manager), `targets`, `srus`, `montecarlo`, `searches`.
///
/// The case is fictional: the 30 ft sailboat SEA WREN, overdue on a day sail from Port
/// Renfrew to Bamfield along the west coast of Vancouver Island, which NOAA's charts cover. Fixed IDs keep the Monte Carlo ensemble (seeded
/// per target ID) the same on every launch.
enum StoreDemo {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "StoreDemo") }
    static var screen: String? { UserDefaults.standard.string(forKey: "StoreScreen") }

    /// The manager panel each screenshot shows.
    static var manager: Manager? {
        switch screen?.lowercased() {
        case "targets": .targets
        case "srus": .srus
        case "montecarlo": .monteCarlo
        case "searches": .searches
        case "currents": .currents
        case let name?: Manager.allCases.first { $0.rawValue.lowercased().replacingOccurrences(of: " ", with: "") == name }
        default: nil
        }
    }

    /// Layout checks: `-StoreScreen wizard|newcase|cases|report|goto` opens that sheet instead.
    static func openSheet(_ model: AppModel) {
        switch screen?.lowercased() {
        case "wizard": model.showWizard = true
        case "newcase": model.showNewCase = true
        case "cases": model.showCaseBrowser = true
        case "report": model.showReport = true
        case "goto": model.showGoTo = true
        default: break
        }
    }

    /// Layout checks: `-LayoutSize 1376x1032` lays the app out in a window of that size in points
    /// (landscape, Split View or a resized Stage Manager window; compact width under 700 points),
    /// scaled down to fit the simulator's screen: the simulator has no rotate command. Sheets are
    /// presented by the real window and keep its size.
    static var layoutSize: CGSize? {
        guard let v = UserDefaults.standard.string(forKey: "LayoutSize") else { return nil }
        let p = v.split(separator: "x").compactMap { Double($0) }
        return p.count == 2 ? CGSize(width: p[0], height: p[1]) : nil
    }

    static var options: MapOptions {
        var o = MapOptions()
        o.showNOAAOnline = true
        o.showCHSOnline = false
        o.mapStyle = .standard
        return o
    }

    private static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "5EA0E000-0000-4000-8000-%012d", n))!
    }

    /// 2026-08-dd hh:mm GMT.
    private static func t(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.utc.date(from: DateComponents(year: 2026, month: 8, day: day, hour: hour, minute: minute))!
    }

    /// Degrees and decimal minutes, north and west.
    private static func p(_ latD: Double, _ latM: Double, _ lonD: Double, _ lonM: Double) -> GeoPoint {
        GeoPoint(lat: latD + latM / 60, lon: -(lonD + lonM / 60))
    }

    static func scenario() -> Scenario {
        var s = Scenario(caseName: "2026-Sea Wren", name: "Plan 1", clock: t(15, 2))
        s.id = id(1)
        s.isTraining = true
        s.controller = "Training SMC"
        s.created = t(15, 0)
        s.modified = t(15, 1, 40)
        s.settings.visibilityNM = 8
        s.settings.seaStateFeet = 4
        s.settings.driftModel = .both
        s.settings.monteCarlo.particles = 2500

        // Intended route at 6 kn: off Port Renfrew, off Carmanah Point, off Pachena Point.
        let route = [p(48, 31.0, 124, 30.0), p(48, 34.5, 124, 48.0), p(48, 41.0, 125, 8.0)]
        s.waypoints.points = route
        s.waypoints.startTime = t(14, 15)
        s.waypoints.speedKnots = 6
        s.waypoints.fixErrorNM = 0.5
        s.waypoints.drErrorNM = 0
        let times = s.waypoints.times(start: t(14, 15))

        let colors = ["red", "orange", "purple"]
        for (i, (pos, time)) in zip(route, times).enumerated() {
            var target = Target(type: 18, position: pos, time: time, color: colors[i])   // Sailboat 30 ft
            target.id = id(10 + i)
            target.label = "WP\(i + 1)"
            target.fixErrorNM = 0.5
            target.fromTrackline = true
            s.targets.append(target)
        }

        // The Port Renfrew marker sits just north of the village, clear of the base map's own label.
        s.markers = [
            Marker(id: id(20), label: "RENFREW", symbol: "house.fill", color: "gray", position: p(48, 35.8, 124, 24.0)),
            Marker(id: id(21), label: "PACHENA", symbol: "lightbulb.fill", color: "gray", position: p(48, 43.3, 125, 5.8)),
        ]

        // Hand-entered estimates, held for 24 h either side: an easterly outflow wind from
        // the Strait of Juan de Fuca, and the westward surface outflow.
        s.winds = [
            EnvObservation(id: id(30), station: "Average", position: p(48, 22.0, 125, 12.0), time: t(14, 20),
                           speedKnots: 18, directionDeg: 70, timeRangeHours: 24),
        ]
        s.currents = [
            EnvObservation(id: id(40), station: "Renfrew", position: p(48, 29.0, 124, 34.0), time: t(14, 20),
                           speedKnots: 0.6, directionDeg: 285, rangeNM: 20, timeRangeHours: 24),
            EnvObservation(id: id(41), station: "Carmanah", position: p(48, 32.0, 124, 53.0), time: t(14, 20),
                           speedKnots: 0.5, directionDeg: 290, rangeNM: 20, timeRangeHours: 24),
            EnvObservation(id: id(42), station: "Pachena", position: p(48, 38.0, 125, 12.0), time: t(14, 20),
                           speedKnots: 0.4, directionDeg: 300, rangeNM: 20, timeRangeHours: 24),
        ]

        // A vessel on the eastern half of the route and an aircraft over the western half.
        var vessel = SRU(id: id(50), name: "RESCUE 1", color: "blue", sruType: 16, searchTarget: 18, speedKnots: 12,
                         navErrorNM: 0.1, enduranceHours: 6,
                         pattern: SearchPattern(csp: p(48, 38.5, 125, 6.0), trackBearing: 120))
        vessel.searchStart = t(15, 2)
        var aircraft = SRU(id: id(51), name: "RESCUE 2", color: "green", sruType: 3, searchTarget: 18, speedKnots: 140,
                           navErrorNM: 0.5, enduranceHours: 0.75, safetyFactor: 0.85,
                           pattern: SearchPattern(csp: p(48, 47.0, 125, 27.0), trackBearing: 120))
        aircraft.searchStart = t(15, 2)
        s.srus = [vessel, aircraft]

        s.notes = """
        Training exercise (fictional). SEA WREN, 30 ft sailboat, 2 POB, departed Port Renfrew 14/1500Z \
        for Bamfield at about 6 kn, expected 14/2100Z. Reported overdue by family at 15/0000Z. \
        No distress call. Wind ENE 18 kn since midday.
        """
        return s
    }
}

extension View {
    /// See `StoreDemo.layoutSize`.
    @ViewBuilder func storeLayoutCheck() -> some View {
        if let size = StoreDemo.layoutSize {
            GeometryReader { geo in
                let scale = min(1, geo.size.width / size.width, geo.size.height / size.height)
                self.frame(width: size.width, height: size.height)
                    .environment(\.horizontalSizeClass, size.width < 700 ? .compact : .regular)
                    .environment(\.verticalSizeClass, size.height < 500 ? .compact : .regular)
                    .clipped()
                    .border(Color.red)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .background(Color.black)
        } else {
            self
        }
    }
}
#endif
