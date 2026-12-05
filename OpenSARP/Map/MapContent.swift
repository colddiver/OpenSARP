import MapKit
import UIKit

struct LineStyle {
    var color: UIColor
    var width: CGFloat = 2
    var dash: [NSNumber]? = nil
    var fill: UIColor? = nil
    /// Scenario object the shape belongs to (tapping it opens that object).
    var owner: PinKind? = nil
}

final class StyledPolyline: MKPolyline { var style = LineStyle(color: .black) }
final class StyledPolygon: MKPolygon { var style = LineStyle(color: .black) }
final class StyledCircle: MKCircle { var style = LineStyle(color: .black) }

/// Monte Carlo particles of one search object. Each particle's opacity follows its
/// probability, so particles in well searched water fade out.
nonisolated final class ParticleCloudOverlay: NSObject, MKOverlay {
    let points: [MKMapPoint]
    /// Opacity factor per particle (weight relative to the heaviest, 0…1).
    let strength: [Double]
    let color: UIColor
    let showPoints: Bool
    let boundingMapRect: MKMapRect
    let coordinate: CLLocationCoordinate2D

    var owner: PinKind?

    init(frame: EnsembleFrame, color: UIColor, showPoints: Bool) {
        points = frame.positions.map { MKMapPoint($0.coordinate) }
        let maxW = frame.weights.max() ?? 0
        strength = frame.weights.map { maxW > 0 ? $0 / maxW : 1 }
        self.color = color
        self.showPoints = showPoints
        var rect = MKMapRect.null
        for p in points { rect = rect.union(MKMapRect(origin: p, size: MKMapSize(width: 0, height: 0))) }
        boundingMapRect = rect.isNull ? .null : rect.insetBy(dx: -2000, dy: -2000)
        coordinate = MKMapPoint(x: boundingMapRect.midX, y: boundingMapRect.midY).coordinate
    }
}

nonisolated final class ParticleCloudRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in ctx: CGContext) {
        guard let o = overlay as? ParticleCloudOverlay, o.showPoints else { return }
        let r = 1.6 / zoomScale
        let area = mapRect.insetBy(dx: -r, dy: -r)
        // Four opacity steps keep the fill colour changes few.
        for step in 1...4 {
            let lo = Double(step - 1) / 4, hi = Double(step) / 4
            ctx.setFillColor(o.color.withAlphaComponent(0.15 + 0.7 * CGFloat(hi)).cgColor)
            for (p, s) in zip(o.points, o.strength) where s > lo && s <= hi && area.contains(p) {
                let pt = point(for: p)
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r))
            }
        }
        // Particles with practically no probability left: hollow.
        ctx.setStrokeColor(o.color.withAlphaComponent(0.35).cgColor)
        ctx.setLineWidth(0.6 / zoomScale)
        for (p, s) in zip(o.points, o.strength) where s <= 0 && area.contains(p) {
            let pt = point(for: p)
            ctx.strokeEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r))
        }
    }
}

/// The swath an SRU sweeps along its track: the track W (corrected sweep width) wide, as
/// CANSARP's searched-swath display. Width in map points at the track's mean latitude.
nonisolated final class SwathOverlay: NSObject, MKOverlay {
    let points: [MKMapPoint]
    let width: Double
    let color: UIColor
    let boundingMapRect: MKMapRect
    let coordinate: CLLocationCoordinate2D

    init(track: [GeoPoint], sweep: Double, color: UIColor) {
        points = track.map { MKMapPoint($0.coordinate) }
        let lat = track.isEmpty ? 0 : track.map(\.lat).reduce(0, +) / Double(track.count)
        width = sweep * MKMapPointsPerMeterAtLatitude(lat)
        self.color = color
        var rect = MKMapRect.null
        for p in points { rect = rect.union(MKMapRect(origin: p, size: MKMapSize(width: 0, height: 0))) }
        boundingMapRect = rect.isNull ? .null : rect.insetBy(dx: -width, dy: -width)
        coordinate = MKMapPoint(x: boundingMapRect.midX, y: boundingMapRect.midY).coordinate
    }
}

