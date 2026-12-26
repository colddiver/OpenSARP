import SwiftUI

struct ManagerInspector: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                switch model.manager {
                case .charts: ChartsManagerView()
                case .views: ViewManagerView()
                case .none: EmptyView()
                case .some(let m):
                    if model.scenario == nil { NoScenarioView() } else {
                        switch m {
                        case .targets: TargetManagerView()
                        case .srus: SRUManagerView()
                        case .wind: ObservationManagerView(kind: .wind)
                        case .currents: ObservationManagerView(kind: .current)
                        case .markers: MarkersManagerView()
                        case .polygon: PolygonManagerView()
                        case .waypoints: WaypointsManagerView()
                        case .scenario: ScenarioSettingsView()
                        case .monteCarlo: MonteCarloSettingsView()
                        case .searches: SearchesManagerView()
                        case .notes: NotesView()
                        case .charts, .views: EmptyView()
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    if let m = model.manager { Label(m.rawValue, systemImage: m.symbol).font(.headline) }
                    Spacer()
                    Button { model.manager = nil; model.tool = .pan } label: {
                        Image(systemName: "xmark.circle.fill").font(.title2).symbolRenderingMode(.hierarchical)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close \(model.manager?.rawValue ?? "manager")")
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.bar)
            }
        }
    }
}

// MARK: - Target Manager

