import SwiftUI
import MapKit

/// The CANSARP GIS canvas, built on MKMapView so it can host tile overlays (NOAA, CHS),
/// custom ENC rendering, draggable editing handles and tap-to-pick.
struct MapCanvas: UIViewRepresentable {
    var model: AppModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsScale = true
        map.showsCompass = true
        map.isRotateEnabled = true
        map.pointOfInterestFilter = .excludingAll
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)
        let hover = UIHoverGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.hovered(_:)))
        map.addGestureRecognizer(hover)
        // Long press (or secondary click): add objects here / object actions.
        map.addInteraction(UIContextMenuInteraction(delegate: context.coordinator))
        context.coordinator.map = map
        let flow = FlowView(frame: map.bounds)
        map.addSubview(flow)
        context.coordinator.flow = flow
        model.snapshotProvider = { [weak coordinator = context.coordinator] in coordinator?.snapshot() }
        if let def = model.savedViews.first(where: \.isDefault) {
            map.setRegion(MKCoordinateRegion(center: def.center.coordinate,
                                             span: MKCoordinateSpan(latitudeDelta: def.spanLat, longitudeDelta: def.spanLon)), animated: false)
        } else {
            // Full map of Atlantic Canada as a starting view.
            map.setRegion(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 46, longitude: -62),
                                             span: MKCoordinateSpan(latitudeDelta: 12, longitudeDelta: 20)), animated: false)
        }
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let c = context.coordinator
        c.model = model
        // Touch the observed properties so SwiftUI re-runs this on change.
        let version = model.renderVersion
        let opts = model.options
        let charts = model.charts.enabledCharts.map(\.name)
        c.applyBaseStyle(opts.mapStyle, to: map)
        c.syncCharts(map, names: charts, options: opts)
        if version != c.renderedVersion {
            c.renderedVersion = version
            c.rebuild(map)
        }
        if let r = model.regionRequest {
            DispatchQueue.main.async {
                map.setRegion(map.regionThatFits(r), animated: true)
                model.regionRequest = nil
            }
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate, UIContextMenuInteractionDelegate {
        var model: AppModel
        weak var map: MKMapView?
        var renderedVersion = -1
        private var contentOverlays: [MKOverlay] = []
        private var chartOverlays: [String: ENCOverlay] = [:]
        private var noaaOverlay: WMSChartTileOverlay?
        private var chsOverlay: WMSChartTileOverlay?
        private var currentStyle: MapBase?
        private var soundings = true
        private var lastHover = Date.distantPast
        /// Invisible anchor for the context menu preview at the pressed point.
        private var menuAnchor: UIView?
        /// Live outline/track of a pattern while one of its handles is dragged.
        private var previewOverlays: [MKOverlay] = []
        /// Animated wind/current streaks.
        var flow: FlowView?

        init(model: AppModel) { self.model = model }

        func applyBaseStyle(_ style: MapBase, to map: MKMapView) {
            guard style != currentStyle else { return }
            currentStyle = style
            switch style {
            case .standard: map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default)
            case .muted: map.preferredConfiguration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            case .satellite: map.preferredConfiguration = MKImageryMapConfiguration()
            case .hybrid: map.preferredConfiguration = MKHybridMapConfiguration()
            }
        }

        func syncCharts(_ map: MKMapView, names: [String], options: MapOptions) {
            // Online chart display services (NOAA, CHS), underneath the imported cells.
            func sync(_ overlay: inout WMSChartTileOverlay?, _ show: Bool, _ source: WMSChartTileOverlay.Source) {
                if show, overlay == nil {
                    let o = WMSChartTileOverlay(source)
                    overlay = o
                    map.insertOverlay(o, at: 0, level: .aboveRoads)
                } else if !show, let o = overlay {
                    map.removeOverlay(o)
                    overlay = nil
                }
            }
            sync(&noaaOverlay, options.showNOAAOnline, .noaa)
            sync(&chsOverlay, options.showCHSOnline, .chs)
            // Imported ENC cells.
            let wanted = options.showENC ? Set(names) : []
            if soundings != options.showSoundings {
                soundings = options.showSoundings
                for (_, o) in chartOverlays { map.removeOverlay(o) }
                chartOverlays = [:]
            }
            for (name, o) in chartOverlays where !wanted.contains(name) {
                map.removeOverlay(o)
                chartOverlays[name] = nil
            }
            for chart in model.charts.enabledCharts where wanted.contains(chart.name) && chartOverlays[chart.name] == nil {
                guard !chart.bounds.isNull else { continue }
                let o = ENCOverlay(chart: chart)
                o.showSoundings = options.showSoundings
                chartOverlays[chart.name] = o
                // Smaller-scale (overview) cells underneath larger-scale ones.
                map.insertOverlay(o, at: (noaaOverlay == nil ? 0 : 1) + (chsOverlay == nil ? 0 : 1), level: .aboveRoads)
            }
        }

        func rebuild(_ map: MKMapView) {
            map.removeOverlays(contentOverlays)
            map.removeAnnotations(map.annotations.filter { $0 is MapPin })
            let built = MapContentBuilder.build(model)
            contentOverlays = built.overlays
            map.addOverlays(built.overlays, level: .aboveLabels)
            map.addAnnotations(built.pins)
            updateFlow(map)
        }

        /// Rough extent of NOAA ENC coverage (US waters), where the online chart paints the map light.
        static func inNOAACoverage(_ c: CLLocationCoordinate2D) -> Bool {
            let boxes: [(Double, Double, Double, Double)] = [   // lat min, lat max, lon min, lon max
                (24, 45.2, -98, -66.9),        // East and Gulf coasts (to the Canadian border)
                (17, 19, -68, -64),            // Puerto Rico, US Virgin Islands
                (32, 49, -126, -116),          // West coast
                (41, 49, -93, -76),            // Great Lakes (US side, roughly)
                (51, 72, -180, -129),          // Alaska
                (18, 23, -161, -154),          // Hawaii
            ]
            return boxes.contains { c.latitude >= $0.0 && c.latitude <= $0.1 && c.longitude >= $0.2 && c.longitude <= $0.3 }
        }

        /// Rough extent of CHS ENC coverage (Canadian waters).
        static func inCHSCoverage(_ c: CLLocationCoordinate2D) -> Bool {
            let boxes: [(Double, Double, Double, Double)] = [   // lat min, lat max, lon min, lon max
                (48.2, 60, -140, -122.5),      // Pacific coast
                (43, 60, -70, -52),            // Atlantic coast, Gulf of St. Lawrence, Labrador
                (41.6, 49, -92, -70),          // Great Lakes and St. Lawrence River (Canadian side, roughly)
                (51, 60, -95, -76),            // Hudson and James Bays
                (60, 84, -141, -55),           // Arctic
            ]
            return boxes.contains { c.latitude >= $0.0 && c.latitude <= $0.1 && c.longitude >= $0.2 && c.longitude <= $0.3 }
        }

        /// Whether an online chart is drawn under the map centre, so the streaks use their light-chart colours.
        static func onlineChartUnder(_ c: CLLocationCoordinate2D, _ o: MapOptions) -> Bool {
            (o.showNOAAOnline && inNOAACoverage(c)) || (o.showCHSOnline && inCHSCoverage(c))
        }

        private func updateFlow(_ map: MKMapView) {
            guard let flow else { return }
            let o = model.options
            guard let s = model.scenario else {
                flow.update(wind: nil, current: nil, background: .map, clear: .init(), map: map); return
            }
            let persist = s.settings.persistObservations
            let w = o.animateWind ? ObservationField(s.winds, persist: persist, directionIsFrom: true).frame(at: s.clock) : nil
            // Currents in the drift's order of precedence (measured, model, subjective).
            let c = o.animateCurrents ? CurrentSources(s.currents, persist: persist).frame(at: s.clock) : nil
            // Streaks stay clear of the search objects' drift tracks and Monte Carlo particles.
            var keep = FlowView.Clearance()
            for ov in contentOverlays {
                if let l = ov as? StyledPolyline, case .target = l.style.owner {
                    var cs = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: l.pointCount)
                    l.getCoordinates(&cs, range: NSRange(location: 0, length: l.pointCount))
                    keep.lines.append(cs)
                } else if let cloud = ov as? ParticleCloudOverlay, cloud.showPoints {
                    keep.points += cloud.points.map(\.coordinate)
                }
            }
            flow.placeUnderPins(in: map)
            let background: FlowView.Background = Self.onlineChartUnder(map.centerCoordinate, o) ? .lightChart
                : (o.mapStyle == .satellite || o.mapStyle == .hybrid) ? .imagery : .map
            flow.update(wind: w, current: c, background: background, clear: keep, map: map)
        }

        // MARK: Gestures

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let map, g.state == .ended else { return }
            let pt = g.location(in: map)
            if model.tool != .pan {
                // Picking a position: taps land on the map even over existing objects.
                model.handleTap(GeoPoint(map.convert(pt, toCoordinateFrom: map)))
                return
            }
            if let next = nextSelection(at: pt, in: map) { model.inspect(next) }
        }

        /// What a tap selects. A pin on top wins unless its object is already open; then, where
        /// objects overlap (two patterns over the same datum, say), each tap at the same spot
        /// moves on to the next object underneath.
        private func nextSelection(at pt: CGPoint, in map: MKMapView) -> PinKind? {
            if let top = (pinView(at: pt, in: map)?.annotation as? MapPin)?.kind {
                if case .patternHandle = top { return top }      // a handle tap keeps its SRU
                if !model.isInspected(top) { return top }
            }
            let all = objects(at: pt, in: map)
            guard !all.isEmpty else { return nil }
            if let i = all.firstIndex(where: model.isInspected) { return all[(i + 1) % all.count] }
            return all[0]
        }

        /// Every scenario object under a screen point, one entry per object (the first part of it
        /// found), nearest first:
        /// pins, then lines and circle edges by distance, then enclosing areas, smallest first.
        func objects(at pt: CGPoint, in map: MKMapView) -> [PinKind] {
            var pins: [PinKind] = []
            if let top = (pinView(at: pt, in: map)?.annotation as? MapPin)?.kind { pins.append(top) }
            for case let pin as MapPin in map.annotations {
                guard let v = map.view(for: pin), !v.isHidden,
                      v.point(inside: map.convert(pt, to: v), with: nil) else { continue }
                pins.append(pin.kind)
            }
            var seen = Set<PinKind>()
            return (pins + overlayOwners(at: pt, in: map)).compactMap { k in
                guard Self.isObject(k) else { return nil }
                return seen.insert(Self.canonical(k)).inserted ? k : nil
            }
        }

        /// One key per scenario object (an SRU's CSP, pattern and handles are the same SRU).
        private static func canonical(_ k: PinKind) -> PinKind {
            switch k {
            case .target(let id), .datum(let id), .monteCarloCentroid(let id): .target(id)
            case .csp(let id), .sruStart(let id), .sruRecovery(let id), .customTrackPoint(let id, _),
                 .patternHandle(let id, _): .pattern(id)
            case .polygonVertex: .polygon
            case .waypoint: .waypoint(0)
            default: k
            }
        }

        private func pinView(at pt: CGPoint, in map: MKMapView) -> PinView? {
            var v = map.hitTest(pt, with: nil)
            while let cur = v, !(cur is MKMapView) {
                if let p = cur as? PinView { return p }
                v = cur.superview
            }
            return nil
        }

        /// The scenario object whose line, circle or area is under a screen point. Lines and
        /// circle edges within a finger's width win; otherwise the smallest enclosing area.
        func overlayOwner(at pt: CGPoint, in map: MKMapView) -> PinKind? {
            overlayOwners(at: pt, in: map).first
        }

        /// Owners of every line, circle or area under a screen point, best first.
        func overlayOwners(at pt: CGPoint, in map: MKMapView) -> [PinKind] {
            let mp = MKMapPoint(map.convert(pt, toCoordinateFrom: map))
            let tol = 16 * map.visibleMapRect.width / max(1, map.bounds.width)
            var lines: [(PinKind, Double)] = []
            var areas: [(PinKind, Double)] = []
            func line(_ owner: PinKind?, _ d: Double) {
                guard let owner, d <= tol else { return }
                lines.append((owner, d))
            }
            func area(_ owner: PinKind?, _ a: Double) {
                guard let owner else { return }
                areas.append((owner, a))
            }
            for o in contentOverlays {
                guard o.boundingMapRect.insetBy(dx: -tol, dy: -tol).contains(mp) else { continue }
                switch o {
                case let l as StyledPolyline:
                    line(l.style.owner, Self.distance(mp, to: l.points(), count: l.pointCount, closed: false))
                case let p as StyledPolygon:
                    line(p.style.owner, Self.distance(mp, to: p.points(), count: p.pointCount, closed: true))
                    if Self.contains(mp, p.points(), p.pointCount) {
                        area(p.style.owner, p.boundingMapRect.width * p.boundingMapRect.height)
                    }
                case let c as StyledCircle:
                    let r = c.boundingMapRect.width / 2
                    let d = hypot(mp.x - c.boundingMapRect.midX, mp.y - c.boundingMapRect.midY)
                    line(c.style.owner, abs(d - r))
                    if d <= r { area(c.style.owner, r * r * .pi) }
                case let cloud as ParticleCloudOverlay:
                    area(cloud.owner, cloud.boundingMapRect.width * cloud.boundingMapRect.height)
                default: break
                }
            }
            // Stable sorts: equal patterns keep drawing order, so repeated taps cycle predictably.
            let byLine = lines.enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }
            let byArea = areas.enumerated().sorted { ($0.element.1, $0.offset) < ($1.element.1, $1.offset) }
            return byLine.map(\.element.0) + byArea.map(\.element.0)
        }

        private static func distance(_ p: MKMapPoint, to pts: UnsafeMutablePointer<MKMapPoint>, count: Int, closed: Bool) -> Double {
            guard count > 0 else { return .infinity }
            if count == 1 { return hypot(p.x - pts[0].x, p.y - pts[0].y) }
            var best = Double.infinity
            let n = closed ? count : count - 1
            for i in 0..<n {
                let a = pts[i], b = pts[(i + 1) % count]
                let dx = b.x - a.x, dy = b.y - a.y
                let len2 = dx * dx + dy * dy
                let t = len2 == 0 ? 0 : max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
                best = min(best, hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy)))
            }
            return best
        }

        private static func contains(_ p: MKMapPoint, _ pts: UnsafeMutablePointer<MKMapPoint>, _ count: Int) -> Bool {
            var inside = false
            var j = count - 1
            for i in 0..<count {
                let a = pts[i], b = pts[j]
                if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
                j = i
            }
            return inside
        }

        // MARK: Context menu

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
            guard let map, model.scenario != nil else { return nil }
            let p = GeoPoint(map.convert(location, toCoordinateFrom: map))
            let owners = objects(at: location, in: map)
            let anchor = UIView(frame: CGRect(x: location.x - 1, y: location.y - 1, width: 2, height: 2))
            anchor.isUserInteractionEnabled = false
            map.addSubview(anchor)
            menuAnchor?.removeFromSuperview()
            menuAnchor = anchor
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                guard let self else { return nil }
                if owners.count == 1 {
                    return UIMenu(title: self.title(of: owners[0]), children: self.objectActions(owners[0]))
                }
                if owners.count > 1 {
                    // Overlapping objects: one submenu each.
                    return UIMenu(title: "\(owners.count) objects here", children: owners.map {
                        UIMenu(title: self.title(of: $0), image: UIImage(systemName: self.symbol(of: $0)),
                               children: self.objectActions($0))
                    })
                }
                return UIMenu(title: CoordFormat.point(p), children: self.placeActions(p))
            }
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration) -> UITargetedPreview? {
            guard let anchor = menuAnchor else { return nil }
            let params = UIPreviewParameters()
            params.backgroundColor = .clear
            return UITargetedPreview(view: anchor, parameters: params)
        }

        func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                                    willEndFor configuration: UIContextMenuConfiguration,
                                    animator: UIContextMenuInteractionAnimating?) {
            let anchor = menuAnchor
            menuAnchor = nil
            if let animator { animator.addCompletion { anchor?.removeFromSuperview() } } else { anchor?.removeFromSuperview() }
        }

        private static func isObject(_ k: PinKind) -> Bool {
            switch k { case .ruler, .label: false; default: true }
        }

        private func title(of k: PinKind) -> String {
            guard let s = model.scenario else { return "" }
            switch k {
            case .target(let id), .datum(let id), .monteCarloCentroid(let id):
                return s.targets.first { $0.id == id }?.displayName ?? "Target"
            case .csp(let id), .pattern(let id), .sruStart(let id), .sruRecovery(let id), .customTrackPoint(let id, _):
                return s.srus.first { $0.id == id }.map { "SRU \($0.name)" } ?? "SRU"
            case .marker(let id): return s.markers.first { $0.id == id }.map { "Marker \($0.label)" } ?? "Marker"
            case .polygonVertex(let i): return "Search polygon point \(i + 1)"
            case .polygon: return "Search polygon"
            case .waypoint(let i): return "Waypoint \(i + 1)"
            case .wind: return "Wind observation"
            case .current: return "Current observation"
            case .patternHandle(let id, _): return s.srus.first { $0.id == id }.map { "SRU \($0.name) pattern" } ?? "Pattern"
            case .search(let id): return s.searches.first { $0.id == id }.map { "Search by \($0.name), \($0.start.zulu)" } ?? "Search"
            case .ruler, .label: return ""
            }
        }

        private func symbol(of k: PinKind) -> String {
            switch k {
            case .target, .datum, .monteCarloCentroid: "scope"
            case .csp, .pattern, .sruStart, .sruRecovery, .customTrackPoint, .patternHandle: "square.dashed"
            case .marker: "mappin"
            case .polygonVertex, .polygon: "hexagon"
            case .waypoint: "point.topleft.down.to.point.bottomright.curvepath"
            case .wind: "wind"
            case .current: "water.waves"
            case .search: "checklist"
            case .ruler, .label: "circle"
            }
        }

        private func objectActions(_ k: PinKind) -> [UIMenuElement] {
            var items: [UIMenuElement] = [
                UIAction(title: "Properties", image: UIImage(systemName: "info.circle")) { [weak self] _ in self?.model.inspect(k) }
            ]
            if model.canDelete(k) {
                let what: String
                switch k {
                case .csp, .pattern: what = "Delete SRU"
                case .customTrackPoint: what = "Delete track point"
                case .polygonVertex: what = "Delete point"
                default: what = "Delete"
                }
                items.append(UIAction(title: what, image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                    self?.model.delete(k)
                })
            }
            return items
        }

        private func placeActions(_ p: GeoPoint) -> [UIMenuElement] {
            let m = model
            var add: [UIMenuElement] = [
                UIAction(title: "Search object (LKP) here", image: UIImage(systemName: "plus.circle")) { _ in m.addTarget(at: p) },
                UIAction(title: "SRU with CSP here", image: UIImage(systemName: "flag.checkered")) { _ in m.addSRU(csp: p) },
                UIAction(title: "Marker here", image: UIImage(systemName: "mappin")) { _ in m.addMarker(at: p) },
                UIAction(title: "Wind observation here", image: UIImage(systemName: "wind")) { _ in m.addObservation(.wind, at: p) },
                UIAction(title: "Current observation here", image: UIImage(systemName: "water.waves")) { _ in m.addObservation(.current, at: p) },
                UIAction(title: "Search polygon point", image: UIImage(systemName: "hexagon")) { _ in
                    m.scenario?.searchPolygon.append(p); m.manager = .polygon
                },
                UIAction(title: "Waypoint", image: UIImage(systemName: "point.topleft.down.to.point.bottomright.curvepath")) { _ in
                    m.scenario?.waypoints.points.append(p); m.manager = .waypoints
                },
            ]
            var set: [UIMenuElement] = []
            if let id = m.selectedTargetID, let t = m.scenario?.targets.first(where: { $0.id == id }) {
                set.append(UIAction(title: "Move \(t.displayName) LKP here", image: UIImage(systemName: "scope")) { _ in
                    m.updateTarget(id) { $0.position = p }
                })
            }
            if let id = m.selectedSRUID, let sru = m.scenario?.srus.first(where: { $0.id == id }) {
                set.append(UIAction(title: "Move \(sru.name) CSP here", image: UIImage(systemName: "flag.checkered")) { _ in
                    m.move(.csp(id), to: p)
                })
            }
            add = [UIMenu(title: "Add", options: .displayInline, children: add)]
            if !set.isEmpty { add.append(UIMenu(title: "Selected", options: .displayInline, children: set)) }
            add.append(UIMenu(title: "", options: .displayInline, children: [
                UIAction(title: "Centre map here", image: UIImage(systemName: "location.magnifyingglass")) { _ in m.go(to: p) },
                UIAction(title: "Copy position", image: UIImage(systemName: "doc.on.doc")) { _ in
                    UIPasteboard.general.string = CoordFormat.point(p)
                },
            ]))
            return add
        }

        @objc func hovered(_ g: UIHoverGestureRecognizer) {
            guard let map else { return }
            switch g.state {
            case .began, .changed:
                lastHover = Date()
                model.pointerCoordinate = GeoPoint(map.convert(g.location(in: map), toCoordinateFrom: map))
            default: break
            }
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        // MARK: Delegate

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            flow?.pause()
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            model.visibleRegion = mapView.region
            if model.options.showNOAAOnline || model.options.showCHSOnline {
                flow?.setBackground(Self.onlineChartUnder(mapView.centerCoordinate, model.options) ? .lightChart
                    : (model.options.mapStyle == .satellite || model.options.mapStyle == .hybrid) ? .imagery : .map)
            }
            flow?.refresh()
            for case let pin as MapPin in mapView.annotations where pin.arrow != nil {
                (mapView.view(for: pin) as? PinView)?.followHeading()
            }
            // Without a pointer (touch), the status bar shows the map centre.
            if Date().timeIntervalSince(lastHover) > 2 { model.pointerCoordinate = GeoPoint(mapView.centerCoordinate) }
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            switch overlay {
            case let o as WMSChartTileOverlay: return MKTileOverlayRenderer(tileOverlay: o)
            case let o as ENCOverlay: return ENCRenderer(overlay: o)
            case let o as ParticleCloudOverlay: return ParticleCloudRenderer(overlay: o)
            case let o as ProbabilityGridOverlay: return ProbabilityGridRenderer(overlay: o)
            case let o as SwathOverlay: return SwathRenderer(overlay: o)
            case let l as StyledPolyline:
                let r = MKPolylineRenderer(polyline: l)
                r.strokeColor = l.style.color; r.lineWidth = l.style.width; r.lineDashPattern = l.style.dash
                return r
            case let p as StyledPolygon:
                let r = MKPolygonRenderer(polygon: p)
                r.strokeColor = p.style.color; r.lineWidth = p.style.width; r.lineDashPattern = p.style.dash
                r.fillColor = p.style.fill
                return r
            case let c as StyledCircle:
                let r = MKCircleRenderer(circle: c)
                r.strokeColor = c.style.color; r.lineWidth = c.style.width; r.lineDashPattern = c.style.dash
                r.fillColor = c.style.fill
                return r
            default: return MKOverlayRenderer(overlay: overlay)
            }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let pin = annotation as? MapPin else { return nil }
            let v = mapView.dequeueReusableAnnotationView(withIdentifier: "pin") as? PinView
                ?? PinView(annotation: pin, reuseIdentifier: "pin")
            v.annotation = pin
            v.mapView = mapView
            v.onMoved = { [weak self] pin, moved in
                guard let self else { return }
                self.clearPreview(mapView)
                self.model.dragInfo = nil
                if moved { self.model.move(pin.kind, to: GeoPoint(pin.coordinate)) } else { self.model.refreshMap() }
            }
            v.onDragging = { [weak self] pin in self?.preview(pin, in: mapView) }
            v.configure(pin)
            return v
        }

        /// Draws the pattern a handle drag would produce, without rebuilding the map (which would
        /// remove the pin being dragged).
        private func preview(_ pin: MapPin, in map: MKMapView) {
            guard case let id? = Self.sruID(pin.kind),
                  let p = model.patternPreview(pin.kind, at: GeoPoint(pin.coordinate)),
                  let w = model.sweeps[id],
                  let sru = model.scenario?.srus.first(where: { $0.id == id }) else { return }
            clearPreview(map)
            let g = PatternEngine.geometry(pattern: p, sweep: w)
            let c = UIColor.named(sru.color)
            var new: [MKOverlay] = []
            if g.outline.count >= 3 {
                let o = StyledPolygon(coordinates: g.outline.map(\.coordinate), count: g.outline.count)
                o.style = LineStyle(color: c, width: 2, dash: [6, 4], fill: c.withAlphaComponent(0.12))
                new.append(o)
            }
            if g.track.count >= 2 {
                let t = StyledPolyline(coordinates: g.track.map(\.coordinate), count: g.track.count)
                t.style = LineStyle(color: c, width: 2.5)
                new.append(t)
            }
            previewOverlays = new
            map.addOverlays(new, level: .aboveLabels)
        }

        private func clearPreview(_ map: MKMapView) {
            guard !previewOverlays.isEmpty else { return }
            map.removeOverlays(previewOverlays)
            previewOverlays = []
        }

        private static func sruID(_ k: PinKind) -> UUID? {
            switch k {
            case .patternHandle(let id, _), .csp(let id): id
            default: nil
            }
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let pin = view.annotation as? MapPin else { return }
            if model.tool != .pan {
                // Picking: the tap is a position, not a selection.
                mapView.deselectAnnotation(pin, animated: false)
                return
            }
            // Taps select through tapped(_:), which can cycle through overlapping objects;
            // MapKit's own selection is cleared so the same pin can be tapped again.
            mapView.deselectAnnotation(pin, animated: false)
            if UIAccessibility.isVoiceOverRunning { model.inspect(pin.kind) }
        }

        /// Image of the current map (Screen Shot tool and reports).
        func snapshot() -> UIImage? {
            guard let map else { return nil }
            let r = UIGraphicsImageRenderer(bounds: map.bounds)
            return r.image { _ in map.drawHierarchy(in: map.bounds, afterScreenUpdates: true) }
        }
    }
}