nonisolated final class SwathRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in ctx: CGContext) {
        guard let o = overlay as? SwathOverlay, o.points.count >= 2 else { return }
        let path = CGMutablePath()
        path.addLines(between: o.points.map { point(for: $0) })
        // One stroke of the whole track, so passes that overlap don't darken.
        ctx.addPath(path)
        ctx.setLineWidth(o.width)
        ctx.setLineCap(.butt)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(o.color.withAlphaComponent(0.22).cgColor)
        ctx.strokePath()
    }
}

/// The probability map (all search objects), cells coloured on a heat scale up to the 98th
/// percentile cell; the 50 % and 90 % areas are outlined.
nonisolated final class ProbabilityGridOverlay: NSObject, MKOverlay {
    let grid: ProbabilityGrid
    /// Cell outlines in map points with their probability.
    let cells: [([MKMapPoint], Double)]
    let boundingMapRect: MKMapRect
    let coordinate: CLLocationCoordinate2D
    /// Probability at the top of the colour scale.
    let top: Double

    init(_ grid: ProbabilityGrid) {
        self.grid = grid
        top = grid.colourScaleTop
        cells = grid.cells.map { c in (grid.corners(c).map { MKMapPoint($0.coordinate) }, c.probability) }
        var rect = MKMapRect.null
        for (pts, _) in cells { for q in pts { rect = rect.union(MKMapRect(origin: q, size: MKMapSize(width: 0, height: 0))) } }
        boundingMapRect = rect.isNull ? .null : rect.insetBy(dx: -1000, dy: -1000)
        coordinate = MKMapPoint(x: boundingMapRect.midX, y: boundingMapRect.midY).coordinate
    }

    /// Heat colour for a probability relative to the maximum (blue → cyan → green → yellow → red).
    static func colour(_ f: Double) -> UIColor {
        let stops: [(Double, (CGFloat, CGFloat, CGFloat))] = [
            (0, (0.15, 0.3, 1)), (0.25, (0, 0.8, 1)), (0.5, (0.2, 0.85, 0.2)), (0.75, (1, 0.85, 0)), (1, (0.95, 0.1, 0.05)),
        ]
        let x = max(0, min(1, f))
        var k = 1
        while k < stops.count - 1 && stops[k].0 < x { k += 1 }
        let (x0, a) = stops[k - 1], (x1, b) = stops[k]
        let t = CGFloat((x - x0) / (x1 - x0))
        return UIColor(red: a.0 + (b.0 - a.0) * t, green: a.1 + (b.1 - a.1) * t, blue: a.2 + (b.2 - a.2) * t, alpha: 1)
    }
}

nonisolated final class ProbabilityGridRenderer: MKOverlayRenderer {
    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in ctx: CGContext) {
        guard let o = overlay as? ProbabilityGridOverlay, o.grid.maxProbability > 0 else { return }
        let g = o.grid
        let top = max(o.top, 1e-12)
        for (pts, p) in o.cells {
            let f = min(1, p / top)
            ctx.setFillColor(ProbabilityGridOverlay.colour(f).withAlphaComponent(0.2 + 0.3 * CGFloat(f)).cgColor)
            ctx.addLines(between: pts.map { point(for: $0) })
            ctx.closePath()
            ctx.fillPath()
        }
        // Edges of the 50 % (solid) and 90 % (dashed) areas: cell sides between a cell inside
        // and one outside.
        let lookup = Dictionary(uniqueKeysWithValues: zip(g.cells.map { "\($0.col),\($0.row)" }, g.cells.map(\.probability)))
        func p(_ c: Int, _ r: Int) -> Double { lookup["\(c),\(r)"] ?? 0 }
        for (threshold, dash) in [(g.threshold50, [CGFloat]()), (g.threshold90, [6 / zoomScale, 4 / zoomScale])] {
            ctx.setStrokeColor(UIColor.black.withAlphaComponent(0.7).cgColor)
            ctx.setLineWidth(1.5 / zoomScale)
            ctx.setLineDash(phase: 0, lengths: dash)
            for (cell, (pts, _)) in zip(g.cells, o.cells) where cell.probability >= threshold {
                let (c, r) = (cell.col, cell.row)
                let pp = pts.map { point(for: $0) }   // corners: (x0,y0) (x1,y0) (x1,y1) (x0,y1)
                if p(c, r - 1) < threshold { ctx.move(to: pp[0]); ctx.addLine(to: pp[1]) }
                if p(c + 1, r) < threshold { ctx.move(to: pp[1]); ctx.addLine(to: pp[2]) }
                if p(c, r + 1) < threshold { ctx.move(to: pp[2]); ctx.addLine(to: pp[3]) }
                if p(c - 1, r) < threshold { ctx.move(to: pp[3]); ctx.addLine(to: pp[0]) }
            }
            ctx.strokePath()
        }
    }
}

