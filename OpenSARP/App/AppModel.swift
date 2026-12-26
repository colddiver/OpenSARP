import Foundation
import MapKit
import UIKit
import Observation

/// Which manager panel is open in the inspector.
enum Manager: String, CaseIterable, Identifiable {
    case targets = "Targets"
    case srus = "SRUs"
    case wind = "Wind"
    case currents = "Currents"
    case markers = "Markers"
    case polygon = "Search Polygon"
    case waypoints = "Waypoints"
    case scenario = "Scenario"
    case monteCarlo = "Monte Carlo"
    case searches = "Searches"
    case charts = "Charts"
    case views = "Views"
    case notes = "Notes"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .targets: "scope"
        case .srus: "airplane"
        case .wind: "wind"
        case .currents: "water.waves"
        case .markers: "mappin.and.ellipse"
        case .polygon: "hexagon"
        case .waypoints: "point.topleft.down.to.point.bottomright.curvepath"
        case .scenario: "slider.horizontal.3"
        case .monteCarlo: "circle.dotted.and.circle"
        case .searches: "checklist"
        case .charts: "map"
        case .views: "rectangle.on.rectangle"
        case .notes: "note.text"
        }
    }
}

/// What a tap on the map does.
enum MapTool: Equatable {
    case pan
    case pick(PickTarget)
    case linearRuler
    case radialRuler
}

/// Destination of a picked map coordinate ("click on the canvas to copy the position").
enum PickTarget: Equatable {
    case targetPosition(UUID)
    case targetReleaseEnd(UUID)
    case marker(UUID)
    case newMarker
    case csp(UUID)
    case customTrack(UUID)
    case sruStart(UUID)
    case sruRecovery(UUID)
    case polygon
    case waypoints
    case windObservation(UUID)
    case currentObservation(UUID)
    case goTo
    case newTarget
    case newSRU
    case newWindObservation
    case newCurrentObservation
    case wizardLKP

    var prompt: String {
        switch self {
        case .newTarget: "Tap the map at the search object's last known position"
        case .newSRU: "Tap the map to place the new SRU's commence search point"
        case .newWindObservation: "Tap the map where the wind was observed"
        case .newCurrentObservation: "Tap the map where the current was observed"
        case .wizardLKP: "Tap the map at the last known position"
        case .targetPosition: "Tap the map to set the target's last known position"
        case .targetReleaseEnd: "Tap the map to set the end of the release line"
        case .marker, .newMarker: "Tap the map to place the marker"
        case .csp: "Tap the map to set the commence search point"
        case .customTrack: "Tap the map to add track-line points"
        case .sruStart: "Tap the map to set the SRU start point / home base"
        case .sruRecovery: "Tap the map to set the SRU recovery point"
        case .polygon: "Tap the map to add search polygon points; drag points to move them"
        case .waypoints: "Tap the map to add waypoints; drag points to move them"
        case .windObservation: "Tap the map to set the wind observation position"
        case .currentObservation: "Tap the map to set the current observation position"
        case .goTo: "Tap the map to fill in the Go To position"
        }
    }
    var isContinuous: Bool {
        switch self {
        case .customTrack, .polygon, .waypoints: true
        default: false
        }
    }
}

struct MapOptions: Codable, Equatable {
    var showTargets = true
    var showDrifts = true
    var showErrorEachStep = false
    var showPatterns = true
    var showMarkers = true
    var showPolygon = true
    var showWaypoints = true
    var showWind = true
    var showCurrents = true
    var showENC = true
    var showSoundings = true
    var showNOAAOnline = false
    var showCHSOnline = false
    var mapStyle: MapBase = .standard
    /// Animated streaks (Windy-style) for the wind and current fields at the clock.
    var animateWind = true
    var animateCurrents = true
    /// The swath each SRU sweeps along its track (planned and recorded searches).
    var showSwaths = false

    init() {}

    /// Options saved by an older version lack the newer keys: those take their defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = MapOptions()
        func get<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        showTargets = get(.showTargets, d.showTargets)
        showDrifts = get(.showDrifts, d.showDrifts)
        showErrorEachStep = get(.showErrorEachStep, d.showErrorEachStep)
        showPatterns = get(.showPatterns, d.showPatterns)
        showMarkers = get(.showMarkers, d.showMarkers)
        showPolygon = get(.showPolygon, d.showPolygon)
        showWaypoints = get(.showWaypoints, d.showWaypoints)
        showWind = get(.showWind, d.showWind)
        showCurrents = get(.showCurrents, d.showCurrents)
        showENC = get(.showENC, d.showENC)
        showSoundings = get(.showSoundings, d.showSoundings)
        showNOAAOnline = get(.showNOAAOnline, d.showNOAAOnline)
        showCHSOnline = get(.showCHSOnline, d.showCHSOnline)
        mapStyle = get(.mapStyle, d.mapStyle)
        animateWind = get(.animateWind, d.animateWind)
        animateCurrents = get(.animateCurrents, d.animateCurrents)
        showSwaths = get(.showSwaths, d.showSwaths)
    }
}

enum MapBase: String, Codable, CaseIterable, Identifiable {
    case standard = "Standard", muted = "Muted", satellite = "Satellite", hybrid = "Hybrid"
    var id: String { rawValue }
}