/// Map symbol. Draggable pins follow the finger (or pointer) straight away; MapKit's own
/// dragging needs a select-then-hold that is easy to miss.
final class PinView: MKAnnotationView, UIGestureRecognizerDelegate {
    private let iconView = UIImageView()
    private let label = UILabel()
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
    private var grabOffset = CGPoint.zero
    private var startCoordinate: CLLocationCoordinate2D?
    weak var mapView: MKMapView?
    /// Called at the end of a drag: (pin, whether it moved).
    var onMoved: ((MapPin, Bool) -> Void)?
    /// Called as the pin follows the finger.
    var onDragging: ((MapPin) -> Void)?
    private let disc = UIView()

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        addSubview(disc)
        addSubview(iconView)
        addSubview(label)
        disc.backgroundColor = .white
        disc.layer.shadowColor = UIColor.black.cgColor
        disc.layer.shadowOpacity = 0.3
        disc.layer.shadowRadius = 2
        disc.layer.shadowOffset = .zero
        pan.delegate = self
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.layer.shadowColor = UIColor.white.cgColor
        label.layer.shadowRadius = 2
        label.layer.shadowOpacity = 1
        label.layer.shadowOffset = .zero
        canShowCallout = true
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(_ pin: MapPin) {
        let heading = mapView?.camera.heading ?? 0
        if let kind = pin.arrow {
            iconView.image = Self.arrowImage(kind, length: pin.arrowLength, colour: pin.color)
        } else {
            let cfg = UIImage.SymbolConfiguration(pointSize: pin.size, weight: .bold)
            iconView.image = UIImage(systemName: pin.symbol, withConfiguration: cfg)?.withTintColor(pin.color, renderingMode: .alwaysOriginal)
        }
        iconView.transform = .identity
        iconView.sizeToFit()
        // Arrows point in true directions, so they follow the map's rotation.
        let turn = pin.arrow == nil ? pin.rotation : pin.rotation - heading
        iconView.transform = CGAffineTransform(rotationAngle: turn * .pi / 180)
        let s = max(iconView.bounds.width, iconView.bounds.height, 16)
        frame = CGRect(x: 0, y: 0, width: s, height: s)
        iconView.center = CGPoint(x: s / 2, y: s / 2)
        disc.isHidden = !pin.handle
        disc.frame = CGRect(x: 0, y: 0, width: s + 6, height: s + 6)
        disc.center = iconView.center
        disc.layer.cornerRadius = (s + 6) / 2
        label.text = pin.text
        label.isHidden = pin.text == nil
        label.sizeToFit()
        label.frame.origin = pin.arrow == nil
            ? CGPoint(x: s + 2, y: (s - label.bounds.height) / 2)
            : CGPoint(x: s / 2 + 6, y: s / 2 + 2)     // beside the station, clear of the arrow
        isDraggable = false
        pan.isEnabled = pin.draggable
        canShowCallout = pin.title != nil && pin.kind != .label
        displayPriority = .required
        collisionMode = .none
        zPriority = pin.draggable ? .max : .defaultUnselected
    }

