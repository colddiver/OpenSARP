import SwiftUI
import UIKit

/// "Print Case": builds a PDF case report (scenario, targets & datums, environment, SRUs & POD, notes)
/// with a picture of the map; shared through the system share sheet / AirPrint.
struct ReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var includeMap = true
    @State private var includeEnvironment = true
    @State private var includeSRUDetails = true
    @State private var includeNotes = true
    @State private var pdfURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section("Contents") {
                    Toggle("Map", isOn: $includeMap)
                    Toggle("Wind and current data", isOn: $includeEnvironment)
                    Toggle("SRU tasking details", isOn: $includeSRUDetails)
                    Toggle("Notes", isOn: $includeNotes)
                }
                Section {
                    Button("Generate PDF") { pdfURL = makePDF() }
                    if let pdfURL {
                        ShareLink(item: pdfURL) { Label("Share / Print \(pdfURL.lastPathComponent)", systemImage: "square.and.arrow.up") }
                    }
                }
            }
            .navigationTitle("Print Case")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func makePDF() -> URL? {
        guard let s = model.scenario else { return nil }
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)   // US Letter
        let margin: CGFloat = 40
        let url = FileManager.default.temporaryDirectory
            .appending(path: CaseStore.safe("\(s.caseName)-\(s.name)") + ".pdf")
        let mapImage = includeMap ? model.snapshotProvider?() : nil
        let mapCredits = Attribution.forMap(model, plain: true)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let data = renderer.pdfData { ctx in
            var y: CGFloat = 0
            func newPage() { ctx.beginPage(); y = margin }
            func ensure(_ h: CGFloat) { if y + h > page.height - margin { newPage() } }
            func text(_ str: String, font: UIFont = .systemFont(ofSize: 10), color: UIColor = .black, gap: CGFloat = 3) {
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
                let rect = (str as NSString).boundingRect(with: CGSize(width: page.width - 2 * margin, height: .greatestFiniteMagnitude),
                                                          options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
                ensure(rect.height)
                (str as NSString).draw(with: CGRect(x: margin, y: y, width: page.width - 2 * margin, height: rect.height),
                                       options: .usesLineFragmentOrigin, attributes: attrs, context: nil)
                y += rect.height + gap
            }
            func heading(_ str: String) { y += 6; text(str, font: .boldSystemFont(ofSize: 13), gap: 5) }

            newPage()
            text("OpenSARP Case Report", font: .boldSystemFont(ofSize: 20), gap: 6)
            text("Case \(s.caseName) — Scenario \(s.name)\(s.isTraining ? " (TRAINING)" : "")", font: .systemFont(ofSize: 13))
            text("Scenario clock \(s.clock.zulu) · printed \(Date().zulu)" + (s.controller.isEmpty ? "" : " · SMC \(s.controller)"),
                 color: .darkGray)
            text("Drift model: \(s.settings.driftModel.rawValue) · step \(Int(s.settings.stepMinutes)) min · visibility \(String(format: "%.0f", s.settings.visibilityNM)) NM · sea \(String(format: "%.0f", s.settings.seaStateFeet)) ft",
                 color: .darkGray)

            if let img = mapImage {
                let w = page.width - 2 * margin
                let h = min(380, w * img.size.height / max(1, img.size.width))
                ensure(h + 6)
                img.draw(in: CGRect(x: margin, y: y, width: w, height: h))
                y += h + 4
                // The snapshot leaves out the on-screen credits: print them under it.
                for line in mapCredits { text(line, font: .systemFont(ofSize: 7), color: .darkGray, gap: 1) }
                y += 4
            }

            heading("Targets")
            for t in s.targets {
                text("\(t.displayName)\(t.deactivated ? " (deactivated)" : "")", font: .boldSystemFont(ofSize: 10))
                text("LKP \(CoordFormat.point(t.position)) at \(t.time.zulu) · X = \(t.initialErrorNM.nm) (fix \(t.fixErrorNM.nm), DR \(t.drErrorNM.nm))\(t.drogued ? " · drogued" : "")\(t.reverseDrift ? " · reverse drift" : "")")
                if t.useLeeway {
                    text(String(format: "Leeway %.1f%% W %+.2f kn, divergence %.0f°/%.0f° · MC class: %@",
                                t.leeway.percentOfWind, t.leeway.plusKnots, t.leeway.divergenceLeft, t.leeway.divergenceRight, t.leewayClass.name))
                }
                if let d = model.drift[t.id], let datum = d.datum(at: s.datumTime),
                   let r = d.datumRadius(at: s.datumTime, settings: s.settings, navError: model.navError) {
                    text("Datum \(CoordFormat.point(datum)) at \(s.datumTime.zulu) · E = \(Units.nm(r).nm)", font: .boldSystemFont(ofSize: 10))
                }
                if let mc = model.monteCarloFrames[t.id], let c = mc.centroid {
                    text(String(format: "Monte Carlo: %d particles, centroid %@, hull %.1f NM²", mc.positions.count, CoordFormat.point(c), PODCalculator.areaNM2(mc.hull)))
                }
                y += 3
            }

            if s.searchPolygon.count >= 3 {
                heading("Search area")
                text(String(format: "Polygon area %.1f NM²: ", PODCalculator.areaNM2(s.searchPolygon))
                     + s.searchPolygon.enumerated().map { "P\($0.offset + 1) \(CoordFormat.point($0.element))" }.joined(separator: "; "))
            }

            heading("Search and rescue units")
            if s.srus.isEmpty { text("None assigned.") }
            for sru in s.srus {
                let g = model.patternGeometry[sru.id]
                let w = model.sweeps[sru.id] ?? 0
                text("\(sru.name) — \(sru.typeName), \(sru.pattern.type.name)", font: .boldSystemFont(ofSize: 10))
                var line = "CSP \(CoordFormat.point(sru.pattern.csp)) · track \(String(format: "%03.0f", sru.pattern.trackBearing))°T · speed \(Int(sru.speedKnots)) kn · endurance \(String(format: "%.1f", sru.enduranceHours)) h"
                line += " · W \(Units.nm(w).nm)"
                if let g {
                    let sp = sru.pattern.autoSize ? PatternEngine.autoSized(sru, settings: s.settings) : sru.pattern
                    if sru.pattern.type != .customTrack && sp.trackSpacing > 0 { line += " · S \(Units.nm(sp.trackSpacing).nm)" }
                    line += String(format: " · C %.2f · POD %.0f%%", g.coverage, Catalog.pod(coverage: g.coverage, searches: sru.searchNumber) * 100)
                    line += " · track \(Units.nm(PatternEngine.trackLength(g.track)).nm)"
                }
                text(line)
                if includeSRUDetails {
                    let det = [sru.registration, sru.owner, sru.pob.isEmpty ? "" : "POB \(sru.pob)", sru.details].filter { !$0.isEmpty }
                    if !det.isEmpty { text(det.joined(separator: " · "), color: .darkGray) }
                    if let g, sru.pattern.type != .sector {
                        text("Waypoints: " + g.track.prefix(40).enumerated().map { "\($0.offset + 1) \(CoordFormat.point($0.element))" }.joined(separator: "; "),
                             font: .systemFont(ofSize: 8), color: .darkGray)
                    }
                }
                y += 3
            }
            if let pod = model.pod, !s.srus.isEmpty {
                text(String(format: "Total POD %.1f%% (%@)", pod.total * 100, pod.usedPolygon ? "over search polygon" : "over pattern areas"),
                     font: .boldSystemFont(ofSize: 11))
            }
            if let pos = model.monteCarloPOS {
                text(String(format: "Probability of success of the planned searches (Monte Carlo) %.1f%%", pos * 100), font: .boldSystemFont(ofSize: 11))
            }
            for c in s.searches where c.included {
                text("Searched, not found: \(c.name) \(c.start.zulu) – \(c.end.zulu), \(Units.nm(PatternEngine.trackLength(c.track)).nm) of track")
            }

            if includeEnvironment {
                heading("Environment")
                for (title, list) in [("Wind (from)", s.winds), ("Current (towards)", s.currents)] {
                    let stations = Set(list.map(\.station)).count
                    text("\(title): \(list.count) values at \(stations) stations", font: .boldSystemFont(ofSize: 10))
                    func row(_ o: EnvObservation) -> String {
                        String(format: "%@  %@  %03.0f°  %.1f kn  %@", o.time.zulu, CoordFormat.point(o.position), o.directionDeg, o.speedKnots, o.station)
                            + (o.isMeasured ? "  measured" : "") + (o.isActive ? "" : "  OFF")
                    }
                    let isSLDMB: (EnvObservation) -> Bool = { $0.station.hasPrefix("SLDMB ") }
                    for o in list.filter({ !$0.isOpenData && !isSLDMB($0) }).sorted(by: { $0.time < $1.time }).prefix(30) {
                        text(row(o), font: .monospacedDigitSystemFont(ofSize: 8, weight: .regular))
                    }
                    // As report_sldmb_data(): every SLDMB vector, by buoy.
                    let sldmb = Dictionary(grouping: list.filter(isSLDMB), by: \.station)
                    for name in sldmb.keys.sorted() {
                        let obs = sldmb[name]!.sorted { $0.time < $1.time }
                        text("\(name): \(obs.count) currents, \(obs.first!.time.zulu) – \(obs.last!.time.zulu)", font: .boldSystemFont(ofSize: 9))
                        for o in obs { text(row(o), font: .monospacedDigitSystemFont(ofSize: 8, weight: .regular), gap: 1) }
                    }
                    if Attribution.usesOpenMeteo(list) {
                        text("Includes gridded open data. " + Attribution.openMeteoPlain, font: .systemFont(ofSize: 8), color: .darkGray)
                    }
                    if Attribution.usesECCC(list) {
                        text(Attribution.ecccPlain, font: .systemFont(ofSize: 8), color: .darkGray)
                    }
                }
            }
            if includeNotes && !s.notes.isEmpty {
                heading("Notes")
                text(s.notes)
            }
            if !s.markers.isEmpty {
                heading("Markers")
                for m in s.markers { text("\(m.label)  \(CoordFormat.point(m.position))\(m.time.map { "  " + $0.zulu } ?? "")") }
            }
        }
        do { try data.write(to: url); return url } catch { return nil }
    }
}
