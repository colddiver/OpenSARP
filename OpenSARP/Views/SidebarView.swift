import SwiftUI

/// CANSARP sidebar: case actions, managers, map options and drift forces.
struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List {
            Section("Case") {
                Button { model.showWizard = true } label: { Label("Wizard", systemImage: "wand.and.stars") }
                Button { model.showNewCase = true } label: { Label("New Case / Scenario", systemImage: "doc.badge.plus") }
                Button { model.showCaseBrowser = true } label: { Label("Load Scenario", systemImage: "folder") }
                Button { model.save() } label: { Label("Save Scenario", systemImage: "square.and.arrow.down") }
                    .disabled(model.scenario == nil)
                Button { model.closeScenario() } label: { Label("Close Scenario", systemImage: "xmark.square") }
                    .disabled(model.scenario == nil)
                if let e = model.lastSaveError { Text(e).font(.caption).foregroundStyle(.red) }
            }

            Section("Managers") {
                ForEach(Manager.allCases) { m in
                    Button {
                        model.tool = .pan
                        model.manager = model.manager == m ? nil : m
                    } label: {
                        HStack {
                            Label(m.rawValue, systemImage: m.symbol)
                            Spacer()
                            if let n = count(m) { Text("\(n)").foregroundStyle(.secondary).monospacedDigit() }
                        }
                    }
                    .listRowBackground(model.manager == m ? Color.accentColor.opacity(0.15) : nil)
                    .disabled(model.scenario == nil && ![Manager.charts, .views].contains(m))
                }
            }

            if let s = model.scenario {
                Section("Results") {
                    LabeledContent("Model", value: s.settings.driftModel.rawValue)
                    if let pod = model.pod, !s.srus.isEmpty {
                        LabeledContent("Total POD (CANSARP)", value: String(format: "%.0f %%", pod.total * 100))
                    }
                    if let pos = model.monteCarloPOS {
                        LabeledContent("POS planned (Monte Carlo)", value: String(format: "%.0f %%", pos * 100))
                    }
                    if model.monteCarloFrames.values.contains(where: { $0.searchesApplied > 0 }) {
                        LabeledContent("POS of searches done", value: String(format: "%.0f %%", model.objectShares.cumulativePOS * 100))
                    }
                    ForEach(model.warnings, id: \.self) { w in
                        Label(w, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    }
                }
            }

            Section("Map Options") {
                Toggle("Targets", isOn: $model.options.showTargets)
                Toggle("Drift tracks", isOn: $model.options.showDrifts)
                Toggle("Error circle each step", isOn: $model.options.showErrorEachStep)
                Toggle("Search patterns", isOn: $model.options.showPatterns)
                Toggle("Searched swath", isOn: $model.options.showSwaths).disabled(!model.options.showPatterns)
                Toggle("Markers", isOn: $model.options.showMarkers)
                Toggle("Search polygon", isOn: $model.options.showPolygon)
                Toggle("Waypoints", isOn: $model.options.showWaypoints)
                Toggle("Wind observations", isOn: $model.options.showWind)
                Toggle("Current observations", isOn: $model.options.showCurrents)
                Toggle("Animate wind", isOn: $model.options.animateWind)
                Toggle("Animate currents", isOn: $model.options.animateCurrents)
                Toggle("Imported ENC charts", isOn: $model.options.showENC)
                Toggle("Soundings", isOn: $model.options.showSoundings)
                Toggle("NOAA ENC (online)", isOn: $model.options.showNOAAOnline)
                Toggle("CHS ENC (online)", isOn: $model.options.showCHSOnline)
                Picker("Base map", selection: $model.options.mapStyle) {
                    ForEach(MapBase.allCases) { Text($0.rawValue).tag($0) }
                }
            }

            if model.scenario != nil {
                Section("Current Forces") {
                    forceToggle("Water current", \.useSubjectiveCurrent, model.forces.subjectiveCurrent)
                    Toggle("Add wind current to subjective", isOn: settings(\.addWindCurrentToSubjective))
                        .font(.footnote)
                }
                Section("Wind Forces") {
                    forceToggle("Wind-driven current", \.useWindCurrent, model.forces.windCurrent)
                    forceToggle("Leeway", \.useLeeway, model.forces.leeway)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("OpenSARP")
    }

    private func count(_ m: Manager) -> Int? {
        guard let s = model.scenario else { return m == .charts ? model.charts.cells.count : nil }
        switch m {
        case .targets: return s.targets.count
        case .srus: return s.srus.count
        case .wind: return s.winds.count
        case .currents: return s.currents.count
        case .markers: return s.markers.count
        case .polygon: return s.searchPolygon.count
        case .waypoints: return s.waypoints.points.count
        case .charts: return model.charts.cells.count
        case .searches: return s.searches.count
        default: return nil
        }
    }

    private func settings<T>(_ kp: WritableKeyPath<ScenarioSettings, T>) -> Binding<T> {
        Binding(get: { model.openScenario.settings[keyPath: kp] }, set: { model.openScenario.settings[keyPath: kp] = $0 })
    }

    private func forceToggle(_ title: String, _ kp: WritableKeyPath<ScenarioSettings, Bool>, _ status: ForceAvailability) -> some View {
        Toggle(isOn: settings(kp)) {
            HStack { StatusLight(status: status); Text(title) }
        }
    }
}