nonisolated enum PinKind: Equatable, Hashable, Sendable {
    case target(UUID)
    case datum(UUID)
    case monteCarloCentroid(UUID)
    case marker(UUID)
    case polygonVertex(Int)
    case waypoint(Int)
    case csp(UUID)
    case customTrackPoint(UUID, Int)
    case sruStart(UUID)
    case sruRecovery(UUID)
    case wind(UUID)
    case current(UUID)
    case ruler(Int)
    case label
    /// Overlay-only objects: a search pattern area/track and the search polygon area.
    case pattern(UUID)
    case polygon
    /// A recorded (completed) search's track.
    case search(UUID)
    /// Move / rotate / resize handle of the selected SRU's search pattern.
    case patternHandle(UUID, PatternHandle)
}

final class MapPin: NSObject, MKAnnotation {
    @objc dynamic var coordinate: CLLocationCoordinate2D
    var title: String?
    var subtitle: String?
    let kind: PinKind
    var symbol: String
    var color: UIColor
    var draggable: Bool
    var rotation: Double = 0
    var text: String?
    var size: CGFloat = 22
    /// Drawn on a white disc so editing handles stand out from data symbols.
    var handle = false
    /// Drawn as a wind or current arrow of this length (points) instead of the symbol,
    /// pointing along `rotation` (degrees true) from the station.
    var arrow: FlowView.Kind?
    var arrowLength: CGFloat = 0

    init(_ kind: PinKind, at c: CLLocationCoordinate2D, symbol: String, color: UIColor, title: String? = nil,
         subtitle: String? = nil, draggable: Bool = false) {
        self.kind = kind
        self.coordinate = c
        self.symbol = symbol
        self.color = color
        self.title = title
        self.subtitle = subtitle
        self.draggable = draggable
    }

    /// Arrow length proportional to speed: 6 pt per knot of wind, 60 pt per knot of current,
    /// between 14 and 150 pt.
    static func arrowLength(knots: Double, kind: FlowView.Kind) -> CGFloat {
        min(150, max(14, CGFloat(knots) * (kind == .wind ? 6 : 60)))
    }
}

extension UIColor {
    static func named(_ name: String) -> UIColor {
        switch name.lowercased() {
        case "red": .systemRed
        case "orange": .systemOrange
        case "yellow": .systemYellow
        case "green": .systemGreen
        case "mint": .systemMint
        case "teal": .systemTeal
        case "cyan": .systemCyan
        case "blue": .systemBlue
        case "indigo": .systemIndigo
        case "purple": .systemPurple
        case "pink": .systemPink
        case "brown": .systemBrown
        case "black": .black
        case "white": .white
        default: .systemRed
        }
    }
}

