import SwiftUI

/// Searches planned and carried out, and their effect on the Monte Carlo probabilities.
struct SearchesManagerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.openScenario
        let targets = s.targets.filter { !$0.deactivated && !$0.reverseDrift }
        Form {
            if !s.settings.driftModel.usesMonteCarlo {
                Section {
                    Label("Search probabilities use the Monte Carlo model. Choose Monte Carlo or Both in Scenario settings.",
                          systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.orange)
                }
            }

            Section {
                ForEach(targets) { t in
                    let f = model.monteCarloFrames[t.id]
                    VStack(alignment: .leading, spacing: 4) {
                        Label(t.displayName, systemImage: "circle.fill")
                            .foregroundStyle(Color(uiColor: .named(t.color)))
                            .font(.callout.weight(.semibold))
                        if let prior = model.objectShares.prior[t.id] {
                            let now = model.objectShares.posterior[t.id] ?? prior
                            LabeledContent("Likelihood", value: f?.searchesApplied ?? 0 > 0
                                ? String(format: "%.0f %% → %.0f %% now", prior * 100, now * 100) : String(format: "%.0f %%", prior * 100))
                        }
                        if let f {
                            LabeledContent("Searches done (by \(f.time.zulu))", value: f.searchesApplied == 0 ? "none"
                                : String(format: "%d · POS %.0f %%", f.searchesApplied, f.cumulativePOS * 100))
                        }
                        if let p = model.plannedPOS?.perTarget[t.id] {
                            LabeledContent("Planned searches, if it is this", value: String(format: "POS %.0f %%", p * 100))
                        }
                        Stepper(value: Binding(get: { t.likelihood }, set: { v in
                            if let i = model.openScenario.targets.firstIndex(where: { $0.id == t.id }) { model.openScenario.targets[i].likelihood = v }
                        }), in: 0...10, step: 0.5) {
                            Text(String(format: "Relative likelihood %.1f", t.likelihood)).font(.caption)
                        }
                    }
                }
                if targets.count > 1 {
                    if model.monteCarloFrames.values.contains(where: { $0.searchesApplied > 0 }) {
                        LabeledContent("Searches done, all objects", value: String(format: "POS %.0f %%", model.objectShares.cumulativePOS * 100))
                    }
                    if let p = model.plannedPOS?.overall {
                        LabeledContent("Planned searches, all objects", value: String(format: "POS %.0f %%", p * 100))
                    }
                }
                if let g = model.probabilityGrid {
                    ProbabilityLegend(grid: g)
                }
            } header: { Text("Search objects") } footer: {
Text("The search objects are the possible answers to what is out there (vessel afloat, raft, people in the water…), with their relative likelihood. A search lowers the likelihood of the objects it would have detected — a raft much faster than a person in the water — and, within each object, the probability where it passed. POS \"if it is this\" is for that object alone; \"all objects\" weighs them by their likelihood.")
            }

            Section {
                let srus = s.srus.filter(\.visible)
                if srus.isEmpty { Text("No visible SRU").foregroundStyle(.secondary) }
                ForEach(srus) { sru in PlannedSearchRow(sru: sru, targets: targets) }
                @Bindable var m = model
                Toggle("Show their effect on the map as they fly", isOn: $m.previewPlannedSearches)
            } header: { Text("Planned (visible SRUs)") } footer: {
                Text("Each SRU runs its pattern at search speed from its search start. Move the time slider to follow it on its track (dot): with the toggle on, the probability map changes as it searches, as if it found nothing. Record a search once it has been carried out without finding the object.")
            }

            Section("Carried out, not found") {
                if s.searches.isEmpty { Text("No searches recorded").foregroundStyle(.secondary) }
                ForEach(s.searches.sorted { $0.start < $1.start }) { c in
                    CompletedSearchRow(c: c, targets: targets)
                }
            }
        }
    }
}

