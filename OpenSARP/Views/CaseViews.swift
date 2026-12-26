import UniformTypeIdentifiers
import SwiftUI

/// Load Scenario: cases expand to show their scenarios.
struct CaseBrowserView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [CaseStore.Entry] = []
    @State private var showTraining = true
    @State private var importing = false
    @State private var toDelete: CaseStore.Entry?
    @State private var conflict: Scenario?
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            List {
                let visible = entries.filter { showTraining || !$0.isTraining }
                let cases = Dictionary(grouping: visible, by: \.caseName)
                if cases.isEmpty {
                    ContentUnavailableView("No saved cases", systemImage: "folder",
                                           description: Text("Create a new case to get started."))
                }
                ForEach(cases.keys.sorted(by: >), id: \.self) { c in
                    DisclosureGroup {
                        ForEach(cases[c]!.sorted { $0.scenarioName < $1.scenarioName }) { e in
                            Button {
                                model.open(e.url)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(e.scenarioName)
                                    Spacer()
                                    Text(e.modified.zulu).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions {
                                Button("Delete", role: .destructive) { toDelete = e }
                            }
                        }
                    } label: {
                        Label(c, systemImage: cases[c]!.contains(where: \.isTraining) ? "graduationcap" : "folder")
                    }
                }
            }
            .navigationTitle("Load Scenario")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Toggle("Training", isOn: $showTraining)
                    Button("Import…") { importing = true }
                    Button("New Case…") { dismiss(); model.showNewCase = true }
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.openSARPScenario, .legacyCansarpScenario, .json, .data]) { r in
                guard case .success(let u) = r else { return }
                do {
                    let s = try CaseStore.loadExternal(u)
                    if CaseStore.exists(s) { conflict = s } else { model.importScenario(s, replace: false, open: false) }
                    entries = CaseStore.list()
                } catch {
                    importError = "\(u.lastPathComponent) is not an OpenSARP scenario (\(error.localizedDescription))."
                }
            }
            .confirmationDialog(toDelete.map { "Delete \($0.scenarioName) from \($0.caseName)?" } ?? "",
                                isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                                titleVisibility: .visible, presenting: toDelete) { e in
                Button("Delete Scenario", role: .destructive) {
                    model.deleteScenario(at: e.url)
                    entries = CaseStore.list()
                }
            } message: { e in
                Text(model.scenario.map { CaseStore.url(for: $0).standardizedFileURL == e.url.standardizedFileURL } == true
                     ? "This is the open scenario: it will be closed. This can't be undone."
                     : "This can't be undone.")
            }
            .importConflictAlert(conflict: $conflict) { s, replace in
                model.importScenario(s, replace: replace, open: false)
                entries = CaseStore.list()
            }
            .alert("Import failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(importError ?? "") }
        }
        .onAppear { entries = CaseStore.list() }
    }
}

struct NewCaseView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var caseName = ""
    @State private var scenarioName = "Scenario 1"
    @State private var training = false
    @State private var newScenarioInCurrentCase = false
    @State private var copyCurrent = false

    var body: some View {
        NavigationStack {
            Form {
                if let s = model.scenario {
                    Picker("Create", selection: $newScenarioInCurrentCase) {
                        Text("New case").tag(false)
                        Text("New scenario in \(s.caseName)").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                if !newScenarioInCurrentCase {
                    Section {
                        TextField("Case name", text: $caseName)
                    } footer: { Text("The year is prepended to the case name.") }
                }
                Section {
                    TextField("Scenario name", text: $scenarioName)
                    if nameTaken { NameTakenLabel(scenarioName: scenarioName) }
                    if model.scenario != nil { Toggle("Copy targets, SRUs and data from the current scenario", isOn: $copyCurrent) }
                    Toggle("Training exercise", isOn: $training)
                }
            }
            .navigationTitle("New Case")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        let c = newScenarioInCurrentCase ? model.openScenario.caseName : caseName
                        model.newScenario(caseName: c, scenarioName: scenarioName, training: training, copyCurrent: copyCurrent)
                        dismiss()
                    }
                    .disabled(scenarioName.isEmpty || (!newScenarioInCurrentCase && caseName.isEmpty) || nameTaken)
                }
            }
        }
    }

    private var nameTaken: Bool {
        let c = newScenarioInCurrentCase ? (model.scenario?.caseName ?? "") : caseName
        return !c.isEmpty && !scenarioName.isEmpty && AppModel.isNameTaken(caseName: c, scenarioName: scenarioName)
    }
}

