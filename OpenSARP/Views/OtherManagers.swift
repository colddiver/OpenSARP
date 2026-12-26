import SwiftUI
import UniformTypeIdentifiers
import MapKit

// MARK: - Wind / Current managers

enum ObservationKind { case wind, current }

struct ObservationManagerView: View {
    @Environment(AppModel.self) private var model
    var kind: ObservationKind
    @State private var windModel: OpenDataSource.WindModel = .gem
    @State private var currentSource: OpenDataSource.CurrentSource = .ciopsEast
    @State private var gridSize = 3
    @State private var radiusNM: Double = 20
    @State private var fetching = false
    @State private var message: String?
    @State private var replace = true
    @State private var followDrift = true
    @State private var importingSLDMB = false

    private var list: [EnvObservation] { (kind == .wind ? model.scenario?.winds : model.scenario?.currents) ?? [] }

    var body: some View {
        Form {
            Section {
                if kind == .wind {
                    Picker("Model", selection: $windModel) {
                        ForEach(OpenDataSource.WindModel.allCases) { Text($0.name).tag($0) }
                    }
                } else {
                    Picker("Currents", selection: $currentSource) {
                        ForEach(OpenDataSource.CurrentSource.allCases) { Text($0.name).tag($0) }
                    }
                }
                Toggle("Follow the drift", isOn: $followDrift)
                if !followDrift {
                    Stepper("Grid: \(gridSize) × \(gridSize) points", value: $gridSize, in: 1...9)
                    NumberField(title: "Half-width", value: $radiusNM, unit: "NM", digits: 0)
                    Toggle("Replace earlier open-data values", isOn: $replace)
                }
                Button {
                    Task { await fetch(both: false) }
                } label: {
                    HStack {
                        Label(kind == .wind ? "Fetch winds" : "Fetch currents", systemImage: "icloud.and.arrow.down")
                        if fetching { Spacer(); ProgressView() }
                    }
                }
                .disabled(fetching || model.scenario?.targets.isEmpty != false)
                if followDrift {
                    Button {
                        Task { await fetch(both: true) }
                    } label: {
                        Label("Fetch winds and currents", systemImage: "icloud.and.arrow.down.fill")
                    }
                    .disabled(fetching || model.scenario?.targets.isEmpty != false)
                }
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            } header: { Text("Open data") } footer: {
                Text(LocalizedStringKey((kind == .wind
                     ? "Hourly 10 m winds from Open-Meteo"
                     : currentNote)
                    + " for the whole timeline (LKP to the end of the time slider). "
                    + (followDrift
                       ? "The area starts around the targets and grows, pass by pass, until it covers where the drift and its probable error go; points are about 6 NM apart. Fetch both together so each pass uses the new winds and currents."
                       : "Sampled on a fixed square grid around the targets.")
                    + " Check against on-scene observations.\n\n" + Attribution.openMeteo + ". " + Attribution.openMeteoChanges
                    + (kind == .current && currentSource == .ciopsEast ? "\n\n" + Attribution.eccc + "." : "")))
            }

            Section {
                let isSLDMB: (EnvObservation) -> Bool = { kind == .current && $0.station.hasPrefix("SLDMB ") }
                let grouped = Dictionary(grouping: list.filter { !isSLDMB($0) }, by: \.seriesKey)
                // An imported SLDMB track is one station per segment (as CANSARP); list it by buoy.
                let buoys = Dictionary(grouping: list.filter(isSLDMB), by: \.station)
                ForEach(buoys.keys.sorted(), id: \.self) { name in
                    let obs = buoys[name]!.sorted { $0.time < $1.time }
                    let on = obs.count { $0.isActive }
                    DisclosureGroup {
                        Toggle("Use this buoy", isOn: Binding(get: { on > 0 }, set: { use in
                            for i in model.openScenario.currents.indices where model.openScenario.currents[i].station == name {
                                model.openScenario.currents[i].active = use ? nil : false
                            }
                        }))
                        Button("Delete this buoy's currents", role: .destructive) { remove { $0.station == name } }
                        ForEach(obs) { o in
                            HStack {
                                Button { model.selectedObservationID = o.id } label: {
                                    HStack {
                                        Text(o.time.zulu).monospacedDigit()
                                        Spacer()
                                        Text(String(format: "%03.0f° %.1f kn", o.directionDeg, o.speedKnots)).monospacedDigit()
                                        if model.selectedObservationID == o.id { Image(systemName: "checkmark") }
                                    }
                                }
                                .foregroundStyle(o.isActive ? .primary : .secondary)
                                Toggle("Use", isOn: Binding(get: { o.isActive }, set: { use in
                                    if let i = model.openScenario.currents.firstIndex(where: { $0.id == o.id }) {
                                        model.openScenario.currents[i].active = use ? nil : false
                                    }
                                })).labelsHidden()
                            }
                        }
                    } label: {
                        HStack {
                            Text("\(name) (\(obs.count))")
                            Text("measured").font(.caption).foregroundStyle(.secondary)
                            if on < obs.count { Text(on == 0 ? "off" : "\(obs.count - on) off").font(.caption).foregroundStyle(.orange) }
                        }
                        .foregroundStyle(on > 0 ? .primary : .secondary)
                    }
                }
                ForEach(grouped.keys.sorted(), id: \.self) { key in
                    let first = grouped[key]![0]
                    let name = first.station.isEmpty ? "Unnamed" : first.station
                    DisclosureGroup {
                        if !first.isOpenData {
                            Toggle("Use this station", isOn: Binding(get: { first.isActive },
                                                                     set: { on in updateSeries(key) { $0.active = on ? nil : false } }))
                        }
                        ForEach(grouped[key]!.sorted { $0.time < $1.time }) { o in
                            Button { model.selectedObservationID = o.id } label: {
                                HStack {
                                    Text(o.time.zulu).monospacedDigit()
                                    Spacer()
                                    Text(String(format: "%03.0f° %.1f kn", o.directionDeg, o.speedKnots)).monospacedDigit()
                                    if model.selectedObservationID == o.id { Image(systemName: "checkmark") }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    } label: {
                        HStack {
                            Text("\(name) (\(grouped[key]!.count))")
                            if kind == .current && first.isMeasured { Text("measured").font(.caption).foregroundStyle(.secondary) }
                            if !first.isActive { Text("off").font(.caption).foregroundStyle(.orange) }
                        }
                        .foregroundStyle(first.isActive ? .primary : .secondary)
                    }
                }
                HStack {
                    Menu("Add observation") {
                        Button { model.tool = .pick(kind == .wind ? .newWindObservation : .newCurrentObservation) } label: {
                            Label("Tap position on map", systemImage: "hand.tap")
                        }
                        Button { add() } label: { Label("At first target", systemImage: "scope") }
                        if kind == .current {
                            Button { importingSLDMB = true } label: { Label("Import SLDMB track…", systemImage: "square.and.arrow.down") }
                        }
                    }
                    Spacer()
                    Button("Delete", role: .destructive) { remove { $0.id == model.selectedObservationID } }.disabled(model.selectedObservationID == nil)
                    Spacer()
                    Menu("Stations") {
                        Button("Turn all on") { updateAll { $0.active = nil } }
                        Button("Turn all off") { updateAll { $0.active = false } }
                    }
                    Spacer()
                    Menu("Clear") {
                        Button("Open-data values", role: .destructive) { remove { $0.isOpenData } }
                        Button("All", role: .destructive) { remove { _ in true } }
                    }
                }
                .buttonStyle(.borderless)
            } header: {
                Text(kind == .wind ? "Wind observations (direction FROM)" : "Current observations (set, direction TOWARDS)")
            } footer: {
                Text(kind == .wind
                     ? "A station is a name at a position: observations with the same name and position form one time series. A station applies within its range of influence (default 100 NM) and up to its time range (default 3 h) before, after and across gaps in its record; \"Hold last observation beyond record\" (Scenario settings) keeps the last value. Values are interpolated in time at each station and, in space, by inverse distance squared from the nearest station in each octant (open-data grids: the four nearest points). Turn stations off rather than deleting them."
                     : "A station is a name at a position: observations with the same name and position form one time series. A station applies within its range of influence (default 10 NM) and time range (default 3 h). Precedence, as in CANSARP: measured currents, then model currents (open data, which already include the wind-driven current), then subjective currents, each where it has data. A subjective current replaces the wind current unless \"Add wind current to subjective\" is on: leave it off when the value is the total water current, turn it on for chart or table values. Turn stations off rather than deleting them.")
            }

            if let id = model.selectedObservationID, let i = list.firstIndex(where: { $0.id == id }) {
                Section("Observation") {
                    let b = binding(i)
                    // Renaming renames the whole station, so its series stays together.
                    TextField("Station", text: Binding(get: { b.wrappedValue.station },
                                                       set: { name in updateSeries(list[i].seriesKey) { $0.station = name } }))
                    ZuluDatePicker(title: "Time (GMT)", date: b.time)
                    PositionField(title: "Position",
                                  point: Binding(get: { b.wrappedValue.position },
                                                 set: { model.moveStation(kind == .wind ? \.winds : \.currents, id, to: $0) }),
                                  pick: kind == .wind ? .windObservation(id) : .currentObservation(id))
                    NumberField(title: "Speed", value: b.speedKnots, unit: "kn", digits: 1)
                    NumberField(title: kind == .wind ? "Direction from" : "Direction towards", value: b.directionDeg, unit: "°T", digits: 0)
                    Button {
                        addNextTime(after: list[i])
                    } label: { Label("Add a later time at this station", systemImage: "plus.circle") }
                }
                if !list[i].isOpenData {
                    let o = list[i], key = o.seriesKey
                    Section {
                        if kind == .current {
                            Picker("Type", selection: Binding(get: { o.isMeasured },
                                                              set: { m in updateSeries(key) { $0.measured = m ? true : nil } })) {
                                Text("Subjective").tag(false)
                                Text("Measured").tag(true)
                            }
                        }
                        NumberField(title: "Range of influence",
                                    value: Binding(get: { o.rangeNM ?? EnvObservation.defaultRangeNM(wind: kind == .wind) },
                                                   set: { v in updateSeries(key) { $0.rangeNM = v } }),
                                    unit: "NM", digits: 0)
                        NumberField(title: "Time range",
                                    value: Binding(get: { o.timeRangeHours ?? EnvObservation.defaultTimeRangeHours },
                                                   set: { v in updateSeries(key) { $0.timeRangeHours = v } }),
                                    unit: "h", digits: 1)
                    } header: { Text("Station \(o.station)") } footer: {
                        Text(kind == .current
                             ? "Measured: worked out on scene from the drift of a datum marker buoy or debris; it overrides model and subjective currents. Subjective: estimated, or from charts and tables. Applies to every observation of this station."
                             : "A small range can leave the drift without wind between stations. Applies to every observation of this station.")
                    }
                }
            }
        }
        .onAppear {
            if let s = model.scenario { radiusNM = (OpenDataSource.defaultRequest(for: s).box.heightNM / 2).rounded() }
        }
        .fileImporter(isPresented: $importingSLDMB, allowedContentTypes: [.commaSeparatedText, .plainText, .text, .data]) { r in
            guard case .success(let url) = r else { return }
            importSLDMB(url)
        }
    }

    /// SLDMB track → measured current stations (one per pair of fixes, as CANSARP).
    private func importSLDMB(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            message = "Could not read \(url.lastPathComponent)."
            return
        }
        let (id, fixes) = SLDMB.parse(text)
        let name = id ?? url.deletingPathExtension().lastPathComponent
        let (obs, skipped) = SLDMB.currents(fixes, id: name)
        guard !obs.isEmpty else {
            message = "No SLDMB currents in \(url.lastPathComponent): \(fixes.count) fixes read. Each line needs a UTC date-time (YYYY-MM-DD HH:MM) and latitude and longitude in decimal degrees."
            return
        }
        // Re-importing the same buoy replaces its earlier stations.
        model.openScenario.currents.removeAll { $0.station == "SLDMB \(name)" }
        model.openScenario.currents += obs
        message = "SLDMB \(name): \(obs.count) measured currents from \(fixes.count) fixes, \(fixes.first!.time.zulu) – \(fixes.last!.time.zulu)"
            + (skipped > 0 ? "; \(skipped) segments skipped (under a minute apart or over \(Int(SLDMB.maxSpeedKnots)) kn)." : ".")
    }

    private var currentNote: String {
        switch currentSource {
        case .ciopsEast:
            "Hourly 0.5 m currents with tides from ECCC's CIOPS-East (2 km; Gulf of St. Lawrence to the Gulf of Maine), where and when GeoMet has them (about the last day and 48 h ahead), Open-Meteo (wave drift removed) for other hours. Not an official ECCC product. Needs \"Follow the drift\"."
        case .openMeteo:
            "Hourly surface currents from the Open-Meteo Marine API (Mercator SMOC, 8 km: tides and wave (Stokes) drift included; leeway coefficients are classically measured without wave drift)"
        case .openMeteoNoWaves:
            "Hourly surface currents from the Open-Meteo Marine API (Mercator SMOC, 8 km, tides included) with an estimate of the wave (Stokes) drift removed, as OpenDrift's Leeway model assumes"
        }
    }

    private func binding(_ i: Int) -> Binding<EnvObservation> {
        Binding(get: { kind == .wind ? model.openScenario.winds[i] : model.openScenario.currents[i] },
                set: { if kind == .wind { model.openScenario.winds[i] = $0 } else { model.openScenario.currents[i] = $0 } })
    }

    private func add() {
        guard let s = model.scenario else { return }
        let pos = s.targets.first?.position ?? model.mapCentre
        let o = EnvObservation(station: EnvObservation.newStationName(among: list), position: pos, time: s.clock, speedKnots: kind == .wind ? 15 : 0.5, directionDeg: kind == .wind ? 270 : 90)
        if kind == .wind { model.openScenario.winds.append(o) } else { model.openScenario.currents.append(o) }
        model.selectedObservationID = o.id
    }

    /// Next observation of the same series (same station and position), an hour after the
    /// series' last one, or at the scenario clock if that is later.
    private func addNextTime(after o: EnvObservation) {
        guard let s = model.scenario else { return }
        let last = list.filter { $0.seriesKey == o.seriesKey }.map(\.time).max() ?? o.time
        var n = o
        n.id = UUID()
        n.time = max(last.addingTimeInterval(3600), s.clock)
        if kind == .wind { model.openScenario.winds.append(n) } else { model.openScenario.currents.append(n) }
        model.selectedObservationID = n.id
    }

    /// Applies a change to every observation of a series (station and position).
    private func updateSeries(_ key: String, _ change: (inout EnvObservation) -> Void) {
        updateAll { if $0.seriesKey == key { change(&$0) } }
    }

    /// Applies a change to every hand-entered observation of this kind.
    private func updateAll(_ change: (inout EnvObservation) -> Void) {
        func apply(_ list: inout [EnvObservation]) {
            for i in list.indices where !list[i].isOpenData { change(&list[i]) }
        }
        if kind == .wind { apply(&model.openScenario.winds) } else { apply(&model.openScenario.currents) }
    }

    private func remove(_ f: (EnvObservation) -> Bool) {
        if kind == .wind { model.openScenario.winds.removeAll(where: f) } else { model.openScenario.currents.removeAll(where: f) }
    }

    private func fetch(both: Bool) async {
        guard let s = model.scenario else { return }
        fetching = true
        defer { fetching = false }
        if followDrift {
            do {
                message = try await model.fetchOpenData(wind: kind == .wind || both ? windModel : nil,
                                                        currents: kind == .current || both ? currentSource : nil,
                                                        progress: { message = $0 })
            } catch {
                message = "Fetch failed: \(error.localizedDescription)"
            }
            return
        }
        let r = OpenDataSource.defaultRequest(for: s, radiusNM: radiusNM, gridSize: gridSize)
        do {
            let obs = kind == .wind ? try await OpenDataSource.fetchWind(r, model: windModel)
                : try await OpenDataSource.fetchCurrents(r, removeWaveDrift: currentSource.removesWaveDrift)
            // Closed, or another scenario opened, while the data was downloading.
            guard model.scenario?.id == s.id else { return }
            if replace { remove { $0.isOpenData } }
            if kind == .wind { model.openScenario.winds += obs } else { model.openScenario.currents += obs }
            let stations = Set(obs.map(\.station)).count
            message = obs.isEmpty ? "No data returned (points may be over land or outside the model period)."
                : "Loaded \(obs.count) hourly values at \(stations) points, \(r.start.zulu) – \(r.end.zulu)."
        } catch {
            message = "Fetch failed: \(error.localizedDescription)"
        }
    }
}

// MARK: - Markers

struct MarkersManagerView: View {
    @Environment(AppModel.self) private var model
    static let symbols = ["flag.fill", "mappin", "star.fill", "triangle.fill", "diamond.fill", "square.fill", "circle.fill",
                          "smallcircle.filled.circle", "lifepreserver", "ferry.fill", "airplane", "helicopter", "house.fill",
                          "exclamationmark.triangle.fill", "eye.fill", "drop.fill"]

    var body: some View {
        let markers = model.scenario?.markers ?? []
        Form {
            Section("Markers") {
                ForEach(markers) { m in
                    Button { model.selectedMarkerID = m.id } label: {
                        HStack {
                            Image(systemName: m.symbol).foregroundStyle(Color(uiColor: .named(m.color)))
                            Text(m.label)
                            Spacer()
                            Text(CoordFormat.point(m.position)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            if model.selectedMarkerID == m.id { Image(systemName: "checkmark") }
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { model.openScenario.markers.remove(atOffsets: $0) }
                HStack {
                    Button("New at map centre") { model.addMarker(at: model.mapCentre) }
                    Spacer()
                    Button("Place on map") { model.tool = .pick(.newMarker) }
                    Spacer()
                    Button("Delete", role: .destructive) {
                        model.openScenario.markers.removeAll { $0.id == model.selectedMarkerID }
                    }.disabled(model.selectedMarkerID == nil)
                }
                .buttonStyle(.borderless)
            }
            if let id = model.selectedMarkerID, let i = markers.firstIndex(where: { $0.id == id }) {
                let b = Binding(get: { model.openScenario.markers[i] }, set: { model.openScenario.markers[i] = $0 })
                Section("Marker details") {
                    TextField("ID (1–8 characters)", text: Binding(get: { b.wrappedValue.label }, set: { b.wrappedValue.label = String($0.prefix(8)) }))
                    Picker("Symbol", selection: b.symbol) {
                        ForEach(Self.symbols, id: \.self) { Label($0, systemImage: $0).labelStyle(.iconOnly).tag($0) }
                    }
                    ColorChoice(name: b.color)
                    PositionField(title: "Position", point: b.position, pick: .marker(id))
                    Toggle("Time", isOn: Binding(get: { b.wrappedValue.time != nil }, set: { b.wrappedValue.time = $0 ? model.openScenario.clock : nil }))
                    if b.wrappedValue.time != nil {
                        ZuluDatePicker(title: "Marker time", date: Binding(get: { b.wrappedValue.time ?? Date() }, set: { b.wrappedValue.time = $0 }))
                    }
                }
                Section("Display options") {
                    Toggle("Show label", isOn: b.showLabel)
                    Toggle("Show symbol", isOn: b.showSymbol)
                }
            }
        }
    }
}

// MARK: - Search polygon

struct PolygonManagerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let pts = model.scenario?.searchPolygon ?? []
        Form {
            Section {
                Button(model.tool == .pick(.polygon) ? "Stop adding points" : "Add points on map") {
                    model.tool = model.tool == .pick(.polygon) ? .pan : .pick(.polygon)
                }
                ForEach(pts.indices, id: \.self) { i in
                    HStack {
                        Text("P\(i + 1)").monospacedDigit().frame(width: 36, alignment: .leading)
                        Text(CoordFormat.point(pts[i])).monospacedDigit()
                    }
                }
                .onDelete { model.openScenario.searchPolygon.remove(atOffsets: $0) }
                .onMove { model.openScenario.searchPolygon.move(fromOffsets: $0, toOffset: $1) }
                if !pts.isEmpty {
                    Button("Clear polygon", role: .destructive) { model.openScenario.searchPolygon = [] }
                }
            } header: { Text("Search polygon") } footer: {
                Text("Drag a point on the map to move it; swipe a row to delete it. The polygon defines the search area for Total POD.")
            }
            if pts.count >= 3 {
                Section("Area") {
                    LabeledContent("Area", value: String(format: "%.1f NM²", PODCalculator.areaNM2(pts)))
                    if let pod = model.pod, model.scenario?.srus.isEmpty == false {
                        LabeledContent("Total POD", value: String(format: "%.1f %%", pod.total * 100))
                    }
                }
            }
            Section("From drift results") {
                Button("Box around datum circles") { boxAroundDatums() }
                Button("Monte Carlo convex hull") {
                    let all = model.monteCarloFrames.values.flatMap(\.positions)
                    model.openScenario.searchPolygon = ParticleStats.convexHull(all)
                }
                .disabled(model.monteCarloFrames.isEmpty)
            }
        }
    }

    /// Rectangle enclosing every target's datum error circles (a common IAMSAR search area).
    private func boxAroundDatums() {
        guard let s = model.scenario else { return }
        var pts: [GeoPoint] = []
        for d in model.drift.values {
            guard let st = d.state(at: s.datumTime) else { continue }
            for i in 0..<d.particleCount {
                let c = st.positions[i]
                let r = d.errorRadius(particle: i, in: st, settings: s.settings, navError: model.navError)
                pts += [c.displaced(east: r, north: r), c.displaced(east: -r, north: -r)]
            }
        }
        guard let minLat = pts.map(\.lat).min(), let maxLat = pts.map(\.lat).max(),
              let minLon = pts.map(\.lon).min(), let maxLon = pts.map(\.lon).max() else { return }
        model.openScenario.searchPolygon = [GeoPoint(lat: maxLat, lon: minLon), GeoPoint(lat: maxLat, lon: maxLon),
                                         GeoPoint(lat: minLat, lon: maxLon), GeoPoint(lat: minLat, lon: minLon)]
    }
}

// MARK: - Waypoints

struct WaypointsManagerView: View {
    @Environment(AppModel.self) private var model
    @State private var undrogued: Set<Int> = [2]
    @State private var drogued: Set<Int> = []

    var body: some View {
        let wp = model.scenario?.waypoints ?? Waypoints()
        let b = Binding(get: { model.openScenario.waypoints }, set: { model.openScenario.waypoints = $0 })
        Form {
            Section {
                Button(model.tool == .pick(.waypoints) ? "Stop adding waypoints" : "Add waypoints on map") {
                    model.tool = model.tool == .pick(.waypoints) ? .pan : .pick(.waypoints)
                }
                let times = waypointTimes(wp)
                ForEach(wp.points.indices, id: \.self) { i in
                    VStack(alignment: .leading) {
                        PositionField(title: "WP\(i + 1)", point: Binding(get: { wp.points[i] }, set: { v in
                            if i < model.openScenario.waypoints.points.count { model.openScenario.waypoints.points[i] = v }
                        }))
                        if let t = times[safe: i] { Text(t.zulu).font(.caption).foregroundStyle(.secondary) }
                    }
                    .contextMenu {
                        if i > 0 {
                            // CANSARP's Insert Node: a new waypoint halfway along the leg before this one.
                            Button { insertWaypoint(before: i) } label: { Label("Insert waypoint before", systemImage: "plus") }
                        }
                        Button(role: .destructive) { model.openScenario.waypoints.points.remove(at: i) } label: { Label("Delete waypoint", systemImage: "trash") }
                    }
                }
                .onDelete { model.openScenario.waypoints.points.remove(atOffsets: $0) }
                .onMove { model.openScenario.waypoints.points.move(fromOffsets: $0, toOffset: $1) }
                if !wp.points.isEmpty { Button("Clear trackline", role: .destructive) { model.openScenario.waypoints.points = [] } }
                Toggle("Show waypoint labels", isOn: b.showLabels)
            } header: { Text("Trackline") } footer: {
                Text("Type a waypoint's position or drag its pin. Touch and hold a waypoint in the list to insert one before it or delete it.")
            }

            Section {
                Picker("Timing", selection: Binding(get: { wp.byTime ?? false }, set: { model.openScenario.waypoints.byTime = $0 })) {
                    Text("By speed").tag(false)
                    Text("By time").tag(true)
                }
                .pickerStyle(.segmented)
                let start = wp.startTime ?? model.openScenario.clock
                ZuluDatePicker(title: "Time at WP1", date: Binding(get: { start }, set: { model.openScenario.waypoints.startTime = $0 }))
                if wp.byTime == true {
                    ZuluDatePicker(title: "Time at WP\(max(1, wp.points.count))",
                                   date: Binding(get: { wp.endTime ?? start.addingTimeInterval(3600 * 6) },
                                                 set: { model.openScenario.waypoints.endTime = $0 }))
                    if let v = wp.speed(start: start) {
                        LabeledContent("Target speed", value: String(format: "%.1f kn", v / Units.mps(knots: 1)))
                    } else if wp.points.count > 1 {
                        Label("The end must be at least 30 s after the start.", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                    }
                } else {
                    NumberField(title: "Target speed", value: b.speedKnots, unit: "kn", digits: 1)
                }
                LabeledContent("Length", value: Units.nm(PatternEngine.trackLength(wp.points)).nm)
            } header: { Text("Target speed and timing") } footer: {
                Text("By time takes the speed from the line's length and the times at the first and last waypoints.")
            }

            Section {
                NumberField(title: "Fix error", value: Binding(get: { wp.fixErrorNM ?? 0.1 }, set: { model.openScenario.waypoints.fixErrorNM = $0 }), unit: "NM")
                NumberField(title: "DR error", value: Binding(get: { wp.drErrorNM ?? 0 }, set: { model.openScenario.waypoints.drErrorNM = $0 }), unit: "NM")
                Picker("DR error growth", selection: Binding(get: { wp.drGrowth ?? .fixed }, set: { model.openScenario.waypoints.drGrowth = $0 })) {
                    ForEach(DRGrowth.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                if (wp.drGrowth ?? .fixed) != .fixed {
                    Picker("Craft", selection: Binding(get: { wp.drCraft ?? 0 }, set: { model.openScenario.waypoints.drCraft = $0 })) {
                        ForEach(Catalog.drErrorPercent.indices, id: \.self) { i in
                            Text("\(Catalog.drErrorPercent[i].name) (\(Int(Catalog.drErrorPercent[i].percent)) %)").tag(i)
                        }
                    }
                }
            } header: { Text("Initial position error") } footer: {
                Text("Given to each deployed object: X = fix error + DR error. Growing from each waypoint adds the craft's percentage of the distance run since the last waypoint (each waypoint is a fix); growing from WP1 adds it for the distance along the line from WP1.")
            }

            Section {
                Picker("Deploy", selection: b.deployment) {
                    ForEach(WaypointDeployment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                if wp.deployment == .equallySpaced {
                    Stepper("Targets: \(wp.targetCount)", value: b.targetCount, in: 2...50)
                }
                DisclosureGroup("Undrogued types (\(undrogued.count))") { typeChecklist($undrogued) }
                DisclosureGroup("Drogued types (\(drogued.count))") { typeChecklist($drogued) }
                let deployed = model.scenario?.targets.count { $0.fromTrackline == true } ?? 0
                Button(deployed > 0 ? "Redeploy Targets" : "Deploy Targets") { deploy() }
                    .disabled(wp.points.count < 1 || (undrogued.isEmpty && drogued.isEmpty)
                              || (wp.points.count > 1 && wp.speed(start: wp.startTime ?? model.openScenario.clock) == nil))
                if deployed > 0 {
                    Button("Clear \(deployed) deployed targets", role: .destructive) {
                        model.openScenario.targets.removeAll { $0.fromTrackline == true }
                    }
                }
            } header: { Text("Deploying targets") } footer: {
                Text("Creates targets along the trackline with times from the timing, as in the CANSARP Waypoint Manager. Redeploying replaces the targets deployed before (edited ones too); targets added by hand are kept.")
            }
        }
    }

    private func typeChecklist(_ set: Binding<Set<Int>>) -> some View {
        ForEach(Catalog.searchTargets.indices, id: \.self) { i in
            Toggle(Catalog.searchTargets[i], isOn: Binding(get: { set.wrappedValue.contains(i) }, set: {
                if $0 { set.wrappedValue.insert(i) } else { set.wrappedValue.remove(i) }
            }))
        }
    }

    private func insertWaypoint(before i: Int) {
        guard let pts = model.scenario?.waypoints.points, i > 0, i < pts.count else { return }
        let a = pts[i - 1], b = pts[i]
        model.openScenario.waypoints.points.insert(a.moved(bearing: a.bearing(to: b), distance: a.distance(to: b) / 2), at: i)
    }

    private func waypointTimes(_ wp: Waypoints) -> [Date] {
        guard let s = model.scenario else { return [] }
        return wp.times(start: wp.startTime ?? s.clock)
    }

    /// deploy_trackline_targets(): objects at the waypoints or equally spaced along the line,
    /// with the fix and DR errors, replacing the objects deployed before (clear_trackline_targets).
    private func deploy() {
        guard let s = model.scenario else { return }
        let wp = s.waypoints
        let times = waypointTimes(wp)
        guard times.count == wp.points.count else { return }
        // Along-line distance to each waypoint.
        var cum = [0.0]
        for (a, b) in zip(wp.points, wp.points.dropFirst()) { cum.append(cum[cum.count - 1] + a.distance(to: b)) }
        // (position, time, distance along the line, distance since the previous waypoint)
        var places: [(GeoPoint, Date, Double, Double)] = []
        switch wp.deployment {
        case .atWaypoints:
            for i in wp.points.indices {
                places.append((wp.points[i], times[i], cum[i], i > 0 ? cum[i] - cum[i - 1] : 0))
            }
        case .equallySpaced:
            let total = cum[cum.count - 1]
            let n = max(2, wp.targetCount)
            for k in 0..<n {
                let want = total * Double(k) / Double(n - 1)
                guard wp.points.count > 1 else { places.append((wp.points[0], times[0], 0, 0)); break }
                let i = min(wp.points.count - 2, (1..<cum.count).first { cum[$0] >= want }.map { $0 - 1 } ?? wp.points.count - 2)
                let a = wp.points[i], b = wp.points[i + 1]
                let d = cum[i + 1] - cum[i]
                let f = d > 0 ? min(1, max(0, (want - cum[i]) / d)) : 0
                let p = a.moved(bearing: a.bearing(to: b), distance: d * f)
                let t = times[i].addingTimeInterval(times[i + 1].timeIntervalSince(times[i]) * f)
                places.append((p, t, want, want - cum[i]))
            }
        }
        let pct = Catalog.drErrorPercent[min(max(wp.drCraft ?? 0, 0), Catalog.drErrorPercent.count - 1)].percent / 100
        var new: [Target] = []
        for (n, (p, t, along, sincePrev)) in places.enumerated() {
            let grown: Double = switch wp.drGrowth ?? .fixed {
            case .fixed: 0
            case .sincePreviousWaypoint: pct * Units.nm(sincePrev)
            case .alongLine: pct * Units.nm(along)
            }
            for (types, drg) in [(undrogued, false), (drogued, true)] {
                for ty in types.sorted() {
                    var tg = Target(type: ty, position: p, time: t, color: Catalog.palette[(new.count) % 8])
                    tg.drogued = drg
                    tg.applyDefaultLeeway()
                    tg.label = "WP\(n + 1)"
                    tg.fixErrorNM = wp.fixErrorNM ?? 0.1
                    tg.drErrorNM = (wp.drErrorNM ?? 0) + grown
                    tg.fromTrackline = true
                    new.append(tg)
                }
            }
        }
        model.openScenario.targets.removeAll { $0.fromTrackline == true }
        model.openScenario.targets += new
        model.manager = .targets
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

// MARK: - Scenario settings

struct ScenarioSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = Binding(get: { model.openScenario.settings }, set: { model.openScenario.settings = $0 })
        let sc = Binding(get: { model.openScenario }, set: { model.openScenario = $0 })
        Form {
            Section("Scenario") {
                LabeledContent("Case", value: sc.wrappedValue.caseName)
                LabeledContent("Scenario", value: sc.wrappedValue.name)
                TextField("SAR mission coordinator", text: sc.controller)
                Toggle("Training exercise", isOn: sc.isTraining)
                ZuluDatePicker(title: "Scenario clock (GMT)", date: sc.clock)
            }
            Section("Drift model") {
                Picker("Model", selection: s.driftModel) {
                    ForEach(DriftModel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                NumberField(title: "Time step", value: s.stepMinutes, unit: "min", digits: 0)
                NumberField(title: "Project forward", value: s.projectHours, unit: "h", digits: 1)
                Toggle("Hold last observation beyond record", isOn: s.persistObservations)
            }
            Section {
                Toggle("Stop drifts at the shoreline", isOn: Bindable(model).strandOnLand)
            } footer: {
                Text("Particles that reach land stay where they meet the coast (GSHHG full-resolution shoreline; islands smaller than a few hundred metres and Antarctica are not included). Applies to every scenario.")
            }
            Section {
                NumberField(title: "Drift error factor", value: s.driftErrorFactor, digits: 3)
                NumberField(title: "Safety factor fs", value: s.safetyFactor)
                // Not in CANSARP (fixed 1.1): IAMSAR Vol. II's safety factors for successive
                // searches, which Hillier (2008) recommends adopting.
                Menu("Safety factor for successive searches") {
                    ForEach(Array([1.1, 1.6, 2.0, 2.3, 2.5].enumerated()), id: \.offset) { i, f in
                        Button(String(format: "Search %d: fs = %.1f", i + 1, f)) { s.wrappedValue.safetyFactor = f }
                    }
                }
            } header: { Text("Datum error") } footer: {
                Text("E = fs · √((De·k + Le)² + X² + Y²): De accumulated drift, k drift error factor, Le leeway divergence error, X initial position error, Y SRU navigation error (the largest over the SRUs). CANSARP uses k = 0.3; the National SAR Manual gives 1/8 when the drift is well known and 1/3 when little is known about it. CANSARP keeps fs at 1.1; IAMSAR raises it for each successive search (1.1, 1.6, 2.0, 2.3, 2.5) so the area grows to take in earlier searches' misses.")
            }
            Section {
                Picker("Method", selection: Binding(get: { s.wrappedValue.useEkman }, set: { s.wrappedValue.windCurrentEkman = $0 })) {
                    Text("Factor and deflection").tag(false)
                    Text("Ekman drift").tag(true)
                }
                if !s.wrappedValue.useEkman {
                    NumberField(title: "Factor of wind speed", value: s.windCurrentFactor, digits: 3)
                    NumberField(title: "Deflection", value: s.windCurrentDeflection, unit: "°", digits: 0)
                }
            } header: { Text("Wind current") } footer: {
                Text("Rule of thumb for the current the wind drives at the surface: 3 % of the wind speed, 20° right of downwind (CANSARP; some texts give 3.3 %). Ekman drift (Madsen 1977, CANSARP's alternative) builds the current from the last 19 hours of wind at the object, so it lags changes in the wind: about 2.7 % of a steady wind, 15° to the right. It needs wind for the hours before the drift starts, and is slower to calculate. South of the equator the deflection is to the left. Model currents (open data) already include the wind current.")
            }
            Section {
                NumberField(title: "Visibility", value: s.visibilityNM, unit: "NM", digits: 1)
                NumberField(title: "Sea state (wave height)", value: s.seaStateFeet, unit: "ft", digits: 1)
                NumberField(title: "Cloud ceiling", value: Binding(get: { s.wrappedValue.cloudCeilingFeet ?? 0 },
                                                                 set: { s.wrappedValue.cloudCeilingFeet = $0 > 0 ? $0 : nil }),
                            unit: "ft", digits: 0)
                Stepper("Default search number: \(s.wrappedValue.searchNumber)", value: s.searchNumber, in: 1...20)
            } header: { Text("On-scene conditions") } footer: {
                Text("Cloud ceiling 0 means not reported. With a ceiling, the SRU manager warns when an aircraft's search altitude is at or above it.")
            }
        }
    }
}

// MARK: - Monte Carlo settings

struct MonteCarloSettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = Binding(get: { model.openScenario.settings }, set: { model.openScenario.settings = $0 })
        let mc = Binding(get: { model.openScenario.settings.monteCarlo }, set: { model.openScenario.settings.monteCarlo = $0 })
        Form {
            Section {
                Picker("Drift model", selection: s.driftModel) {
                    ForEach(DriftModel.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } footer: {
                Text("Ensemble trajectory model after Breivik & Allen (2008), with the Allen (2005) leeway taxonomy and perturbation scheme used by MET Norway's OpenDrift Leeway model.")
            }
            Section {
                Stepper("Particles per target: \(mc.wrappedValue.particles)", value: mc.particles, in: 100...10_000, step: 100)
                NumberField(title: "Release window", value: mc.releaseWindowHours, unit: "h", digits: 1)
                Stepper("Random seed: \(mc.wrappedValue.seed)", value: mc.seed, in: 1...9999)
            } header: { Text("Ensemble") } footer: {
                Text("The USCG uses 2,500, 5,000 or 10,000 particles (Hillier 2008). Use at least 2,500 for the probability map and POS; fewer runs faster but gives a noisier map.")
            }
            Section {
                NumberField(title: "Wind σ", value: mc.windSigma, unit: "m/s", digits: 2)
                NumberField(title: "Current σ", value: mc.currentSigma, unit: "m/s", digits: 2)
                NumberField(title: "Jibing probability", value: mc.jibePercentPerHour, unit: "%/h", digits: 1)
            } header: { Text("Uncertainty") } footer: {
                Text("Wind σ 2.6 m/s per component (Breivik & Allen 2008). Jibing 4 %/h is the OpenDrift default. Initial positions are drawn from a circular normal distribution with σ = X/2. Current σ is 0 as in the operational model, so the cloud spreads only from wind and leeway; tested against drifting buoys, model currents have given drifts 2–3 times too short, with the error along the current (Hillier 2008). Consider 0.05–0.1 m/s when relying on model currents.")
            }
            Section {
                Toggle("Capsizing in strong wind", isOn: Binding(get: { mc.wrappedValue.capsizing ?? false }, set: { mc.wrappedValue.capsizing = $0 ? true : nil }))
                if mc.wrappedValue.capsizing == true {
                    NumberField(title: "Wind threshold", value: Binding(get: { mc.wrappedValue.capsizeWindThreshold ?? 30 },
                                                                        set: { mc.wrappedValue.capsizeWindThreshold = $0 == 30 ? nil : $0 }),
                                unit: "m/s", digits: 0)
                }
            } header: { Text("Capsizing") } footer: {
                Text("As OpenDrift's Leeway model: chance per hour 0.5 + 0.5·tanh((W − threshold)/5 m/s), so 50 % an hour at the threshold; a capsized object keeps 40 % of its leeway. Forward drifts only.")
            }
            Section("Display") {
                Toggle("Particles", isOn: mc.showParticles)
                Toggle("Probability map (50 % / 90 %)", isOn: mc.showDensity)
                Toggle("Convex hull", isOn: mc.showHull)
                Stepper("Probability grid: \(mc.wrappedValue.gridCells) cells", value: mc.gridCells, in: 10...120, step: 5)
            }
            if !model.monteCarloFrames.isEmpty, let sc = model.scenario {
                Section("Results at \(sc.datumTime.zulu)") {
                    // No force unwrap: switching the drift model in this form clears the frames, and
                    // a row can be redrawn before the section goes away.
                    ForEach(sc.targets.compactMap { t in model.monteCarloFrames[t.id].map { (t, $0) } }, id: \.0.id) { t, r in
                        LabeledContent(t.displayName, value: String(format: "%d particles%@ · hull %.0f NM²", r.positions.count,
                                                                    r.stranded > 0 ? " (\(r.stranded) aground)" : "", PODCalculator.areaNM2(r.hull)))
                    }
                    if let pos = model.monteCarloPOS {
                        LabeledContent("POS of planned searches", value: String(format: "%.1f %%", pos * 100))
                    }
                    if let g = model.probabilityGrid { ProbabilityLegend(grid: g) }
                    Button { model.manager = .searches } label: { Label("Searches…", systemImage: "checklist") }
                }
            }
        }
    }
}

// MARK: - Notes

struct NotesView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        TextEditor(text: Binding(get: { model.scenario?.notes ?? "" }, set: { model.scenario?.notes = $0 }))
            .padding()
            .font(.body)
    }
}

// MARK: - Charts (ENC)

struct ChartsManagerView: View {
    @Environment(AppModel.self) private var model
    @State private var importing = false
    @State private var cellName = ""
    @State private var tileCacheSize: Int?

    var body: some View {
        @Bindable var model = model
        let lib = model.charts
        Form {
            Section {
                Toggle("NOAA ENC chart display (online)", isOn: $model.options.showNOAAOnline)
            } footer: {
                Text("NOAA's ENC Chart Display Service (NOAA Office of Coast Survey) renders official US vector charts with S-52 symbology. Requires a network connection; US waters only. Not for navigation.")
            }
            Section {
                Toggle("CHS ENC chart display (online)", isOn: $model.options.showCHSOnline)
            } footer: {
                Text(LocalizedStringKey("The Canadian Hydrographic Service's ENC Maritime Chart Service renders Canadian vector charts with S-52 symbology. Requires a network connection; Canadian waters only. " + Attribution.chs))
            }
            Section {
                LabeledContent("Cached online chart tiles") {
                    Text(tileCacheSize.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? "…")
                }
                Button("Clear Cached Tiles", role: .destructive) {
                    Task.detached {
                        ChartTileCache.clear()
                        await MainActor.run { tileCacheSize = 0 }
                    }
                }
            } footer: {
                Text("Online chart tiles are kept for two weeks so that areas already viewed show again without downloading. Clearing them takes effect for tiles not already on screen.")
            }
            Section {
                HStack {
                    TextField("Cell name, e.g. US5BOSCD", text: $cellName)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await lib.download(cell: cellName) } }
                    Button("Download") { Task { await lib.download(cell: cellName) } }
                        .disabled(cellName.count != 8 || lib.busy)
                }
                Button { importing = true } label: { Label("Import .000 cell or ENC .zip…", systemImage: "square.and.arrow.down") }
                if lib.busy { ProgressView("Working…") }
                if let e = lib.lastError { Text(e).font(.caption).foregroundStyle(.red) }
                if let m = lib.lastMessage { Text(m).font(.caption).foregroundStyle(.secondary) }
            } header: { Text("Offline ENC (S-57)") } footer: {
                Text("Free NOAA ENC cells are listed at charts.noaa.gov/ENCs. Base cells and their updates are decoded on the device and drawn with a simplified day palette. Not for navigation.")
            }
            Section("Installed cells") {
                if lib.cells.isEmpty { Text("No charts installed").foregroundStyle(.secondary) }
                ForEach(lib.cells) { c in
                    Toggle(isOn: Binding(get: { c.enabled }, set: { lib.setEnabled(c.name, $0) })) {
                        VStack(alignment: .leading) {
                            Text(c.name)
                            if let ch = lib.charts[c.name] {
                                Text("1:\(ch.scale) · ed. \(ch.edition) upd. \(ch.updateNumber) · \(ch.featureCount) features")
                                    .font(.caption).foregroundStyle(.secondary)
                            } else {
                                Text("Decoding…").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .swipeActions { Button("Delete", role: .destructive) { lib.delete(c.name) } }
                    .contextMenu {
                        if let ch = lib.charts[c.name], !ch.bounds.isNull {
                            Button("Zoom to chart") {
                                let r = MKCoordinateRegion(ch.bounds)
                                model.regionRequest = r
                            }
                        }
                        Button("Delete", role: .destructive) { lib.delete(c.name) }
                    }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.zip, .data], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { for u in urls { lib.importFile(u) } }
        }
        .task { tileCacheSize = await Task.detached { ChartTileCache.size() }.value }
    }
}

// MARK: - View Manager

struct ViewManagerView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Save current view") {
                HStack {
                    TextField("View name", text: $name)
                    Button("Save") {
                        guard let r = model.visibleRegion else { return }
                        model.savedViews.append(SavedView(name: name.isEmpty ? "View \(model.savedViews.count + 1)" : name,
                                                          center: GeoPoint(r.center), spanLat: r.span.latitudeDelta, spanLon: r.span.longitudeDelta))
                        name = ""
                    }
                }
            }
            Section("Views") {
                ForEach(model.savedViews) { v in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(v.name + (v.isDefault ? " (default)" : ""))
                            Text("\(CoordFormat.point(v.center)) · \(String(format: "%.0f", v.spanLat * 60)) NM")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Load") {
                            model.regionRequest = MKCoordinateRegion(center: v.center.coordinate,
                                                                      span: MKCoordinateSpan(latitudeDelta: v.spanLat, longitudeDelta: v.spanLon))
                        }
                        .buttonStyle(.bordered)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { model.savedViews.removeAll { $0.id == v.id } }
                        Button("Default") {
                            for i in model.savedViews.indices { model.savedViews[i].isDefault = model.savedViews[i].id == v.id }
                        }.tint(.blue)
                    }
                }
                Button("Full map of Canada") {
                    model.regionRequest = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 58, longitude: -96),
                                                              span: MKCoordinateSpan(latitudeDelta: 40, longitudeDelta: 90))
                }
            }
        }
    }
}