/// Heat scale of the probability map and the size of its 50 % / 90 % areas.
struct ProbabilityLegend: View {
    var grid: ProbabilityGrid

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LinearGradient(colors: stride(from: 0.0, through: 1, by: 0.125).map { Color(uiColor: ProbabilityGridOverlay.colour($0)) },
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 10).clipShape(Capsule())
            HStack {
                Text("Low"); Spacer()
                Text(String(format: "%.1f %% a cell and up", grid.colourScaleTop * 100))
            }
            .font(.caption).foregroundStyle(.secondary)
            Text(String(format: "50 %% in %.1f NM² (solid outline), 90 %% in %.1f NM² (dashed) · cells %.2f NM",
                        Double(grid.cells50) * grid.cellAreaNM2, Double(grid.cells90) * grid.cellAreaNM2, Units.nm(grid.cellSize)))
                .font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PlannedSearchRow: View {
    @Environment(AppModel.self) private var model
    var sru: SRU
    var targets: [Target]

    var body: some View {
        let s = model.openScenario
        let g = model.patternGeometry[sru.id]
        let start = sru.plannedStart(in: s)
        let hours = g.map { PatternEngine.trackLength($0.track) / max(0.1, Units.mps(knots: sru.speedKnots)) / 3600 } ?? 0
        VStack(alignment: .leading, spacing: 6) {
            Label(sru.name, systemImage: "airplane")
                .foregroundStyle(Color(uiColor: .named(sru.color)))
                .font(.callout.weight(.semibold))
            ZuluDatePicker(title: "Search starts", date: Binding(get: { start }, set: { v in
                if let i = model.openScenario.srus.firstIndex(where: { $0.id == sru.id }) { model.openScenario.srus[i].searchStart = v }
            }))
            Text(String(format: "%.1f h on the pattern, ends %@", hours, start.addingTimeInterval(hours * 3600).zulu))
                .font(.caption).foregroundStyle(.secondary)
            if let end = model.overlappingRecordedEnd(for: sru.id) {
                Button("Start after the recorded search (\(end.zulu))") {
                    if let i = model.openScenario.srus.firstIndex(where: { $0.id == sru.id }) { model.openScenario.srus[i].searchStart = end }
                }
                .font(.caption)
            } else if sru.searchStart == nil {
                Text("Starts at the datum time (clock + projection) until set. Set a start to follow the search on the time slider.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(targets) { t in
                if let p = model.plannedPOS?.perSRU[sru.id]?[t.id] {
                    LabeledContent(t.displayName, value: String(format: "POS %.0f %%", p * 100)).font(.caption)
                }
            }
            if let rec = model.recordedSearch(for: sru.id) {
                Label("Recorded \(rec.start.zulu)", systemImage: "checkmark.circle").font(.caption).foregroundStyle(.green)
            } else {
                Button { model.recordSearch(sruID: sru.id) } label: {
                    Label("Record as searched, not found", systemImage: "checklist")
                }
                .disabled((g?.track.count ?? 0) < 2)
            }
        }
        .padding(.vertical, 2)
    }
}

struct CompletedSearchRow: View {
    @Environment(AppModel.self) private var model
    var c: CompletedSearch
    var targets: [Target]

    var body: some View {
        let selected = model.selectedSearchID == c.id
        VStack(alignment: .leading, spacing: 6) {
            Button { model.selectedSearchID = selected ? nil : c.id } label: {
                HStack {
                    Image(systemName: c.included ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(Color(uiColor: .named(c.sru.color)))
                    VStack(alignment: .leading) {
                        Text(c.name)
                        Text("\(c.start.zulu) – \(c.end.zulu) · \(Units.nm(PatternEngine.trackLength(c.track)).nm) · \(c.sru.pattern.type.name)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: selected ? "chevron.up" : "chevron.down").foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(.primary)
            ForEach(targets) { t in
                if let pod = model.searchEffort?.pod(of: c.id, target: t.id) {
                    LabeledContent(t.displayName, value: String(format: "POD %.0f %% (W %@)", pod * 100,
                                                                Units.nm(c.sweep(forTargetType: t.type)).nm))
                        .font(.caption)
                }
            }
            if selected { details }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder private var details: some View {
        let b = binding
        Toggle("Include in probabilities", isOn: b.included)
        ZuluDatePicker(title: "Started", date: b.start)
        NumberField(title: "Visibility", value: b.visibilityNM, unit: "NM", digits: 0)
        NumberField(title: "Sea state", value: b.seaStateFeet, unit: "ft", digits: 0)
        TextField("Notes", text: b.notes, axis: .vertical).lineLimit(1...4)
        Button("Delete search record", role: .destructive) {
            model.openScenario.searches.removeAll { $0.id == c.id }
            model.selectedSearchID = nil
        }
    }

    private var binding: Binding<CompletedSearch> {
        Binding(get: { model.openScenario.searches.first { $0.id == c.id } ?? c },
                set: { v in
                    if let i = model.openScenario.searches.firstIndex(where: { $0.id == c.id }) { model.openScenario.searches[i] = v }
                })
    }
}