/// Why a new case can't be created: it would overwrite a saved scenario.
struct NameTakenLabel: View {
    var scenarioName: String
    var body: some View {
        Label("This case already has a scenario named \"\(scenarioName)\". Choose another name.", systemImage: "exclamationmark.triangle")
            .font(.caption).foregroundStyle(.red)
    }
}

struct GoToView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var point = GeoPoint(lat: 44.6, lon: -63.5)

    var body: some View {
        NavigationStack {
            Form {
                PositionField(title: "Position", point: $point)
                Button("Use last tapped map position") { if let p = model.lastPicked { point = p } }
                    .disabled(model.lastPicked == nil)
            }
            .navigationTitle("Go To")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Go To") { model.go(to: point); dismiss() } }
            }
        }
        .onAppear { point = model.mapCentre }
    }
}

/// Wizard answers. Held by the model so the wizard can close while the LKP is picked on the map.
struct WizardDraft {
    var started = false
    var step = 0
    var caseName = ""
    var targetType = 0
    var drogued = false
    var lkp = GeoPoint(lat: 44.6, lon: -63.5)
    var lkpTime = Date()
    var fixError = 0.1
    var fetchEnv = true
    var sruType = 16
    var sruSpeed: Double = 12
    var endurance: Double = 4
    var pattern: PatternType = .parallelTrack
}