struct TargetManagerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let targets = model.scenario?.targets ?? []
        Form {
            Section {
                ForEach(targets) { t in
                    Button { model.selectedTargetID = t.id } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill").foregroundStyle(Color(uiColor: .named(t.color)))
                            VStack(alignment: .leading) {
                                Text(t.displayName).foregroundStyle(t.deactivated ? .secondary : .primary)
                                Text("\(t.time.zulu)  \(t.drogued ? "drogued" : "")\(t.reverseDrift ? " reverse" : "")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if model.selectedTargetID == t.id { Image(systemName: "checkmark") }
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { idx in model.openScenario.targets.remove(atOffsets: idx) }
                HStack {
                    Menu("New") {
                        Button { model.tool = .pick(.newTarget) } label: { Label("Tap LKP on map", systemImage: "hand.tap") }
                        Button { addTarget(copy: false) } label: { Label("At map centre", systemImage: "plus.viewfinder") }
                    }
                    Spacer()
                    Button("Duplicate") { addTarget(copy: true) }.disabled(model.selectedTargetID == nil)
                    Spacer()
                    Button("Delete", role: .destructive) {
                        model.openScenario.targets.removeAll { $0.id == model.selectedTargetID }
                        model.selectedTargetID = nil
                    }.disabled(model.selectedTargetID == nil)
                }
                .buttonStyle(.borderless)
            } header: { Text("Target list") }

            if let id = model.selectedTargetID, let i = targets.firstIndex(where: { $0.id == id }) {
                TargetDetail(id: id, fallback: targets[i])
            }
        }
    }

    private func addTarget(copy: Bool) {
        guard let s = model.scenario else { return }
        var t: Target
        if copy, let src = s.targets.first(where: { $0.id == model.selectedTargetID }) {
            t = src
            t.id = UUID()
            t.label = src.label.isEmpty ? "" : src.label + " copy"
            t.color = Catalog.nextColour(after: s.targets.map(\.color))
            t.fromTrackline = nil   // a copy is the user's own: redeploying the track line keeps it
        } else {
            t = Target(type: 0, position: model.mapCentre, time: s.clock,
                       color: Catalog.palette[s.targets.count % 8])
        }
        model.openScenario.targets.append(t)
        model.selectedTargetID = t.id
    }
}

struct TargetDetail: View {
    @Environment(AppModel.self) private var model
    /// Looked up by id, not index: see `SRUDetail`.
    var id: UUID
    var fallback: Target
    @State private var drDistance: Double = 0
    @State private var drType = 0
    @State private var navKnown = true

    var body: some View {
        let t = binding
        Section("Target details") {
            TextField("Label", text: t.label)
            Picker("Target type", selection: Binding(get: { t.wrappedValue.type }, set: {
                t.wrappedValue.type = $0
                t.wrappedValue.applyDefaultLeeway()
            })) {
                ForEach(Catalog.searchTargets.indices, id: \.self) { Text(Catalog.searchTargets[$0]).tag($0) }
            }
            ColorChoice(name: t.color)
        }
        Section("Target drift start (LKP)") {
            ZuluDatePicker(title: "Time (GMT)", date: t.time)
            PositionField(title: "Position", point: t.position, pick: .targetPosition(t.wrappedValue.id))
        }
        Section {
            NumberField(title: "Fix error", value: t.fixErrorNM, unit: "NM")
            if t.wrappedValue.fixErrorNM < 0.1 {
                Label("Below GPS accuracy (0.1 NM)", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
            Menu("Fix error from navigation system…") {
                Section("Navigation system known") {
                    ForEach(Catalog.fixErrorKnown, id: \.name) { e in
                        Button("\(e.name) — \(String(format: "%.2g", e.nm)) NM") { t.wrappedValue.fixErrorNM = e.nm }
                    }
                }
                Section("Navigation system unknown") {
                    ForEach(Catalog.fixErrorUnknown, id: \.name) { e in
                        Button("\(e.name) — \(String(format: "%.0f", e.nm)) NM") { t.wrappedValue.fixErrorNM = e.nm }
                    }
                }
            }
            NumberField(title: "DR error", value: t.drErrorNM, unit: "NM")
            DisclosureGroup("DR error calculator") {
                NumberField(title: "DR distance", value: $drDistance, unit: "NM")
                Picker("Craft", selection: $drType) {
                    ForEach(Catalog.drErrorPercent.indices, id: \.self) { i in
                        Text("\(Catalog.drErrorPercent[i].name) (\(Int(Catalog.drErrorPercent[i].percent)) %)").tag(i)
                    }
                }
                Button("Apply DR error") {
                    t.wrappedValue.drErrorNM = drDistance * Catalog.drErrorPercent[drType].percent / 100
                }
            }
        } header: { Text("Initial position error  X = \(t.wrappedValue.initialErrorNM.nm)") } footer: {
            Text("X combines the fix error of the reported position and, for a dead-reckoned position, the DR error (a percentage of the distance run since the last fix). The fix error should not be smaller than the GPS value.")
        }
        Section("Drift") {
            Toggle("With drogue", isOn: Binding(get: { t.wrappedValue.drogued }, set: {
                t.wrappedValue.drogued = $0
                t.wrappedValue.applyDefaultLeeway()
            }))
            Toggle("Reverse drift", isOn: t.reverseDrift)
            Toggle("Deactivate", isOn: t.deactivated)
        }
        Section {
            Toggle("Use leeway", isOn: t.useLeeway)
            Group {
                NumberField(title: "Leeway", value: t.leeway.percentOfWind, unit: "% W", digits: 2)
                NumberField(title: "Divergence left", value: t.leeway.divergenceLeft, unit: "°", digits: 1)
                NumberField(title: "Divergence right", value: t.leeway.divergenceRight, unit: "°", digits: 1)
                NumberField(title: "Plus (W > 5 kn)", value: t.leeway.plusKnots, unit: "kn", digits: 2)
            }
            .disabled(!t.wrappedValue.useLeeway)
            Button("Reset to defaults for type") { t.wrappedValue.applyDefaultLeeway() }
        } header: { Text("CANSARP leeway parameters") } footer: {
            Text("Leeway tables assume the wind at 10 m (open-data winds are 10 m winds) between 5 and 40 kn; use with care above 40 kn. The plus term applies only above 5 kn.")
        }

        if model.scenario?.settings.driftModel.usesMonteCarlo == true {
            Section {
                Picker("Leeway class", selection: t.leewayClassID) {
                    ForEach(LeewayTaxonomy.classes) { c in
                        Text(String(repeating: "  ", count: c.level) + c.name).tag(c.id)
                    }
                }
                .pickerStyle(.navigationLink)
                let c = t.wrappedValue.leewayClass
                LabeledContent("Downwind", value: String(format: "%.2f%% W %+.1f cm/s (Syx %.1f)", c.dwSlope, c.dwOffset, c.dwStd))
                LabeledContent("Crosswind +", value: String(format: "%.2f%% W %+.1f cm/s (Syx %.1f)", c.cwRightSlope, c.cwRightOffset, c.cwRightStd))
                LabeledContent("Crosswind −", value: String(format: "%.2f%% W %+.1f cm/s (Syx %.1f)", c.cwLeftSlope, c.cwLeftOffset, c.cwLeftStd))
                if let area = t.wrappedValue.seedArea, area.count >= 3 {
                    LabeledContent("Seeded in an area", value: String(format: "%d points, %.1f NM²", area.count, PODCalculator.areaNM2(area)))
                    Button("Seed around the LKP instead", role: .destructive) { t.wrappedValue.seedArea = nil }
                } else if let end = t.wrappedValue.releaseEnd {
                    PositionField(title: "Release line end", point: Binding(get: { end }, set: { t.wrappedValue.releaseEnd = $0 }),
                                  pick: .targetReleaseEnd(t.wrappedValue.id))
                    NumberField(title: "Position error at the end", value: Binding(get: { t.wrappedValue.releaseEndErrorNM ?? t.wrappedValue.initialErrorNM },
                                                                                  set: { t.wrappedValue.releaseEndErrorNM = $0 }),
                                unit: "NM", digits: 1)
                    Button("Remove release line", role: .destructive) { t.wrappedValue.releaseEnd = nil; t.wrappedValue.releaseEndErrorNM = nil }
                } else {
                    Button("Add release line end…") {
                        t.wrappedValue.releaseEnd = t.wrappedValue.position
                        model.tool = .pick(.targetReleaseEnd(t.wrappedValue.id))
                    }
                    Button("Seed in the search polygon (area)") {
                        t.wrappedValue.seedArea = model.openScenario.searchPolygon
                    }
                    .disabled((model.scenario?.searchPolygon.count ?? 0) < 3)
                }
                Stepper(value: t.likelihood, in: 0...10, step: 0.5) {
                    LabeledContent("Relative likelihood", value: String(format: "%.1f%@", t.wrappedValue.likelihood,
                        model.objectShares.prior[t.wrappedValue.id].map { String(format: " (%.0f %%)", $0 * 100) } ?? ""))
                }
            } header: { Text("Monte Carlo leeway (Allen 2005)") } footer: {
Text("Coefficients from the USCG leeway taxonomy as distributed with MET Norway's OpenDrift. Particles start around the LKP (σ = X/2); along a release line (a voyage: the error can grow to the end of the line); or uniformly in an area copied from the search polygon. Release window is set in Monte Carlo settings.")
            }
        }

        if let s = model.scenario, let d = model.drift[t.wrappedValue.id], let datum = d.datum(at: s.datumTime),
           let r = d.datumRadius(at: s.datumTime, settings: s.settings, navError: model.navError) {
            Section("Datum (CANSARP)") {
                LabeledContent("Time", value: s.datumTime.zulu)
                LabeledContent("Position", value: CoordFormat.point(datum))
                LabeledContent("Total probable error E", value: Units.nm(r).nm)
                if let ashore = d.datumStranded, ashore <= s.datumTime {
                    LabeledContent("Aground", value: ashore.zulu)
                }
                let dist = t.wrappedValue.position.rhumb(to: datum)
                LabeledContent("Drift", value: String(format: "%03.0f°T  %.2f NM", dist.bearing, Units.nm(dist.distance)))
                Button("Add datum marker") {
                    model.openScenario.markers.append(Marker(label: "DATUM", symbol: "smallcircle.filled.circle", color: t.wrappedValue.color, position: datum, time: s.datumTime))
                }
            }
        }
        if let mc = model.monteCarloFrames[t.wrappedValue.id], let c = mc.centroid {
            Section("Monte Carlo result") {
                LabeledContent("Time", value: mc.time.zulu)
                LabeledContent("Particles", value: mc.stranded > 0
                    ? "\(mc.positions.count) (\(mc.stranded) aground)" : "\(mc.positions.count)")
                LabeledContent("Centroid", value: CoordFormat.point(c))
                LabeledContent("Hull area", value: String(format: "%.1f NM²", PODCalculator.areaNM2(mc.hull)))
                Button("Use hull as search polygon") { model.openScenario.searchPolygon = mc.hull }
            }
        }
    }

    private var binding: Binding<Target> {
        Binding(get: { model.scenario?.targets.first { $0.id == id } ?? fallback },
                set: { v in if let i = model.scenario?.targets.firstIndex(where: { $0.id == id }) { model.openScenario.targets[i] = v } })
    }
}