    /// Re-aims an arrow after the map rotated.
    func followHeading() {
        guard let pin = annotation as? MapPin, pin.arrow != nil else { return }
        let heading = mapView?.camera.heading ?? 0
        iconView.transform = CGAffineTransform(rotationAngle: (pin.rotation - heading) * .pi / 180)
    }

    /// An arrow from the image centre (the station) pointing up, `length` long, in a square image
    /// so it can turn about the station. Wind: thin shaft, open head, ring at the station.
    /// Current: thick shaft, solid head, white outline.
    static func arrowImage(_ kind: FlowView.Kind, length: CGFloat, colour: UIColor) -> UIImage {
        let side = 2 * (length + 6)
        let c = CGPoint(x: side / 2, y: side / 2)
        let tip = CGPoint(x: c.x, y: c.y - length)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { ctx in
            let g = ctx.cgContext
            g.setLineCap(.round)
            g.setLineJoin(.round)
            switch kind {
            case .wind:
                let head = min(9, max(5, length * 0.3))
                let p = UIBezierPath()
                p.move(to: c); p.addLine(to: tip)
                p.move(to: CGPoint(x: tip.x - head * 0.6, y: tip.y + head))
                p.addLine(to: tip)
                p.addLine(to: CGPoint(x: tip.x + head * 0.6, y: tip.y + head))
                g.setStrokeColor(UIColor.white.withAlphaComponent(0.85).cgColor)
                p.lineWidth = 4; p.stroke()
                g.setStrokeColor(colour.cgColor)
                p.lineWidth = 2; p.stroke()
                let ring = UIBezierPath(ovalIn: CGRect(x: c.x - 3.5, y: c.y - 3.5, width: 7, height: 7))
                UIColor.white.setFill(); ring.fill()
                colour.setStroke(); ring.lineWidth = 2; ring.stroke()
            case .current:
                let head = min(12, max(7, length * 0.35))
                let p = UIBezierPath()
                p.move(to: CGPoint(x: c.x - 2.5, y: c.y))
                p.addLine(to: CGPoint(x: c.x - 2.5, y: tip.y + head))
                p.addLine(to: CGPoint(x: c.x - head * 0.65, y: tip.y + head))
                p.addLine(to: tip)
                p.addLine(to: CGPoint(x: c.x + head * 0.65, y: tip.y + head))
                p.addLine(to: CGPoint(x: c.x + 2.5, y: tip.y + head))
                p.addLine(to: CGPoint(x: c.x + 2.5, y: c.y))
                p.close()
                UIColor.white.setStroke(); p.lineWidth = 2; p.stroke()
                colour.setFill(); p.fill()
            }
        }
    }