/// Simplified CANSARP wizard: case → target → wind/current → SRU.
struct WizardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var working = false

    var body: some View {
        @Bindable var model = model
        let w = $model.wizard
        NavigationStack {
            Form {
                switch model.wizard.step {
                case 0:
                    Section("1 · Case") {
                        TextField("Case name", text: w.caseName)
                        if nameTaken { NameTakenLabel(scenarioName: "Scenario 1") }
                        Text("A new case with scenario \"Scenario 1\" will be created.").font(.caption).foregroundStyle(.secondary)
                        if let s = model.scenario {
                            Text("The open scenario (\(s.displayName)) will be saved and closed when you tap Next.")
                                .font(.caption).foregroundStyle(.secondary)
                            if let e = model.lastSaveError { Text(e).font(.caption).foregroundStyle(.red) }
                        }
                    }
                case 1:
                    Section("2 · Search object") {
                        Picker("Target type", selection: w.targetType) {
                            ForEach(Catalog.searchTargets.indices, id: \.self) { Text(Catalog.searchTargets[$0]).tag($0) }
                        }
                        Toggle("With drogue", isOn: w.drogued)
                        ZuluDatePicker(title: "Last known time (GMT)", date: w.lkpTime)
                        PositionField(title: "Last known position", point: w.lkp)
                        Button {
                            model.showWizard = false
                            model.tool = .pick(.wizardLKP)
                        } label: { Label("Pick the LKP on the map", systemImage: "hand.tap") }
                        NumberField(title: "Position error", value: w.fixError, unit: "NM")
                    }
                case 2:
                    Section("3 · Environment") {
                        Toggle("Fetch open-data winds and currents now", isOn: w.fetchEnv)
                        Text("Hourly ECCC GEM winds (Open-Meteo) and ECCC CIOPS-East currents, with Mercator currents via Open-Meteo where CIOPS-East has no data, for the drift from the LKP.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                default:
                    Section("4 · First SRU") {
                        Picker("SRU type", selection: w.sruType) {
                            ForEach(Catalog.sruTypes.indices, id: \.self) { Text(Catalog.sruTypes[$0]).tag($0) }
                        }
                        NumberField(title: "Search speed", value: w.sruSpeed, unit: "kn", digits: 0)
                        NumberField(title: "Endurance", value: w.endurance, unit: "h", digits: 1)
                        Picker("Pattern", selection: w.pattern) {
                            ForEach(PatternType.allCases.filter { $0 != .customTrack }) { Text($0.name).tag($0) }
                        }
                    }
                }
                if working { ProgressView("Setting up…") }
            }
            .navigationTitle("Wizard")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { model.wizard = WizardDraft(); dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    if model.wizard.step > 0 { Button("Back") { model.wizard.step -= 1 } }
                    if model.wizard.step < 3 {
                        Button("Next") {
                            // Close the open scenario now, so that it is not on the map while the LKP is picked.
                            if model.wizard.step == 0, !model.closeScenario() { return }
                            model.wizard.step += 1
                        }
                        .disabled(model.wizard.step == 0 && (model.wizard.caseName.isEmpty || nameTaken))
                    } else {
                        Button("Finish") { Task { await finish() } }.disabled(working)
                    }
                }
            }
        }
        .onAppear {
            guard !model.wizard.started else { return }
            model.wizard.started = true
            model.wizard.lkp = model.mapCentre
            model.wizard.lkpTime = Date().addingTimeInterval(-3 * 3600)
        }
    }

    private var nameTaken: Bool {
        !model.wizard.caseName.isEmpty && AppModel.isNameTaken(caseName: model.wizard.caseName, scenarioName: "Scenario 1")
    }

    private func finish() async {
        working = true
        defer { working = false }
        let w = model.wizard
        let (caseName, targetType, lkp, lkpTime, drogued, fixError, fetchEnv) = (w.caseName, w.targetType, w.lkp, w.lkpTime, w.drogued, w.fixError, w.fetchEnv)
        let (sruType, sruSpeed, endurance, pattern) = (w.sruType, w.sruSpeed, w.endurance, w.pattern)
        guard model.newScenario(caseName: caseName, scenarioName: "Scenario 1", training: false, copyCurrent: false) else { return }
        let id = model.scenario?.id
        model.setClockToNow()
        var t = Target(type: targetType, position: lkp, time: lkpTime)
        t.drogued = drogued
        t.applyDefaultLeeway()
        t.fixErrorNM = fixError
        model.openScenario.targets = [t]
        model.selectedTargetID = t.id
        if fetchEnv {
            _ = try? await model.fetchOpenData(wind: .gem, currents: .ciopsEast)
        }
        // The wizard can be cancelled, and the scenario closed, during the download.
        guard model.scenario?.id == id else { return }
        let datum = model.scenario.flatMap { model.drift[t.id]?.datum(at: $0.datumTime) } ?? lkp
        let sru = SRU(name: "SRU-1", sruType: sruType, searchTarget: targetType, speedKnots: sruSpeed,
                      enduranceHours: endurance, safetyFactor: Catalog.defaultCorrectionFactor(sruType: sruType),
                      pattern: SearchPattern(type: pattern, csp: datum))
        model.openScenario.srus = [sru]
        model.centerOnTargets()
        model.save()
        model.wizard = WizardDraft()
        dismiss()
    }
}

extension View {
    /// Asks what to do with an imported scenario whose case and scenario name are already saved.
    func importConflictAlert(conflict: Binding<Scenario?>, resolve: @escaping (Scenario, _ replace: Bool) -> Void) -> some View {
        alert(conflict.wrappedValue.map { "\($0.caseName) · \($0.name) already exists" } ?? "",
              isPresented: Binding(get: { conflict.wrappedValue != nil }, set: { if !$0 { conflict.wrappedValue = nil } }),
              presenting: conflict.wrappedValue) { s in
            Button("Keep Both") { resolve(s, false) }
            Button("Replace", role: .destructive) { resolve(s, true) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Keep Both saves the imported scenario under a new name. Replace overwrites the saved scenario.")
        }
    }
}
