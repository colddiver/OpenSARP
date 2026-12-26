import SwiftUI

struct SRUManagerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let srus = model.scenario?.srus ?? []
        Form {
            Section("SRU list") {
                ForEach(srus) { s in
                    Button { model.selectedSRUID = s.id } label: {
                        HStack {
                            Image(systemName: Catalog.isSurfaceSRU(s.sruType) ? "ferry" : (Catalog.isHelicopter(s.sruType) ? "helicopter" : "airplane"))
                                .foregroundStyle(Color(uiColor: .named(s.color)))
                            VStack(alignment: .leading) {
                                Text(s.name)
                                Text("\(s.pattern.type.name) · \(s.typeName)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let p = model.pod?.perSRU.first(where: { $0.id == s.id }) {
                                Text(String(format: "POD %.0f%%", p.pod * 100)).font(.caption).monospacedDigit()
                            }
                            if model.selectedSRUID == s.id { Image(systemName: "checkmark") }
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .onDelete { model.openScenario.srus.remove(atOffsets: $0) }
                HStack {
                    Menu("New") {
                        Button { model.tool = .pick(.newSRU) } label: { Label("Tap CSP on map", systemImage: "hand.tap") }
                        Button { add(copy: false) } label: { Label("CSP at datum", systemImage: "smallcircle.filled.circle") }
                    }
                    Spacer()
                    Button("Duplicate") { add(copy: true) }.disabled(model.selectedSRUID == nil)
                    Spacer()
                    Button("Delete", role: .destructive) {
                        model.openScenario.srus.removeAll { $0.id == model.selectedSRUID }
                        model.selectedSRUID = nil
                    }.disabled(model.selectedSRUID == nil)
                }
                .buttonStyle(.borderless)
                if let pod = model.pod, !srus.isEmpty {
                    LabeledContent("Total POD", value: String(format: "%.1f %%", pod.total * 100))
                    Text(pod.usedPolygon ? "Over the search polygon." : "Over the combined pattern areas (no search polygon defined).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let pos = model.monteCarloPOS {
                    LabeledContent("POS over Monte Carlo particles", value: String(format: "%.1f %%", pos * 100))
                }
            }
            if let id = model.selectedSRUID, let i = srus.firstIndex(where: { $0.id == id }) {
                SRUDetail(id: id, fallback: srus[i])
            }
        }
    }

    private func add(copy: Bool) {
        guard let s = model.scenario else { return }
        guard copy, let src = s.srus.first(where: { $0.id == model.selectedSRUID }) else { model.addSRU(); return }
        var sru = src
        sru.id = UUID()
        sru.name = src.name + "-2"
        sru.color = Catalog.nextColour(after: s.srus.map(\.color))
        model.openScenario.srus.append(sru)
        model.selectedSRUID = sru.id
    }
}

struct SRUDetail: View {
    @Environment(AppModel.self) private var model
    /// Looked up by id: the SRU can be deleted (or the list reordered) while this view is
    /// still on screen, and a stale index would read past the end of the list.
    var id: UUID
    var fallback: SRU
    @State private var crawlMessage: String?

    var body: some View {
        let s = binding
        let sru = s.wrappedValue
        let settings = model.openScenario.settings
        let (fw, fv) = PatternEngine.corrections(sru, settings: settings)
        let uncorrected = Catalog.uncorrectedSweep(visibilityNM: settings.visibilityNM, sruType: sru.sruType, target: sru.searchTarget)
        let sweep = model.sweeps[sru.id] ?? 0
        let geo = model.patternGeometry[sru.id]

        Section("SRU details") {
            TextField("SRU ID", text: s.name)
            ColorChoice(name: s.color)
            Picker("Search target", selection: s.searchTarget) {
                ForEach(Catalog.searchTargets.indices, id: \.self) { Text(Catalog.searchTargets[$0]).tag($0) }
            }
            Picker("SRU type", selection: Binding(get: { sru.sruType }, set: { new in
                // As sru_ed_ui.c: switching between aircraft and vessel resets the correction factor,
                // and switching between fixed wing, helicopter and surface unit the search speed.
                if Catalog.isSurfaceSRU(new) != Catalog.isSurfaceSRU(sru.sruType) {
                    s.wrappedValue.safetyFactor = Catalog.defaultCorrectionFactor(sruType: new)
                }
                if Catalog.sruClass(new) != Catalog.sruClass(sru.sruType) {
                    s.wrappedValue.speedKnots = Catalog.defaultSearchSpeed(sruType: new)
                }
                if Catalog.isSurfaceSRU(new) != Catalog.isSurfaceSRU(sru.sruType) {
                    s.wrappedValue.pattern.sectorCSPChoice = nil
                    s.wrappedValue.pattern.sectorCSPAtCentre = Catalog.isSurfaceSRU(new)
                }
                s.wrappedValue.sruType = new
            })) {
                ForEach(Catalog.sruTypes.indices, id: \.self) { Text(Catalog.sruTypes[$0]).tag($0) }
            }
            if let alt = Catalog.searchAltitudeFeet(sruType: sru.sruType), let ceiling = settings.cloudCeilingFeet, alt >= ceiling {
                Label(String(format: "The search altitude (%.0f ft) is at or above the cloud ceiling (%.0f ft, Scenario settings). Choose a lower altitude.", alt, ceiling),
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
            NumberField(title: "Search speed", value: s.speedKnots, unit: "kn", digits: 0)
            Picker("Navigation", selection: Binding(get: { sru.navErrorType }, set: {
                s.wrappedValue.navErrorType = $0
                s.wrappedValue.navErrorNM = Catalog.navErrors[$0].nm
            })) {
                ForEach(Catalog.navErrors.indices, id: \.self) { Text(Catalog.navErrors[$0].name).tag($0) }
            }
            NumberField(title: "Navigation error Y", value: s.navErrorNM, unit: "NM")
            Stepper("Search number: \(sru.searchNumber)", value: s.searchNumber, in: 1...20)
            Toggle("Visible", isOn: s.visible)
        }

        Section {
            LabeledContent("Uncorrected sweep W₀", value: Units.nm(uncorrected).nm)
            if uncorrected <= 0 {
                // calc_sweep(): "Insufficient visibility." when the table gives no sweep width.
                Label("Insufficient visibility: the sweep width table gives no sweep width for this SRU type, search target and visibility.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).foregroundStyle(.orange)
            }
            Toggle("Automatic Fw / Fv", isOn: s.autoCorrections)
            if sru.autoCorrections {
                LabeledContent("Fw (weather)", value: String(format: "%.2f", fw))
                LabeledContent("Fv (speed)", value: String(format: "%.2f", fv))
            } else {
                NumberField(title: "Fw (weather)", value: s.fw)
                NumberField(title: "Fv (speed)", value: s.fv)
            }
            NumberField(title: "Ff (fatigue)", value: s.ff)
            LabeledContent("Corrected sweep W", value: Units.nm(sweep).nm)
            NumberField(title: "Coverage C", value: s.coverage)
            NumberField(title: "Endurance", value: s.enduranceHours, unit: "h", digits: 1)
            NumberField(title: "Correction factor", value: s.safetyFactor)
            if let geo {
                LabeledContent("POD", value: String(format: "%.1f %%", Catalog.pod(coverage: geo.coverage, searches: sru.searchNumber) * 100))
            }
        } header: { Text("SRU calculation") } footer: {
            Text("W = W₀ · Fw · Fv · Ff. Ff is 1.0, or 0.8 when the crew is fatigued. The correction factor scales on-scene endurance: 0.85 for aircraft (turns, navigation, checking sightings), 1.0 for vessels. If the SRU searches for several objects, plan for the one with the narrowest sweep width.")
        }

        Section {
            Toggle("Use transit time", isOn: s.useTransit)
            if sru.useTransit {
                NumberField(title: "Transit speed", value: s.transitSpeedKnots, unit: "kn", digits: 0)
                PositionField(title: "Start point / home base",
                              point: Binding(get: { sru.startPoint ?? sru.pattern.csp }, set: { s.wrappedValue.startPoint = $0 }),
                              pick: .sruStart(sru.id))
                PositionField(title: "Recovery point",
                              point: Binding(get: { sru.recoveryPoint ?? sru.startPoint ?? sru.pattern.csp }, set: { s.wrappedValue.recoveryPoint = $0 }),
                              pick: .sruRecovery(sru.id))
                if let geo {
                    let tt = PatternEngine.transitTime(sru, geometry: geo)
                    LabeledContent("Transit time", value: String(format: "%.1f h", tt / 3600))
                    LabeledContent("On-scene endurance", value: String(format: "%.1f h", (sru.enduranceHours - tt / 3600) * sru.safetyFactor))
                }
            }
        } header: { Text("Transit") } footer: {
            Text("On-scene endurance = (endurance − transit time) × correction factor. Moving the CSP changes the transit time, so check it after moving the pattern.")
        }

        Section {
            Picker("Pattern type", selection: Binding(get: { sru.pattern.type }, set: {
                s.wrappedValue.pattern.type = $0
                s.wrappedValue.pattern.autoSize = true
                if $0 == .customTrack { s.wrappedValue.pattern.customPoints = [] }
                // init_pattern(): a sector starts at the centre for vessels, on the perimeter for aircraft.
                if $0 == .sector {
                    s.wrappedValue.pattern.sectorCSPChoice = nil
                    s.wrappedValue.pattern.sectorCSPAtCentre = Catalog.isSurfaceSRU(sru.sruType)
                }
            })) {
                ForEach(PatternType.allCases) { Text($0.name).tag($0) }
            }
            PositionField(title: "Commence search point (CSP)", point: s.pattern.csp, pick: .csp(sru.id))
            NumberField(title: "Track / orientation", value: s.pattern.trackBearing, unit: "°T", digits: 0)
            if sru.pattern.type != .customTrack {
                Toggle("First turn to the right", isOn: s.pattern.turnRight)
            }
            if sru.pattern.type == .sector {
                Toggle("CSP at sector centre", isOn: Binding(
                    get: { sru.pattern.sectorCSPChoice ?? (sru.pattern.autoSize ? Catalog.isSurfaceSRU(sru.sruType) : sru.pattern.sectorCSPAtCentre) },
                    set: { s.wrappedValue.pattern.sectorCSPChoice = $0; s.wrappedValue.pattern.sectorCSPAtCentre = $0 }))
            }
            if sru.pattern.type == .parallelTrack || sru.pattern.type == .expandingSquare {
                Toggle("Permit overlap", isOn: Binding(get: { sru.permitOverlap ?? true },
                                                       set: { s.wrappedValue.permitOverlap = $0 ? nil : false }))
                if let others = overlapping(sru), !others.isEmpty {
                    Label("Overlaps \(others.joined(separator: ", ")), which doesn't permit overlap either.", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Toggle("Size pattern from endurance", isOn: s.pattern.autoSize)
            patternSizeFields(s)
            if let geo {
                let track = PatternEngine.trackLength(geo.track)
                LabeledContent("Track to fly", value: Units.nm(track).nm)
                if sru.speedKnots > 0 {
                    let need = track / Units.mps(knots: sru.speedKnots) / 3600
                    let available = (sru.enduranceHours - PatternEngine.transitTime(sru, geometry: geo) / 3600) * sru.safetyFactor
                    LabeledContent("Time to fly the pattern", value: String(format: "%.1f h", need))
                    // As the pattern editors' "> AVAILABLE" warning (partrack_ed_ui.c). CANSARP compares
                    // with the whole endurance; this compares with the on-scene endurance shown under
                    // Transit, which also takes off the transit time when it's used.
                    if need > available + 1.0 / 60 {
                        Label(String(format: "More than available: on-scene endurance is %.1f h.", max(0, available)),
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
                if geo.outline.count >= 3 {
                    LabeledContent("Area", value: String(format: "%.1f NM²", PODCalculator.areaNM2(geo.outline)))
                }
                LabeledContent("Coverage achieved", value: String(format: "%.2f", geo.coverage))
                if let end = geo.track.last { LabeledContent("End search point", value: CoordFormat.point(end)) }
            }
        } header: { Text("Search pattern") }

        Section {
            ZuluDatePicker(title: "Search starts", date: Binding(get: { sru.plannedStart(in: model.openScenario) },
                                                                 set: { s.wrappedValue.searchStart = $0 }))
            if let end = model.overlappingRecordedEnd(for: sru.id) {
                Button("Start after the recorded search (\(end.zulu))") { s.wrappedValue.searchStart = end }
            } else if sru.searchStart == nil {
                Text("Set a start to follow the search on the time slider.").font(.caption).foregroundStyle(.secondary)
            }
            if sru.searchStart != nil {
                Button("Start at the datum time") { s.wrappedValue.searchStart = nil }
            }
            if let rec = model.recordedSearch(for: sru.id) {
                Label("Recorded as searched (\(rec.start.zulu) – \(rec.end.zulu))", systemImage: "checkmark.circle")
                    .foregroundStyle(.green)
            } else {
                Button { model.recordSearch(sruID: sru.id) } label: { Label("Record as searched, not found", systemImage: "checklist") }
                    .disabled((geo?.track.count ?? 0) < 2)
            }
        } header: { Text("Search") } footer: {
            Text("With a search start set, the time slider shows the SRU on its track (dot) and, in Monte Carlo, the probability map changing as it searches. Recording a search freezes it where it was flown (dotted track) and starts the SRU's next search when it ends: move the pattern for that next search.")
        }

        Section("Resource details") {
            TextField("Registration", text: s.registration)
            TextField("Owner / agency", text: s.owner)
            TextField("POB", text: s.pob)
            TextField("Notes (equipment, frequencies, tasking)", text: s.details, axis: .vertical).lineLimit(3...8)
        }
    }

    @ViewBuilder
    private func patternSizeFields(_ s: Binding<SRU>) -> some View {
        let sru = s.wrappedValue
        let auto = sru.pattern.autoSize
        let p = auto ? PatternEngine.autoSized(sru, settings: model.openScenario.settings) : sru.pattern
        let nmBinding: (WritableKeyPath<SearchPattern, Double>) -> Binding<Double> = { kp in
            Binding(get: { Units.nm(p[keyPath: kp]) }, set: {
                var np = p
                np[keyPath: kp] = Units.metres(nm: $0)
                np.autoSize = false
                if np.type == .parallelTrack {
                    np.totalTrack = Double(np.trackCount) * (np.trackLength + np.trackSpacing) - np.trackSpacing
                }
                s.wrappedValue.pattern = np
            })
        }
        switch sru.pattern.type {
        case .parallelTrack:
            NumberField(title: "Track spacing S", value: nmBinding(\.trackSpacing), unit: "NM")
            NumberField(title: "Track length", value: nmBinding(\.trackLength), unit: "NM")
            Stepper("Tracks: \(p.trackCount)", value: Binding(get: { p.trackCount }, set: {
                var np = p; np.trackCount = max(1, $0); np.autoSize = false
                np.totalTrack = Double(np.trackCount) * (np.trackLength + np.trackSpacing) - np.trackSpacing
                s.wrappedValue.pattern = np
            }), in: 1...500)
        case .expandingSquare:
            NumberField(title: "Track spacing S", value: Binding(get: { Units.nm(p.trackSpacing) }, set: {
                var np = p; np.trackSpacing = Units.metres(nm: $0); np.autoSize = false
                PatternEngine.sizeExpandingSquare(&np); s.wrappedValue.pattern = np
            }), unit: "NM")
            NumberField(title: "Total track", value: Binding(get: { Units.nm(p.totalTrack) }, set: {
                var np = p; np.totalTrack = Units.metres(nm: $0); np.autoSize = false
                PatternEngine.sizeExpandingSquare(&np); s.wrappedValue.pattern = np
            }), unit: "NM")
            LabeledContent("Legs", value: "\(p.trackCount)")
        case .sector:
            NumberField(title: "Radius", value: nmBinding(\.trackLength), unit: "NM")
        case .customTrack:
            // Coast crawl (custtrack_ed_ui.c): CANSARP used the pattern orientation for the coast side.
            Picker("Coast on the", selection: s.pattern.turnRight) {
                Text("Right").tag(true)
                Text("Left").tag(false)
            }
            .pickerStyle(.segmented)
            Button { coastCrawl(s) } label: { Label("Coast crawl from the CSP", systemImage: "water.waves") }
                .disabled(Coastline.shared == nil || (model.sweeps[sru.id] ?? 0) <= 0)
            if let crawlMessage { Text(crawlMessage).font(.caption).foregroundStyle(.secondary) }
            Button(model.tool == .pick(.customTrack(sru.id)) ? "Stop adding points" : "Add track-line points on map") {
                model.tool = model.tool == .pick(.customTrack(sru.id)) ? .pan : .pick(.customTrack(sru.id))
            }
            // Points can also be typed (as CANSARP's custom track editor) and inserted between others.
            // With "Size pattern from endurance" on and fewer than two points, the track shown is a
            // placeholder: typing a point keeps the placeholder's points and switches sizing off.
            let pts = p.customPoints
            ForEach(pts.indices, id: \.self) { i in
                PositionField(title: "Point \(i + 1)", point: Binding(get: { pts[i] }, set: { v in
                    var np = p; np.customPoints[i] = v; np.autoSize = false; Self.syncCSP(&np); s.wrappedValue.pattern = np
                }))
                .contextMenu {
                    Button { insertCustomPoint(s, p, at: i) } label: { Label("Insert point before", systemImage: "plus") }
                    Button(role: .destructive) {
                        var np = p; np.customPoints.remove(at: i); np.autoSize = false; Self.syncCSP(&np); s.wrappedValue.pattern = np
                    } label: { Label("Delete point", systemImage: "trash") }
                }
            }
            Button { insertCustomPoint(s, p, at: pts.count) } label: { Label("Add point at the end", systemImage: "plus") }
            if !sru.pattern.customPoints.isEmpty {
                Text("Touch and hold a point to insert a point before it or delete it.").font(.caption).foregroundStyle(.secondary)
                Button("Clear track line", role: .destructive) { s.wrappedValue.pattern.customPoints = [] }
            }
        }
    }

    /// Other parallel-track and expanding-square patterns this one overlaps when neither permits
    /// overlap (check_for_overlaps()). Nil when this SRU permits overlap.
    private func overlapping(_ sru: SRU) -> [String]? {
        guard sru.permitOverlap == false, let g = model.patternGeometry[sru.id], let srus = model.scenario?.srus else { return nil }
        return srus.filter { o in
            o.id != sru.id && o.permitOverlap == false
                && (o.pattern.type == .parallelTrack || o.pattern.type == .expandingSquare)
                && model.patternGeometry[o.id].map { PatternEngine.outlinesOverlap(g.outline, $0.outline) } == true
        }.map(\.name)
    }

    /// Replaces the custom track with a coast crawl from the CSP, W/2 off the shore, for the
    /// SRU's available track.
    private func coastCrawl(_ s: Binding<SRU>) {
        let sru = s.wrappedValue
        guard let w = model.sweeps[sru.id], w > 0 else { return }
        let transit = model.patternGeometry[sru.id].map { PatternEngine.transitTime(sru, geometry: $0) } ?? 0
        let total = PatternEngine.availableTrack(sru, transit: transit)
        guard total > 0 else { crawlMessage = "No track available: check the endurance and transit."; return }
        do {
            let pts = try CoastCrawl.track(from: sru.pattern.csp, sweep: w, totalTrack: total, landOnRight: sru.pattern.turnRight)
            guard pts.count >= 2 else { crawlMessage = "The crawl couldn't leave the CSP: move it further out from the shore."; return }
            var np = sru.pattern
            np.customPoints = pts
            np.autoSize = false
            s.wrappedValue.pattern = np
            let flown = PatternEngine.trackLength(pts)
            crawlMessage = String(format: "%d turning points, %.1f NM", pts.count, Units.nm(flown))
                + (flown < total * 0.98
                   ? String(format: " of %.1f NM available: it stopped back at its start (island) or where the coast closes in.", Units.nm(total))
                   : ".")
        } catch CoastCrawl.Failure.onLand {
            crawlMessage = "The CSP is on land."
        } catch CoastCrawl.Failure.tooFarFromCoast(let nm) {
            crawlMessage = String(format: "Put the CSP within %.1f NM of the coast to crawl.", nm)
        } catch {
            crawlMessage = "No coastline available."
        }
    }

    /// New custom-track point: halfway between its neighbours, or 1 NM on from the last point
    /// (along the last leg, or the track bearing).
    private func insertCustomPoint(_ s: Binding<SRU>, _ p: SearchPattern, at i: Int) {
        var np = p
        let pts = np.customPoints
        let q: GeoPoint
        if pts.isEmpty {
            q = np.csp
        } else if i > 0, i < pts.count {
            q = pts[i - 1].moved(bearing: pts[i - 1].bearing(to: pts[i]), distance: pts[i - 1].distance(to: pts[i]) / 2)
        } else if i == 0 {
            q = pts[0].moved(bearing: np.trackBearing + 180, distance: Units.metres(nm: 1))
        } else {
            let last = pts[pts.count - 1]
            let brg = pts.count > 1 ? pts[pts.count - 2].bearing(to: last) : np.trackBearing
            q = last.moved(bearing: brg, distance: Units.metres(nm: 1))
        }
        np.customPoints.insert(q, at: i)
        np.autoSize = false
        Self.syncCSP(&np)
        s.wrappedValue.pattern = np
    }

    /// A custom track starts at the CSP: keep the CSP on point 1 when points are typed,
    /// inserted or deleted.
    private static func syncCSP(_ p: inout SearchPattern) {
        if let first = p.customPoints.first { p.csp = first }
    }

    private var binding: Binding<SRU> {
        Binding(get: { model.scenario?.srus.first { $0.id == id } ?? fallback },
                set: { v in if let i = model.scenario?.srus.firstIndex(where: { $0.id == id }) { model.openScenario.srus[i] = v } })
    }
}