@Observable
final class AppModel {
    var scenario: Scenario? {
        didSet {
            if scenario == nil, let oldValue { lastOpenScenario = oldValue }
            scenarioChanged(from: oldValue)
        }
    }
    @ObservationIgnored private var lastOpenScenario: Scenario?
    /// The open scenario, for views shown only while there is one. As it closes, SwiftUI can still
    /// read their bindings (they get the scenario just closed) or commit a text field being edited
    /// (ignored: it must not reopen the scenario).
    var openScenario: Scenario {
        get { scenario ?? lastOpenScenario ?? Scenario(caseName: "", name: "") }
        set { if scenario != nil { scenario = newValue } }
    }
    private(set) var drift: [UUID: DriftResult] = [:]
    private(set) var monteCarlo: [UUID: MonteCarloEngine.Result] = [:]
    /// Monte Carlo ensembles at the datum time (clock + projection), weighted by the
    /// unsuccessful searches finished by then.
    private(set) var monteCarloFrames: [UUID: EnsembleFrame] = [:]
    /// Probability map of all search objects at the datum time.
    private(set) var probabilityGrid: ProbabilityGrid?
    /// Likelihood of each search object before and after the searches done by the datum time.
    private(set) var objectShares = ObjectShares()
    /// Particle misses of the recorded searches (Bayesian update), computed with the ensemble.
    private(set) var searchEffort: SearchEffort?
    /// POS of the planned searches (visible SRUs) against the weighted particles.
    private(set) var plannedPOS: PlannedPOS?
    /// Span the drifts were calculated over; the time slider moves the clock inside it.
    private(set) var timeline: ClosedRange<Date>?
    /// Extra hours added to the end of the timeline from the slider's menu (not saved).
    var timelineExtraHours: Double = 0 { didSet { recompute() } }
    /// Stop drifts where they meet the shoreline (app setting, on by default).
    var strandOnLand = UserDefaults.standard.object(forKey: "strandOnLand") as? Bool ?? true {
        didSet { UserDefaults.standard.set(strandOnLand, forKey: "strandOnLand"); recompute() }
    }
    /// Count the planned searches on the probability map as the SRUs fly them, as if they
    /// found nothing (app setting, on by default). Recorded searches always count.
    var previewPlannedSearches = UserDefaults.standard.object(forKey: "previewPlannedSearches") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(previewPlannedSearches, forKey: "previewPlannedSearches")
            updateMonteCarloFrames()
            renderVersion += 1
        }
    }
    /// Shoreline the drifts strand on, if enabled.
    var coast: Coastline? { strandOnLand ? Coastline.shared : nil }
    private(set) var forces = ForceReport()
    private(set) var warnings: [String] = []
    private(set) var patternGeometry: [UUID: PatternGeometry] = [:]
    private(set) var sweeps: [UUID: Double] = [:]
    private(set) var pod: PODCalculator.Result?
    /// POS of the planned searches, mean over the search objects.
    var monteCarloPOS: Double? { plannedPOS?.overall }
    /// Fraction of the Monte Carlo ensemble done (0…1) while it runs in the background; nil when idle.
    private(set) var monteCarloProgress: Double?
    var isComputingMonteCarlo: Bool { monteCarloProgress != nil }
    /// POS of the planned searches being recalculated (after the ensemble, or when the clock moves).
    private(set) var isComputingPOS = false
    /// Bumped whenever the map overlays need rebuilding.
    private(set) var renderVersion = 0

    var dirty = false
    var lastSaveError: String?

    var manager: Manager? = nil
    var tool: MapTool = .pan
    var options = MapOptions() { didSet { saveOptions(); renderVersion += 1 } }

    var selectedTargetID: UUID?
    /// The SRU whose pattern shows editing handles on the map.
    var selectedSRUID: UUID? { didSet { if selectedSRUID != oldValue { renderVersion += 1 } } }
    var selectedMarkerID: UUID?
    var selectedObservationID: UUID?
    var selectedSearchID: UUID?
    /// Readout shown while dragging a pattern handle (legs, size, orientation).
    var dragInfo: String?
    /// Wizard answers, kept here so the wizard can close while a position is picked on the map.
    var wizard = WizardDraft()

    // Rulers
    var rulerPoints: [GeoPoint] = [] { didSet { renderVersion += 1 } }
    var radialCentre: GeoPoint? { didSet { renderVersion += 1 } }
    var radialEdge: GeoPoint? { didSet { renderVersion += 1 } }

    // Map communication
    var pointerCoordinate: GeoPoint?
    var lastPicked: GeoPoint?
    var visibleRegion: MKCoordinateRegion?
    /// Set to move the map; consumed by the map view.
    var regionRequest: MKCoordinateRegion?
    @ObservationIgnored var snapshotProvider: (() -> UIImage?)?

    var showCaseBrowser = false
    var showNewCase = false
    var showReport = false
    var showGoTo = false
    var showWizard = false

    var clockIncrementMinutes: Double = 60
    var savedViews: [SavedView] = CaseStore.loadViews() { didSet { CaseStore.saveViews(savedViews) } }

    let charts = ENCLibrary()
    private var mcTask: Task<Void, Never>?
    /// Identifies the latest ensemble run, so progress from a superseded run is ignored.
    private var mcGeneration = 0
    private var posTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?

    init() {
        if let d = UserDefaults.standard.data(forKey: "mapOptions"),
           let o = try? JSONDecoder().decode(MapOptions.self, from: d) { options = o }
        charts.reload()
        if let rel = UserDefaults.standard.string(forKey: "lastScenarioPath"),
           let s = try? CaseStore.load(CaseStore.migrateLegacyFile(URL.documentsDirectory.appending(path: rel))) {
            scenario = s
            dirty = false
            centerOnTargets()
        }
        #if DEBUG
        // App Store screenshots: `-StoreDemo YES -StoreScreen <name>` (see StoreDemo).
        if StoreDemo.isOn {
            options = StoreDemo.options
            scenario = StoreDemo.scenario()
            dirty = false
            centerOnTargets()
            manager = StoreDemo.manager
            selectedTargetID = scenario?.targets.last?.id
            selectedSRUID = scenario?.srus.first?.id
            StoreDemo.openSheet(self)
            return
        }
        // UI testing: `-openManager Targets` opens a manager panel at launch.
        if let m = UserDefaults.standard.string(forKey: "openManager").flatMap(Manager.init(rawValue:)) {
            manager = m
            selectedTargetID = scenario?.targets.first?.id
            selectedSRUID = scenario?.srus.first?.id
        }
        #endif
    }

    /// Stored relative to Documents: the app container path changes between installs.
    private static func rememberLast(_ url: URL) {
        let docs = URL.documentsDirectory.standardizedFileURL.path()
        let path = url.standardizedFileURL.path()
        let rel = path.hasPrefix(docs) ? String(path.dropFirst(docs.count)) : path
        UserDefaults.standard.set(rel.removingPercentEncoding ?? rel, forKey: "lastScenarioPath")
    }

    private func saveOptions() {
        #if DEBUG
        if StoreDemo.isOn { return }   // the demo leaves the saved options alone
        #endif
        if let d = try? JSONEncoder().encode(options) { UserDefaults.standard.set(d, forKey: "mapOptions") }
    }

    // MARK: Scenario lifecycle

    /// The case name with the current year in front, unless it already starts with it.
    static func fullCaseName(_ name: String) -> String {
        let year = Calendar.utc.component(.year, from: Date())
        return name.hasPrefix("\(year)") ? name : "\(year)-\(name)"
    }

    /// Whether `newScenario` with these names would overwrite a saved scenario.
    static func isNameTaken(caseName: String, scenarioName: String) -> Bool {
        CaseStore.exists(Scenario(caseName: fullCaseName(caseName), name: scenarioName))
    }

    /// Creates a scenario and opens it in place of the open one, which is saved first. Returns
    /// false, leaving the open one, if that could not be saved.
    @discardableResult
    func newScenario(caseName: String, scenarioName: String, training: Bool, copyCurrent: Bool) -> Bool {
        guard saveBeforeLeaving() else { return false }
        let cname = Self.fullCaseName(caseName)
        var s: Scenario
        if copyCurrent, var cur = scenario {
            cur.id = UUID()
            cur.caseName = cname
            cur.name = scenarioName
            cur.created = Date()
            s = cur
        } else {
            s = Scenario(caseName: cname, name: scenarioName)
        }
        s.isTraining = training
        scenario = s
        save()
        return true
    }

    /// Saves edits autosave has not written yet, before another scenario replaces the open one.
    /// Returns false if they could not be saved.
    private func saveBeforeLeaving() -> Bool {
        guard scenario != nil, dirty else { return true }
        #if DEBUG
        if StoreDemo.isOn { return true }   // the demo scenario is never saved
        #endif
        save()
        return !dirty
    }

    /// Saves and closes the open scenario, leaving none open. Returns false, leaving it open, if
    /// it could not be saved.
    @discardableResult
    func closeScenario() -> Bool {
        guard scenario != nil else { return true }
        guard saveBeforeLeaving() else { return false }
        clearScenario()
        return true
    }

    private func clearScenario() {
        saveTask?.cancel()
        // The chart and view managers work without a scenario.
        if let m = manager, m != .charts, m != .views { manager = nil }
        tool = .pan
        dragInfo = nil
        selectedTargetID = nil; selectedSRUID = nil; selectedMarkerID = nil
        selectedObservationID = nil; selectedSearchID = nil
        scenario = nil
        dirty = false
        if timelineExtraHours != 0 { timelineExtraHours = 0 }
        UserDefaults.standard.removeObject(forKey: "lastScenarioPath")
    }

    /// Opens a saved scenario in place of the open one, which is saved first.
    func open(_ url: URL) {
        guard saveBeforeLeaving() else { return }
        load(url)
    }

    /// Opens a saved scenario, dropping any unsaved edits to the open one.
    private func load(_ url: URL) {
        do {
            scenario = try CaseStore.load(url)
            dirty = false
            Self.rememberLast(url)
            centerOnTargets()
        } catch {
            lastSaveError = "Could not open scenario: \(error.localizedDescription)"
        }
    }

    func save() {
        #if DEBUG
        if StoreDemo.isOn { return }   // the demo scenario stays in memory
        #endif
        guard var s = scenario else { return }
        s.modified = Date()
        do {
            try CaseStore.save(s)
            Self.rememberLast(CaseStore.url(for: s))
            dirty = false
            lastSaveError = nil
        } catch {
            lastSaveError = error.localizedDescription
        }
    }

    func reload() {
        guard let s = scenario else { return }
        load(CaseStore.url(for: s))
    }

    /// Deletes a saved scenario. Deleting the open one closes it first, so autosave doesn't
    /// write it back.
    func deleteScenario(at url: URL) {
        if let s = scenario, CaseStore.url(for: s).standardizedFileURL == url.standardizedFileURL {
            clearScenario()
        }
        CaseStore.delete(url)
    }

    /// A scenario file opened from outside the app (Files, Mail, AirDrop) that would replace a
    /// saved scenario of the same case and name; ContentView asks what to do.
    var pendingImport: Scenario?

    /// Opens a .opensarp (or legacy .cansarp) file handed to the app. A file already in the app's
    /// Cases folder opens in place; any other is copied in, after asking if it would replace a
    /// saved scenario.
    func openExternal(_ url: URL) {
        if url.standardizedFileURL.path().hasPrefix(CaseStore.root.standardizedFileURL.path()) {
            open(CaseStore.migrateLegacyFile(url))
            return
        }
        do {
            let s = try CaseStore.loadExternal(url)
            if CaseStore.exists(s) { pendingImport = s } else { importScenario(s, replace: false, open: true) }
        } catch {
            lastSaveError = "Could not import scenario: \(error.localizedDescription)"
        }
    }

    /// Saves an imported scenario in the Cases folder: replacing the saved scenario of the same
    /// case and name, or as a copy under a new scenario name.
    func importScenario(_ imported: Scenario, replace: Bool, open openIt: Bool) {
        var s = imported
        if !replace { s = CaseStore.withUniqueName(s) }
        let url = CaseStore.url(for: s)
        let isOpen = scenario.map { CaseStore.url(for: $0).standardizedFileURL == url.standardizedFileURL } ?? false
        do {
            if isOpen { saveTask?.cancel() }
            try CaseStore.save(s)
            // Replacing the open scenario: its unsaved edits must not overwrite the import.
            if isOpen { load(url) } else if openIt { open(url) }
        } catch {
            lastSaveError = "Could not import scenario: \(error.localizedDescription)"
        }
    }

    private func scenarioChanged(from old: Scenario?) {
        if old != nil { dirty = true }
        if let old, let new = scenario, old.clock != new.clock, isOnlyClockChange(old, new),
           let tl = timeline, tl.contains(new.datumTime), tl.contains(new.clock) {
            // Time slider / clock arrows: the drifts already cover this time.
            clockMoved()
        } else {
            recompute()
        }
        // Autosave (CANSARP had an autosave manager) a couple of seconds after the last edit.
        saveTask?.cancel()
        guard scenario != nil, dirty else { return }
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private func isOnlyClockChange(_ old: Scenario, _ new: Scenario) -> Bool {
        var a = new
        a.clock = old.clock
        return a == old
    }

    // MARK: Calculation

    func recompute() {
        guard let s = scenario else {
            drift = [:]; monteCarlo = [:]; monteCarloFrames = [:]; probabilityGrid = nil; searchEffort = nil
            patternGeometry = [:]; pod = nil; plannedPOS = nil
            timeline = nil
            mcTask?.cancel(); posTask?.cancel()
            monteCarloProgress = nil; isComputingPOS = false
            renderVersion += 1
            return
        }
        let tl = Timeline.natural(for: s, extraHours: timelineExtraHours)
        timeline = tl
        if s.settings.driftModel.usesCANSARP {
            let out = DriftEngine.run(s, timeline: tl, coast: coast)
            drift = out.results
            forces = out.forces
            warnings = out.warnings
        } else {
            drift = [:]
            forces = DriftEngine.run(s, timeline: tl, coast: coast).forces
            warnings = []
        }
        var geo: [UUID: PatternGeometry] = [:], sw: [UUID: Double] = [:]
        for sru in s.srus where sru.visible {
            sw[sru.id] = PatternEngine.sweep(sru, settings: s.settings)
            geo[sru.id] = PatternEngine.geometry(for: sru, settings: s.settings)
        }
        patternGeometry = geo
        sweeps = sw
        pod = PODCalculator.compute(scenario: s, geometries: geo, sweeps: sw)
        updateMonteCarloFrames()
        renderVersion += 1
        scheduleMonteCarlo(s, timeline: tl)
    }

    /// The clock moved inside the calculated timeline: only the displayed state changes.
    private func clockMoved() {
        updateMonteCarloFrames()
        schedulePOS()
        renderVersion += 1
    }

    private func updateMonteCarloFrames() {
        guard let s = scenario, s.settings.driftModel.usesMonteCarlo else { monteCarloFrames = [:]; probabilityGrid = nil; return }
        var frames: [UUID: EnsembleFrame] = [:]
        for (id, r) in monteCarlo {
            if let f = EnsembleFrame(r, at: s.datumTime, effort: searchEffort, planned: previewPlannedSearches) { frames[id] = f }
        }
        monteCarloFrames = frames
        let active = Set(s.targets.filter { !$0.deactivated && !$0.reverseDrift }.map(\.id)).intersection(frames.keys)
        let priors = ObjectShares.priors(s, among: active)
        objectShares = ObjectShares(prior: priors, cumulativePOS: frames.mapValues(\.cumulativePOS))
        // The map also weighs in the planned searches flown so far (preview), objects included.
        let mapShares = frames.values.contains { $0.plannedApplied > 0 }
            ? ObjectShares(prior: priors, cumulativePOS: frames.mapValues(\.cumulativePOSWithPlanned)).posterior
            : objectShares.posterior
        probabilityGrid = ProbabilityGrid.build(frames.filter { active.contains($0.key) }.map(\.value),
                                                shares: mapShares, cellsAcross: s.settings.monteCarlo.gridCells)
    }

    private func scheduleMonteCarlo(_ s: Scenario, timeline tl: ClosedRange<Date>) {
        mcTask?.cancel()
        mcGeneration += 1
        guard s.settings.driftModel.usesMonteCarlo, !s.targets.isEmpty else {
            monteCarlo = [:]; monteCarloFrames = [:]; probabilityGrid = nil; searchEffort = nil; plannedPOS = nil
            monteCarloProgress = nil
            posTask?.cancel()
            isComputingPOS = false
            return
        }
        monteCarloProgress = 0
        let coast = coast, geo = patternGeometry, generation = mcGeneration
        mcTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(250))   // debounce typing
            guard !Task.isCancelled else { return }
            let report: @Sendable (Double) -> Void = { [weak self] p in
                guard let model = self else { return }
                Task { @MainActor in
                    guard model.mcGeneration == generation, model.monteCarloProgress != nil else { return }
                    model.monteCarloProgress = p
                }
            }
            // Cancelling this task stops the engine too, rather than leaving a superseded
            // ensemble (thousands of particles, hundreds of snapshots) running alongside the new one.
            let job = Task.detached(priority: .userInitiated) { () -> ([UUID: MonteCarloEngine.Result], SearchEffort)? in
                let r = MonteCarloEngine.run(s, timeline: tl, coast: coast, progress: report)
                guard !Task.isCancelled else { return nil }
                return (r, SearchEffort.compute(scenario: s, ensembles: r, geometries: geo))
            }
            let out = await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() }
            guard !Task.isCancelled, let out, let self else { return }
            self.monteCarlo = out.0
            self.searchEffort = out.1
            self.monteCarloProgress = nil
            self.updateMonteCarloFrames()
            self.schedulePOS()
            self.renderVersion += 1
            #if DEBUG
            if StoreDemo.isOn { self.centerOnTargets() }   // frame the cloud too
            #endif
        }
    }

    /// Probability of success of the planned searches (visible SRUs, each flying its track
    /// from its search start) against the drifting, search-weighted particles.
    private func schedulePOS() {
        posTask?.cancel()
        guard let s = scenario, !monteCarlo.isEmpty, s.srus.contains(where: \.visible) else {
            plannedPOS = nil; isComputingPOS = false; return
        }
        let ensembles = monteCarlo, effort = searchEffort, geo = patternGeometry
        isComputingPOS = true
        posTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let pos = await Task.detached(priority: .userInitiated) {
                PlannedPOS.compute(scenario: s, ensembles: ensembles, effort: effort, geometries: geo)
            }.value
            guard !Task.isCancelled, let self else { return }
            self.plannedPOS = pos
            self.isComputingPOS = false
        }
    }

    // MARK: Searches

    /// Records the SRU's planned search as carried out without success: a frozen copy of the
    /// SRU, its track as drawn and the current on-scene conditions.
    func recordSearch(sruID: UUID) {
        guard let s = scenario, let sru = s.srus.first(where: { $0.id == sruID }),
              let g = patternGeometry[sruID], g.track.count >= 2 else { return }
        var frozen = sru
        frozen.pattern = PatternEngine.effectivePattern(sru, settings: s.settings)
        frozen.pattern.autoSize = false
        let c = CompletedSearch(sru: frozen, start: sru.plannedStart(in: s), track: g.track,
                                visibilityNM: s.settings.visibilityNM, seaStateFeet: s.settings.seaStateFeet)
        var next = scenario!
        next.searches.append(c)
        // The SRU's next search follows this one: move the pattern for it and it plays on
        // the time slider after the recorded one.
        if let i = next.srus.firstIndex(where: { $0.id == sruID }) { next.srus[i].searchStart = c.end }
        scenario = next
        selectedSearchID = c.id
    }

    /// End of the latest recorded search by this SRU, if its planned search would start
    /// before then (overlapping the search already done).
    func overlappingRecordedEnd(for sruID: UUID) -> Date? {
        guard let s = scenario, let sru = s.srus.first(where: { $0.id == sruID }),
              let end = s.searches.filter({ $0.sru.id == sruID }).map(\.end).max() else { return nil }
        return sru.plannedStart(in: s) < end && recordedSearch(for: sruID) == nil ? end : nil
    }

    /// The recorded search made from this SRU's current plan, if any.
    func recordedSearch(for sruID: UUID) -> CompletedSearch? {
        guard let s = scenario, let sru = s.srus.first(where: { $0.id == sruID }) else { return nil }
        let start = sru.plannedStart(in: s)
        return s.searches.first { $0.sru.id == sruID && abs($0.start.timeIntervalSince(start)) < 60 }
    }

    // MARK: Open data

    /// Fetches open-data winds and/or currents for the whole timeline over an area that
    /// follows the drift: the first request covers the targets; after each pass the drift is
    /// re-run with the new data and, if the drift envelope (tracks plus probable error)
    /// leaves the area, the area is enlarged and fetched again (up to four passes).
    /// Replaces earlier open-data values; hand-entered observations are kept.
    func fetchOpenData(wind windModel: OpenDataSource.WindModel?, currents source: OpenDataSource.CurrentSource?,
                       progress: ((String) -> Void)? = nil) async throws -> String {
        let currents = source != nil
        guard var s = scenario, !s.targets.isEmpty else { return "Add a target first." }
        let tl = Timeline.natural(for: s, extraHours: timelineExtraHours)
        let seeds = s.targets.filter { !$0.deactivated }.flatMap { [$0.position] + ($0.releaseEnd.map { [$0] } ?? []) } + s.searchPolygon
        var box = OpenDataSource.Box(around: seeds, marginNM: 12)
        var winds: [EnvObservation] = [], curr: [EnvObservation] = []
        var pass = 0
        let isOpen: (EnvObservation) -> Bool = { $0.isOpenData }
        while true {
            pass += 1
            progress?("Pass \(pass): fetching \(Int(box.widthNM.rounded())) × \(Int(box.heightNM.rounded())) NM…")
            let req = OpenDataSource.Request(box: box, start: tl.lowerBound.addingTimeInterval(-3600), end: tl.upperBound.addingTimeInterval(3600))
            async let w: [EnvObservation] = windModel == nil ? [] : OpenDataSource.fetchWind(req, model: windModel!)
            async let c: [EnvObservation] = currents
                ? OpenDataSource.fetchCurrents(req, removeWaveDrift: source!.removesWaveDrift) : []
            (winds, curr) = try await (w, c)
            if windModel != nil { s.winds = s.winds.filter { !isOpen($0) } + winds }
            if currents { s.currents = s.currents.filter { !isOpen($0) } + curr }
            // Where does the drift go with this data?
            let out = DriftEngine.run(s, timeline: tl, coast: coast)
            var pts: [GeoPoint] = []
            for (id, d) in out.results {
                // The probable error radius already includes the initial position error.
                _ = id
                for step in d.steps {
                    for i in step.positions.indices {
                        let r = d.errorRadius(particle: i, in: step, settings: s.settings, navError: navError)
                        pts.append(step.positions[i].displaced(east: r, north: r))
                        pts.append(step.positions[i].displaced(east: -r, north: -r))
                    }
                }
            }
            let need = OpenDataSource.Box(around: pts, marginNM: 8)
            if pts.isEmpty || box.contains(need) || pass >= 4 { break }
            box = box.union(need)
        }
        // CIOPS-East over the final area; Open-Meteo stays for the hours it does not cover.
        var ciopsNote = ""
        if source == .ciopsEast {
            if !OpenDataSource.ciopsCovers(box) {
                ciopsNote = " CIOPS-East does not cover this area: Open-Meteo currents (wave drift removed) used."
            } else {
                progress?("CIOPS-East: checking available runs…")
                let (obs, span) = try await OpenDataSource.fetchCIOPS(box: box, start: tl.lowerBound.addingTimeInterval(-3600),
                                                                      end: tl.upperBound.addingTimeInterval(3600), coast: Coastline.shared,
                                                                      progress: progress)
                if let span, !obs.isEmpty {
                    curr = curr.filter { !span.contains($0.time) } + obs
                    s.currents = s.currents.filter { !isOpen($0) } + curr
                    let stations = Set(obs.map(\.station)).count
                    ciopsNote = " CIOPS-East \(span.lowerBound.zulu) – \(span.upperBound.zulu) at \(stations) points"
                        + (span.lowerBound > tl.lowerBound ? "; Open-Meteo before that." : ".")
                } else {
                    ciopsNote = " CIOPS-East has no run covering this period (GeoMet keeps about a day of past runs): Open-Meteo currents used."
                }
            }
        }
        // Closed, or another scenario opened, while the data was downloading.
        guard scenario?.id == s.id else { return "The scenario was closed before the data arrived: nothing was loaded." }
        scenario = s
        let parts = [windModel == nil ? nil : "\(winds.count) wind", currents ? "\(curr.count) current" : nil].compactMap { $0 }
        if winds.isEmpty && curr.isEmpty {
            return "No data returned (points may be over land or outside the model period)."
        }
        return "Loaded \(parts.joined(separator: " and ")) values (hourly) over \(Int(box.widthNM.rounded())) × \(Int(box.heightNM.rounded())) NM, \(tl.lowerBound.zulu) – \(tl.upperBound.zulu)" + (pass > 1 ? ", area extended \(pass - 1)× to follow the drift." : ".") + ciopsNote
    }

    /// Redraws the map from the model (e.g. to put back a pin whose drag was cancelled).
    func refreshMap() { renderVersion += 1 }

    /// Largest SRU navigation error Y (metres), used in the datum error.
    var navError: Double {
        Units.metres(nm: scenario?.srus.map(\.navErrorNM).max() ?? 0)
    }

    // MARK: Map helpers

    func handleTap(_ p: GeoPoint) {
        lastPicked = p
        switch tool {
        case .pan: break
        case .linearRuler: rulerPoints.append(p)
        case .radialRuler:
            if radialCentre == nil || radialEdge != nil { radialCentre = p; radialEdge = nil } else { radialEdge = p }
        case .pick(let target):
            apply(pick: target, p)
            if !target.isContinuous { tool = .pan }
        }
    }

    private func apply(pick: PickTarget, _ p: GeoPoint) {
        // These two work with no scenario open (the wizard has not created its own yet).
        switch pick {
        case .wizardLKP:
            wizard.lkp = p
            showWizard = true
            return
        case .goTo:
            go(to: p)
            return
        default: break
        }
        guard scenario != nil else { return }
        switch pick {
        case .targetPosition(let id): updateTarget(id) { $0.position = p }
        case .targetReleaseEnd(let id): updateTarget(id) { $0.releaseEnd = p }
        case .marker(let id):
            if let i = scenario!.markers.firstIndex(where: { $0.id == id }) { scenario!.markers[i].position = p }
        case .newMarker: addMarker(at: p)
        case .csp(let id): updateSRU(id) { $0.pattern.csp = p }
        case .customTrack(let id): updateSRU(id) {
            if $0.pattern.customPoints.isEmpty { $0.pattern.csp = p }
            $0.pattern.customPoints.append(p)
            $0.pattern.autoSize = false
        }
        case .sruStart(let id): updateSRU(id) { $0.startPoint = p }
        case .sruRecovery(let id): updateSRU(id) { $0.recoveryPoint = p }
        case .polygon: scenario!.searchPolygon.append(p)
        case .waypoints: scenario!.waypoints.points.append(p)
        case .windObservation(let id): moveStation(\.winds, id, to: p)
        case .currentObservation(let id): moveStation(\.currents, id, to: p)
        case .newTarget: addTarget(at: p)
        case .newSRU: addSRU(csp: p)
        case .newWindObservation: addObservation(.wind, at: p)
        case .newCurrentObservation: addObservation(.current, at: p)
        case .wizardLKP, .goTo: break   // handled above
        }
    }

    /// Leaves pick mode; a pick started from the wizard returns to it.
    func cancelPick() {
        if tool == .pick(.wizardLKP) { showWizard = true }
        tool = .pan
    }

    // MARK: Map objects

    /// Opens the manager for a tapped map object with that object selected.
    func inspect(_ kind: PinKind) {
        switch kind {
        case .target(let id), .datum(let id), .monteCarloCentroid(let id):
            selectedTargetID = id; manager = .targets
        case .csp(let id), .sruStart(let id), .sruRecovery(let id), .customTrackPoint(let id, _), .pattern(let id),
             .patternHandle(let id, _):
            selectedSRUID = id; manager = .srus
        case .marker(let id): selectedMarkerID = id; manager = .markers
        case .polygonVertex, .polygon: manager = .polygon
        case .waypoint: manager = .waypoints
        case .wind(let id): selectedObservationID = id; manager = .wind
        case .current(let id): selectedObservationID = id; manager = .currents
        case .search(let id): selectedSearchID = id; manager = .searches
        case .ruler, .label: break
        }
    }

    /// Whether this object's properties are the ones open in the inspector.
    func isInspected(_ kind: PinKind) -> Bool {
        switch kind {
        case .target(let id), .datum(let id), .monteCarloCentroid(let id):
            manager == .targets && selectedTargetID == id
        case .csp(let id), .sruStart(let id), .sruRecovery(let id), .customTrackPoint(let id, _), .pattern(let id),
             .patternHandle(let id, _):
            manager == .srus && selectedSRUID == id
        case .marker(let id): manager == .markers && selectedMarkerID == id
        case .polygonVertex, .polygon: manager == .polygon
        case .waypoint: manager == .waypoints
        case .wind(let id): manager == .wind && selectedObservationID == id
        case .current(let id): manager == .currents && selectedObservationID == id
        case .search(let id): manager == .searches && selectedSearchID == id
        case .ruler, .label: false
        }
    }

    /// Moves a map object to a new position (end of a drag).
    func move(_ kind: PinKind, to p: GeoPoint) {
        guard scenario != nil else { return }
        switch kind {
        case .target(let id): updateTarget(id) { $0.position = p }
        case .marker(let id):
            if let i = scenario!.markers.firstIndex(where: { $0.id == id }) { scenario!.markers[i].position = p }
        case .polygonVertex(let i): if i < scenario!.searchPolygon.count { scenario!.searchPolygon[i] = p }
        case .waypoint(let i): if i < scenario!.waypoints.points.count { scenario!.waypoints.points[i] = p }
        case .csp(let id):
            updateSRU(id) { sru in
                if sru.pattern.type == .customTrack, !sru.pattern.customPoints.isEmpty {
                    // Move the whole track line with its CSP.
                    let old = sru.pattern.csp
                    sru.pattern.customPoints = sru.pattern.customPoints.map {
                        let v = $0.localXY(from: old)
                        return GeoPoint.fromLocal(x: v.x, y: v.y, origin: p)
                    }
                }
                sru.pattern.csp = p
            }
        case .customTrackPoint(let id, let i):
            updateSRU(id) { if i < $0.pattern.customPoints.count { $0.pattern.customPoints[i] = p } }
        case .sruStart(let id): updateSRU(id) { $0.startPoint = p }
        case .sruRecovery(let id): updateSRU(id) { $0.recoveryPoint = p }
        case .wind(let id): moveStation(\.winds, id, to: p)
        case .current(let id): moveStation(\.currents, id, to: p)
        case .ruler(let i):
            if i >= 0, i < rulerPoints.count { rulerPoints[i] = p } else if i == -1 { radialCentre = p }
        case .patternHandle(let id, _):
            guard let np = patternPreview(kind, at: p) else { return }
            updateSRU(id) { $0.pattern = np }
            dragInfo = nil
        default: return
        }
        inspectIfOpen(kind)
    }

    /// Moving an observation moves every observation of its station (series).
    func moveStation(_ list: WritableKeyPath<Scenario, [EnvObservation]>, _ id: UUID, to p: GeoPoint) {
        guard let o = scenario?[keyPath: list].first(where: { $0.id == id }) else { return }
        let key = o.seriesKey
        for i in scenario![keyPath: list].indices where scenario![keyPath: list][i].seriesKey == key {
            scenario![keyPath: list][i].position = p
        }
    }

    /// Keeps the open manager in step with the object that was just dragged.
    private func inspectIfOpen(_ kind: PinKind) {
        if manager != nil { inspect(kind) } else {
            switch kind {
            case .target(let id): selectedTargetID = id
            case .csp(let id), .customTrackPoint(let id, _), .sruStart(let id), .sruRecovery(let id), .patternHandle(let id, _):
                selectedSRUID = id
            case .marker(let id): selectedMarkerID = id
            default: break
            }
        }
    }

    /// The pattern that dragging a pattern handle (or the CSP) to `p` would give, for the live
    /// preview and the readout. Nil for other objects.
    func patternPreview(_ kind: PinKind, at p: GeoPoint) -> SearchPattern? {
        guard let s = scenario else { return nil }
        switch kind {
        case .patternHandle(let id, let h):
            guard let sru = s.srus.first(where: { $0.id == id }), let w = sweeps[id] else { return nil }
            let np = PatternEngine.edited(PatternEngine.effectivePattern(sru, settings: s.settings), handle: h, to: p, sweep: w)
            dragInfo = "\(sru.name): " + PatternEngine.summary(np, sweep: w)
            return np
        case .csp(let id):
            guard let sru = s.srus.first(where: { $0.id == id }), sru.pattern.type != .customTrack else { return nil }
            var np = PatternEngine.effectivePattern(sru, settings: s.settings)
            np.csp = p
            return np
        default: return nil
        }
    }

    func canDelete(_ kind: PinKind) -> Bool {
        switch kind {
        case .target, .marker, .polygonVertex, .waypoint, .customTrackPoint, .wind, .current, .csp, .pattern, .search: true
        default: false
        }
    }

    func delete(_ kind: PinKind) {
        guard scenario != nil else { return }
        switch kind {
        case .target(let id): scenario!.targets.removeAll { $0.id == id }
        case .marker(let id): scenario!.markers.removeAll { $0.id == id }
        case .polygonVertex(let i): if i < scenario!.searchPolygon.count { scenario!.searchPolygon.remove(at: i) }
        case .waypoint(let i): if i < scenario!.waypoints.points.count { scenario!.waypoints.points.remove(at: i) }
        case .customTrackPoint(let id, let i): updateSRU(id) { if i < $0.pattern.customPoints.count { $0.pattern.customPoints.remove(at: i) } }
        case .csp(let id), .pattern(let id): scenario!.srus.removeAll { $0.id == id }
        // A map arrow is a station: deleting it deletes the station's whole series.
        case .wind(let id):
            if let k = scenario!.winds.first(where: { $0.id == id })?.seriesKey { scenario!.winds.removeAll { $0.seriesKey == k } }
        case .current(let id):
            if let k = scenario!.currents.first(where: { $0.id == id })?.seriesKey { scenario!.currents.removeAll { $0.seriesKey == k } }
        case .search(let id): scenario!.searches.removeAll { $0.id == id }
        default: break
        }
    }

    // MARK: Adding objects at a position

    func addTarget(at p: GeoPoint) {
        guard let s = scenario else { return }
        let t = Target(type: 0, position: p, time: s.clock, color: Catalog.palette[s.targets.count % 8])
        scenario!.targets.append(t)
        selectedTargetID = t.id
        manager = .targets
    }

    /// New SRU: parallel track, searching for the first target, CSP at the first datum (as
    /// CANSARP) unless a position is given.
    func addSRU(csp: GeoPoint? = nil) {
        guard let s = scenario else { return }
        let firstTarget = s.targets.first
        let at = csp ?? firstTarget.flatMap { drift[$0.id]?.datum(at: s.datumTime) ?? monteCarloFrames[$0.id]?.centroid } ?? mapCentre
        let sru = SRU(name: "SRU-\(s.srus.count + 1)", color: Catalog.palette[(s.srus.count + 7) % Catalog.palette.count],
                      sruType: 16, searchTarget: firstTarget?.type ?? 0, searchNumber: s.settings.searchNumber,
                      pattern: SearchPattern(csp: at))
        scenario!.srus.append(sru)
        selectedSRUID = sru.id
        manager = .srus
    }

    func addObservation(_ kind: ObservationKind, at p: GeoPoint) {
        guard let s = scenario else { return }
        let o = EnvObservation(station: EnvObservation.newStationName(among: kind == .wind ? s.winds : s.currents),
                               position: p, time: s.clock,
                               speedKnots: kind == .wind ? 15 : 0.5, directionDeg: kind == .wind ? 270 : 90)
        if kind == .wind { scenario!.winds.append(o) } else { scenario!.currents.append(o) }
        selectedObservationID = o.id
        manager = kind == .wind ? .wind : .currents
    }

    func updateTarget(_ id: UUID, _ f: (inout Target) -> Void) {
        guard let i = scenario?.targets.firstIndex(where: { $0.id == id }) else { return }
        f(&scenario!.targets[i])
    }

    func updateSRU(_ id: UUID, _ f: (inout SRU) -> Void) {
        guard let i = scenario?.srus.firstIndex(where: { $0.id == id }) else { return }
        f(&scenario!.srus[i])
    }

    var mapCentre: GeoPoint {
        if let r = visibleRegion { return GeoPoint(r.center) }
        return GeoPoint(lat: 44.65, lon: -63.57)
    }

    func addMarker(at p: GeoPoint) {
        guard scenario != nil else { return }
        let n = scenario!.markers.count + 1
        let m = Marker(label: "M\(n)", position: p)
        scenario!.markers.append(m)
        selectedMarkerID = m.id
        manager = .markers
    }

    func go(to p: GeoPoint, spanNM: Double? = nil) {
        let span = (spanNM ?? max(5, (visibleRegion?.span.latitudeDelta ?? 0.5) * 60)) / 60
        regionRequest = MKCoordinateRegion(center: p.coordinate,
                                           span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span / max(0.2, cos(p.lat * .pi / 180))))
    }

    /// "Center on Targets": fit the view to targets, drifts and patterns.
    func centerOnTargets() {
        guard let s = scenario else { return }
        var pts: [GeoPoint] = s.targets.map(\.position)
        for d in drift.values { pts += d.state(at: s.datumTime)?.positions ?? [] }
        for m in monteCarloFrames.values { pts += m.hull }
        for g in patternGeometry.values { pts += g.outline + g.track }
        pts += s.searchPolygon + s.markers.map(\.position)
        fit(pts)
    }

    func fit(_ pts: [GeoPoint]) {
        guard let minLat = pts.map(\.lat).min(), let maxLat = pts.map(\.lat).max(),
              let minLon = pts.map(\.lon).min(), let maxLon = pts.map(\.lon).max() else { return }
        let c = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
        regionRequest = MKCoordinateRegion(center: c, span: MKCoordinateSpan(latitudeDelta: max(0.05, (maxLat - minLat) * 1.4),
                                                                             longitudeDelta: max(0.05, (maxLon - minLon) * 1.4)))
    }

    func zoom(_ factor: Double) {
        guard let r = visibleRegion else { return }
        regionRequest = MKCoordinateRegion(center: r.center,
                                           span: MKCoordinateSpan(latitudeDelta: min(170, r.span.latitudeDelta * factor),
                                                                  longitudeDelta: min(350, r.span.longitudeDelta * factor)))
    }

    func stepClock(_ sign: Double) {
        guard scenario != nil else { return }
        scenario!.clock = scenario!.clock.addingTimeInterval(sign * clockIncrementMinutes * 60)
    }

    func setClockToNow() {
        guard scenario != nil else { return }
        let c = Calendar.utc.dateComponents([.year, .month, .day, .hour, .minute], from: Date())
        scenario!.clock = Calendar.utc.date(from: c) ?? Date()
    }
}