    /// Small symbols get a finger-sized touch area.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let grow = max(0, (44 - bounds.width) / 2)
        return bounds.insetBy(dx: -grow, dy: -grow).contains(point)
    }

    @objc private func panned(_ g: UIPanGestureRecognizer) {
        guard let map = mapView, let pin = annotation as? MapPin else { return }
        let loc = g.location(in: map)
        switch g.state {
        case .began:
            let c = map.convert(pin.coordinate, toPointTo: map)
            grabOffset = CGPoint(x: c.x - loc.x, y: c.y - loc.y)
            startCoordinate = pin.coordinate
            map.isScrollEnabled = false
            UIView.animate(withDuration: 0.12) { self.transform = CGAffineTransform(scaleX: 1.35, y: 1.35) }
            UISelectionFeedbackGenerator().selectionChanged()
        case .changed:
            pin.coordinate = map.convert(CGPoint(x: loc.x + grabOffset.x, y: loc.y + grabOffset.y), toCoordinateFrom: map)
            onDragging?(pin)
        case .ended, .cancelled, .failed:
            map.isScrollEnabled = true
            UIView.animate(withDuration: 0.12) { self.transform = .identity }
            let moved = g.state == .ended && startCoordinate.map {
                $0.latitude != pin.coordinate.latitude || $0.longitude != pin.coordinate.longitude
            } == true
            startCoordinate = nil
            onMoved?(pin, moved)
        default: break
        }
    }

    /// A drag that starts on the pin moves the pin, not the map.
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        g === pan && other.view !== self
    }
}