/// Builds every overlay and annotation for the current scenario.
@MainActor
enum MapContentBuilder {
    static func build(_ model: AppModel) -> (overlays: [MKOverlay], pins: [MapPin]) {
        var overlays: [MKOverlay] = []
        var pins: [MapPin] = []
        let o = model.options
        guard let s = model.scenario else { return (overlays, pins) }

        func line(_ pts: [GeoPoint], _ style: LineStyle) {
            guard pts.count >= 2 else { return }
            let l = StyledPolyline(coordinates: pts.map(\.coordinate), count: pts.count)
            l.style = style
            overlays.append(l)
        }
        func polygon(_ pts: [GeoPoint], _ style: LineStyle) {
            guard pts.count >= 3 else { return }
            let p = StyledPolygon(coordinates: pts.map(\.coordinate), count: pts.count)
            p.style = style
            overlays.append(p)
        }
        func sruDot(_ tt: TimedTrack, at time: Date, colour c: UIColor, kind: PinKind, name: String, recorded: Bool = false) {
            guard let here = tt.position(at: time) else { return }
            let flown = tt.truncated(at: time).points
            line(flown, LineStyle(color: c, width: recorded ? 3 : 4, dash: recorded ? [1, 3] : nil, owner: kind))
            // A recorded search replays where it was flown: a ringed dot, apart from the plans.
            let pin = MapPin(kind, at: here.coordinate, symbol: recorded ? "checkmark.circle.fill" : "circle.fill", color: c, title: name,
                             subtitle: (recorded ? "Recorded search at " : "On the search pattern at ") + time.zulu)
            pin.size = 11
            pin.handle = true
            pin.text = name
            pins.append(pin)
        }
        func circle(_ c: GeoPoint, _ r: Double, _ style: LineStyle) {
            guard r > 0 else { return }
            let ci = StyledCircle(center: c.coordinate, radius: r)
            ci.style = style
            overlays.append(ci)
        }

        // Search polygon
        if o.showPolygon && !s.searchPolygon.isEmpty {
            let style = LineStyle(color: .systemPurple, width: 2, dash: [8, 4], fill: UIColor.systemPurple.withAlphaComponent(0.06), owner: .polygon)
            if s.searchPolygon.count >= 3 { polygon(s.searchPolygon, style) } else { line(s.searchPolygon, style) }
            for (i, p) in s.searchPolygon.enumerated() {
                let pin = MapPin(.polygonVertex(i), at: p.coordinate, symbol: "circle.fill", color: .systemPurple,
                                 title: "P\(i + 1)", draggable: true)
                pin.size = 14
                pin.text = "\(i + 1)"
                pins.append(pin)
            }
        }

        // Waypoints
        if o.showWaypoints && !s.waypoints.points.isEmpty {
            line(s.waypoints.points, LineStyle(color: .systemTeal, width: 2.5))
            for (i, p) in s.waypoints.points.enumerated() {
                let pin = MapPin(.waypoint(i), at: p.coordinate, symbol: "square.fill", color: .systemTeal,
                                 title: "WP\(i + 1)", draggable: true)
                pin.size = 14
                if s.waypoints.showLabels { pin.text = "WP\(i + 1)" }
                pins.append(pin)
            }
        }

        // Search patterns
        if o.showPatterns {
            for sru in s.srus where sru.visible {
                guard let g = model.patternGeometry[sru.id] else { continue }
                let c = UIColor.named(sru.color)
                if o.showSwaths, let w = model.sweeps[sru.id], w > 0, g.track.count >= 2 {
                    overlays.append(SwathOverlay(track: g.track, sweep: w, color: c))
                }
                if g.outline.count >= 3 {
                    polygon(g.outline, LineStyle(color: c, width: 1.5, dash: [6, 4], fill: c.withAlphaComponent(0.08), owner: .pattern(sru.id)))
                }
                line(g.track, LineStyle(color: c, width: 2, owner: .pattern(sru.id)))
                // The SRU on its track at the datum time, with the part flown so far drawn heavier.
                if let start = sru.searchStart {
                    let tt = TimedTrack(track: g.track, start: start, speedKnots: sru.speedKnots)
                    sruDot(tt, at: s.datumTime, colour: c, kind: .pattern(sru.id), name: sru.name)
                }
                if sru.id == model.selectedSRUID, let sw = model.sweeps[sru.id] {
                    let p = PatternEngine.effectivePattern(sru, settings: s.settings)
                    let handles = PatternEngine.handles(p, sweep: sw)
                    if let centre = handles.first(where: { $0.0 == .move })?.1, let rot = handles.first(where: { $0.0 == .rotate })?.1 {
                        line([centre, rot], LineStyle(color: c, width: 1, dash: [2, 3]))
                    }
                    for (h, at) in handles {
                        let (symbol, title, rotation): (String, String, Double) = switch h {
                        case .move: ("arrow.up.and.down.and.arrow.left.and.right", "Move pattern", 0)
                        case .rotate: ("arrow.clockwise", "Rotate pattern", 0)
                        case .length: ("arrow.left.and.right.circle.fill", "Leg length", p.trackBearing - 90)
                        case .width: ("arrow.left.and.right.circle.fill", "Add / remove legs", p.trackBearing + (p.turnRight ? 0 : 180))
                        case .size: (p.type == .sector ? "arrow.left.and.right.circle.fill" : "arrow.up.left.and.arrow.down.right.circle.fill",
                                     p.type == .sector ? "Sector radius" : "Add / remove legs",
                                     p.type == .sector ? p.trackBearing : p.trackBearing - 45)
                        }
                        let pin = MapPin(.patternHandle(sru.id, h), at: at.coordinate, symbol: symbol, color: c,
                                         title: title, subtitle: sru.name, draggable: true)
                        pin.size = 20
                        pin.rotation = rotation
                        pin.handle = true
                        pins.append(pin)
                    }
                }
                pins.append(MapPin(.csp(sru.id), at: sru.pattern.csp.coordinate, symbol: "flag.checkered", color: c,
                                   title: "CSP \(sru.name)", subtitle: sru.pattern.type.name, draggable: true))
                if sru.pattern.type == .customTrack {
                    for (i, p) in sru.pattern.customPoints.enumerated() where i > 0 {
                        let pin = MapPin(.customTrackPoint(sru.id, i), at: p.coordinate, symbol: "circle.fill", color: c,
                                         title: "\(sru.name) TL\(i)", draggable: true)
                        pin.size = 12
                        pins.append(pin)
                    }
                }
                if sru.useTransit {
                    let dash = LineStyle(color: c, width: 1.2, dash: [3, 5])
                    if let st = sru.startPoint {
                        line([st, sru.pattern.csp], dash)
                        pins.append(MapPin(.sruStart(sru.id), at: st.coordinate, symbol: "house.fill", color: c,
                                           title: "\(sru.name) start", draggable: true))
                    }
                    if let rp = sru.recoveryPoint, let end = g.track.last {
                        line([end, rp], dash)
                        pins.append(MapPin(.sruRecovery(sru.id), at: rp.coordinate, symbol: "arrow.down.to.line", color: c,
                                           title: "\(sru.name) recovery", draggable: true))
                    }
                }
            }
        }

        // Probability map (Monte Carlo, all search objects), under the clouds and tracks.
        if o.showTargets, o.showDrifts, s.settings.driftModel.usesMonteCarlo, s.settings.monteCarlo.showDensity,
           let g = model.probabilityGrid {
            overlays.append(ProbabilityGridOverlay(g))
        }

        // Searches carried out: their tracks, in the SRU colour, dotted.
        if o.showPatterns {
            for c in s.searches {
                let col = UIColor.named(c.sru.color).withAlphaComponent(c.included ? 0.8 : 0.3)
                if o.showSwaths, c.included, c.track.count >= 2 {
                    // Narrowest sweep over the scenario's search objects (plan for the hardest to see).
                    let types = Set(s.targets.filter { !$0.deactivated }.map(\.type))
                    let w = (types.isEmpty ? [c.sru.searchTarget] : Array(types)).map { c.sweep(forTargetType: $0) }.min() ?? 0
                    if w > 0 { overlays.append(SwathOverlay(track: c.track, sweep: w, color: UIColor.named(c.sru.color))) }
                }
                line(c.track, LineStyle(color: col, width: 2, dash: [1, 4], owner: .search(c.id)))
                sruDot(TimedTrack(track: c.track, start: c.start, speedKnots: c.sru.speedKnots), at: s.datumTime,
                       colour: col, kind: .search(c.id), name: "\(c.name) (recorded)", recorded: true)
            }
        }

        // Targets, CANSARP drift tracks and Monte Carlo clouds
        if o.showTargets {
            for t in s.targets {
                let c = UIColor.named(t.color)
                let pin = MapPin(.target(t.id), at: t.position.coordinate, symbol: "plus.circle.fill",
                                 color: t.deactivated ? .gray : c, title: t.displayName,
                                 subtitle: "LKP \(t.time.zulu)", draggable: true)
                pins.append(pin)
                if let e = t.releaseEnd, s.settings.driftModel.usesMonteCarlo {
                    line([t.position, e], LineStyle(color: c, width: 1.5, dash: [2, 4], owner: .target(t.id)))
                }
                if let a = t.seedArea, a.count >= 3, s.settings.driftModel.usesMonteCarlo {
                    polygon(a, LineStyle(color: c, width: 1.5, dash: [2, 4], fill: c.withAlphaComponent(0.05), owner: .target(t.id)))
                }
                guard !t.deactivated, o.showDrifts else { continue }

                if let mc = model.monteCarloFrames[t.id], s.settings.driftModel.usesMonteCarlo {
                    let mcs = s.settings.monteCarlo
                    let cloud = ParticleCloudOverlay(frame: mc, color: c, showPoints: mcs.showParticles)
                    cloud.owner = .target(t.id)
                    overlays.append(cloud)
                    if mcs.showHull { polygon(mc.hull, LineStyle(color: c, width: 1.5, dash: [10, 4], owner: .target(t.id))) }
                    if let cen = mc.centroid {
                        pins.append(MapPin(.monteCarloCentroid(t.id), at: cen.coordinate, symbol: "circle.circle", color: c,
                                           title: "MC centroid",
                                           subtitle: "\(mc.positions.count) particles\(mc.stranded > 0 ? ", \(mc.stranded) aground" : "") at \(mc.time.zulu)"))
                    }
                }

                if let d = model.drift[t.id], s.settings.driftModel.usesCANSARP, d.steps.count > 1 {
                    let np = d.particleCount
                    let datumTime = s.datumTime
                    // Track so far (solid) and the rest of the timeline (faint), split at the datum time.
                    let past = d.steps(through: datumTime)
                    let sign: Double = d.reverse ? -1 : 1
                    let future = (past.last.map { [$0] } ?? []) + d.steps.filter { $0.time.timeIntervalSince(datumTime) * sign > 0 }
                    for i in 0..<np {
                        line(past.map { $0.positions[i] }, LineStyle(color: c, width: i == 0 ? 2.5 : 1, dash: d.reverse ? [6, 4] : nil, owner: .target(t.id)))
                        line(future.map { $0.positions[i] }, LineStyle(color: c.withAlphaComponent(0.35), width: i == 0 ? 1.5 : 0.6, dash: [3, 4], owner: .target(t.id)))
                    }
                    var states: [(DriftStep, Bool)] = []   // (state, is datum)
                    if let st = past.last { states.append((st, true)) }
                    if o.showErrorEachStep, past.count > 2 {
                        let stride = max(1, (past.count - 1) / 24)
                        for j in Swift.stride(from: stride, to: past.count - 1, by: stride) { states.append((past[j], false)) }
                    }
                    if s.settings.projectHours > 0, let st = d.state(at: s.clock) { states.append((st, false)) }
                    for (st, isDatum) in states {
                        for i in 0..<np {
                            let r = d.errorRadius(particle: i, in: st, settings: s.settings, navError: model.navError)
                            circle(st.positions[i], r, LineStyle(color: c, width: i == 0 ? 2 : 0.8,
                                                                 fill: i == 0 && isDatum ? c.withAlphaComponent(0.05) : nil, owner: .target(t.id)))
                        }
                    }
                    if let datum = d.datum(at: datumTime), let r = d.datumRadius(at: datumTime, settings: s.settings, navError: model.navError) {
                        let aground = d.datumStranded.map { $0 <= datumTime } ?? false
                        pins.append(MapPin(.datum(t.id), at: datum.coordinate,
                                           symbol: aground ? "exclamationmark.triangle.fill" : "smallcircle.filled.circle", color: c,
                                           title: "Datum \(t.displayName)" + (aground ? " (aground)" : ""),
                                           subtitle: String(format: "%@  E = %.2f NM", datumTime.zulu, Units.nm(r))))
                    }
                }
            }
        }

        // Markers
        if o.showMarkers {
            for m in s.markers {
                let pin = MapPin(.marker(m.id), at: m.position.coordinate, symbol: m.showSymbol ? m.symbol : "circle.fill",
                                 color: .named(m.color), title: m.label, draggable: true)
                if m.showLabel { pin.text = m.label }
                if !m.showSymbol { pin.size = 6 }
                pins.append(pin)
            }
        }

        // Environmental observations: one arrow per station (name and position) showing the
        // value at the scenario clock, interpolated in time; grey when the station is turned
        // off or the clock is beyond its time range (open data: 1 h) from its record.
        func stations(_ list: [EnvObservation]) -> [(EnvObservation, Double, Double, Bool)] {
            let groups = Dictionary(grouping: list, by: \.seriesKey)
            let t = s.clock
            return groups.values.compactMap { obs in
                let sorted = obs.sorted { $0.time < $1.time }
                guard let first = sorted.first, let last = sorted.last,
                      let near = sorted.min(by: { abs($0.time.timeIntervalSince(t)) < abs($1.time.timeIntervalSince(t)) }) else { return nil }
                let reach = last.isOpenData ? 3600 : max(0, last.timeRangeHours ?? EnvObservation.defaultTimeRangeHours) * 3600
                let held = s.settings.persistObservations && t > last.time
                let inside = last.isActive && (held || (t >= first.time.addingTimeInterval(-reach) && t <= last.time.addingTimeInterval(reach)))
                guard t > first.time, t < last.time, let j = sorted.firstIndex(where: { $0.time > t }), j > 0 else {
                    return (near, near.speedKnots, near.directionDeg, inside)
                }
                let a = sorted[j - 1], b = sorted[j]
                let f = t.timeIntervalSince(a.time) / b.time.timeIntervalSince(a.time)
                let ra = a.directionDeg * .pi / 180, rb = b.directionDeg * .pi / 180
                let u = a.speedKnots * sin(ra) * (1 - f) + b.speedKnots * sin(rb) * f
                let v = a.speedKnots * cos(ra) * (1 - f) + b.speedKnots * cos(rb) * f
                var dir = atan2(u, v) * 180 / .pi
                if dir < 0 { dir += 360 }
                return (near, a.speedKnots + (b.speedKnots - a.speedKnots) * f, dir, last.isActive)
            }
        }
        if o.showWind {
            for (w, spd, dir, inside) in stations(s.winds) {
                let pin = MapPin(.wind(w.id), at: w.position.coordinate, symbol: "location.north.fill", color: inside ? .systemIndigo : .systemGray,
                                 title: "Wind \(w.station)", subtitle: String(format: "%03.0f° %.0f kn at %@", dir, spd, s.clock.zulu),
                                 draggable: !w.isOpenData)
                pin.rotation = dir + 180
                pin.arrow = .wind
                pin.arrowLength = MapPin.arrowLength(knots: spd, kind: .wind)
                pin.text = String(format: "%.0f kn", spd)
                pins.append(pin)
            }
        }
        if o.showCurrents {
            for (c, spd, dir, inside) in stations(s.currents) {
                let pin = MapPin(.current(c.id), at: c.position.coordinate, symbol: "arrow.up", color: inside ? .systemCyan : .systemGray,
                                 title: "Current \(c.station)", subtitle: String(format: "%03.0f° %.1f kn at %@", dir, spd, s.clock.zulu),
                                 draggable: !c.isOpenData)
                pin.rotation = dir
                pin.arrow = .current
                pin.arrowLength = MapPin.arrowLength(knots: spd, kind: .current)
                pin.text = String(format: "%.1f kn", spd)
                pins.append(pin)
            }
        }

        // Rulers
        if model.rulerPoints.count >= 1 {
            line(model.rulerPoints, LineStyle(color: .black, width: 2, dash: [4, 3]))
            var total = 0.0
            for (i, p) in model.rulerPoints.enumerated() {
                if i > 0 { total += model.rulerPoints[i - 1].distance(to: p) }
                let pin = MapPin(.ruler(i), at: p.coordinate, symbol: "circle.fill", color: .black, draggable: true)
                pin.size = 8
                if i > 0 {
                    let b = model.rulerPoints[i - 1].bearing(to: p)
                    pin.text = String(format: "%03.0f° %.2f NM", b, Units.nm(total))
                }
                pins.append(pin)
            }
        }
        if let c = model.radialCentre {
            let pin = MapPin(.ruler(-1), at: c.coordinate, symbol: "plus", color: .black, draggable: true)
            pin.size = 14
            pins.append(pin)
            if let e = model.radialEdge {
                let r = c.distance(to: e)
                circle(c, r, LineStyle(color: .black, width: 1.5, dash: [4, 3]))
                line([c, e], LineStyle(color: .black, width: 1))
                let lp = MapPin(.label, at: e.coordinate, symbol: "circle.fill", color: .black)
                lp.size = 6
                lp.text = String(format: "R %.2f NM  A %.1f NM²", Units.nm(r), .pi * pow(Units.nm(r), 2))
                pins.append(lp)
            }
        }
        return (overlays, pins)
    }
}
