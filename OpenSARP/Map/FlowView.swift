import UIKit
import MapKit

/// Animated wind and current streaks over the map (in the style of Windy), showing the fields
/// the drift models use at the scenario clock. Streaks move at a screen speed proportional to
/// the flow, on separate scales: wind streaks are thin and neutral (dark on a street map, white
/// on imagery or in dark mode, dark again over an online (NOAA, CHS) chart; each with a faint
/// contrasting outline), current streaks are thicker and blue, kept off land, and run
/// about 7× faster per knot so that typical currents still animate visibly. Pins draw over the
/// streaks, which keep clear of drift tracks and Monte Carlo particles.
///
/// Streaks are drawn only near the data (within two station spacings of a station), hidden
/// while the map moves, and frozen when Reduce Motion is on.
final class FlowView: UIView {
    enum Kind { case wind, current }

    /// Screen speed per knot, points per second.
    static func pointsPerSecondPerKnot(_ k: Kind) -> CGFloat { k == .wind ? 7 : 50 }

    private struct Grid {
        var cols = 0, rows = 0
        var step: CGFloat = 24
        var vx: [Float] = [], vy: [Float] = []
        var valid: [Bool] = []
        var validCells: [Int] = []

        /// Screen velocity at a point (bilinear), nil outside the data.
        func velocity(_ x: CGFloat, _ y: CGFloat) -> CGVector? {
            let gx = x / step, gy = y / step
            let c0 = Int(gx), r0 = Int(gy)
            guard gx >= 0, gy >= 0, c0 + 1 < cols, r0 + 1 < rows else { return nil }
            let fx = Float(gx - CGFloat(c0)), fy = Float(gy - CGFloat(r0))
            let i00 = r0 * cols + c0, i10 = i00 + 1, i01 = i00 + cols, i11 = i01 + 1
            guard valid[i00], valid[i10], valid[i01], valid[i11] else { return nil }
            func lerp(_ a: [Float]) -> CGFloat {
                CGFloat((a[i00] * (1 - fx) + a[i10] * fx) * (1 - fy) + (a[i01] * (1 - fx) + a[i11] * fx) * fy)
            }
            return CGVector(dx: lerp(vx), dy: lerp(vy))
        }
    }

    private struct Particle {
        var x: CGFloat = 0, y: CGFloat = 0
        var age = 0, life = 60
        var trail: [CGPoint] = []
    }

    /// One animated field.
    private final class Layer {
        let kind: Kind
        var source: (any FlowField)?
        var grid = Grid()
        var particles: [Particle] = []
        let shapes: [CAShapeLayer]
        /// A thin contrasting outline under each streak, so it shows on any background.
        let halos: [CAShapeLayer]
        static let buckets = 4

        init(kind: Kind, host: CALayer) {
            self.kind = kind
            func make() -> CAShapeLayer {
                let l = CAShapeLayer()
                l.fillColor = nil
                l.lineCap = .round
                l.lineJoin = .round
                host.addSublayer(l)
                return l
            }
            halos = (0..<Self.buckets).map { _ in make() }
            shapes = (0..<Self.buckets).map { _ in
                let l = CAShapeLayer()
                l.fillColor = nil
                l.lineCap = .round
                l.lineJoin = .round
                host.addSublayer(l)
                return l
            }
        }
    }

    private lazy var wind = Layer(kind: .wind, host: layer)
    private lazy var current = Layer(kind: .current, host: layer)
    private var link: CADisplayLink?
    private weak var map: MKMapView?
    private var lastTick: CFTimeInterval = 0
    private static func trailLength(_ k: Kind) -> Int { k == .wind ? 18 : 16 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: FlowView, _: UITraitCollection) in v.restyle() }
    }
    required init?(coder: NSCoder) { fatalError() }

    /// What the streaks keep clear of: drift tracks and particles, in map coordinates.
    struct Clearance {
        var lines: [[CLLocationCoordinate2D]] = []
        var points: [CLLocationCoordinate2D] = []
    }
    private var clearance = Clearance()

    /// Puts the streaks under the map's annotation views, so pins (targets, datums, LKPs) draw
    /// over them. Overlays are drawn inside the map itself; those are cut out by `clearance`.
    func placeUnderPins(in map: MKMapView) {
        func find(_ v: UIView) -> UIView? {
            for s in v.subviews {
                if String(describing: type(of: s)).contains("AnnotationContainer") { return s }
                if let f = find(s) { return f }
            }
            return nil
        }
        if let pins = find(map), let parent = pins.superview {
            if superview !== parent || parent.subviews.firstIndex(of: self) != parent.subviews.firstIndex(of: pins).map({ $0 - 1 }) {
                parent.insertSubview(self, belowSubview: pins)
                fill(parent)
            }
        } else if superview == nil {
            map.addSubview(self)
            fill(map)
        }
    }

    /// Fills the parent at any size (it may not be laid out yet).
    private func fill(_ parent: UIView) {
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: parent.leadingAnchor), trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            topAnchor.constraint(equalTo: parent.topAnchor), bottomAnchor.constraint(equalTo: parent.bottomAnchor),
        ])
    }

    /// New fields (scenario, clock or options changed).
    /// `background` is what lies under the streaks: imagery, a light paper chart, or the map in
    /// the current appearance.
    enum Background { case map, imagery, lightChart }

    func update(wind w: (any FlowField)?, current c: (any FlowField)?, background: Background, clear: Clearance, map: MKMapView) {
        self.map = map
        wind.source = w
        current.source = c
        clearance = clear
        self.background = background
        restyle()
        refresh(reseed: false)
    }

    private var background = Background.map

    /// The chart under the streaks changed (the view moved in or out of a chart's coverage).
    func setBackground(_ b: Background) {
        guard b != background else { return }
        background = b
        restyle()
    }

    private func restyle() {
        let light = background == .lightChart || (background == .map && traitCollection.userInterfaceStyle != .dark)
        let windColour = light ? UIColor(white: 0.1, alpha: 1) : UIColor.white
        let currentColour = !light ? UIColor(red: 0.35, green: 0.9, blue: 1, alpha: 1) : UIColor(red: 0, green: 0.45, blue: 0.95, alpha: 1)
        style(wind, colour: windColour, light: light, width: 1.2, opacity: 0.55)
        style(current, colour: currentColour, light: light, width: 2.2, opacity: 0.9)
    }

    private func style(_ l: Layer, colour: UIColor, light: Bool, width: CGFloat, opacity: CGFloat) {
        for (b, s) in l.shapes.enumerated() {
            s.strokeColor = colour.withAlphaComponent(opacity * (0.15 + 0.85 * CGFloat(b + 1) / CGFloat(Layer.buckets))).cgColor
            s.lineWidth = width
        }
        let halo = light ? UIColor.white : UIColor.black
        for (b, h) in l.halos.enumerated() {
            h.strokeColor = halo.withAlphaComponent(0.35 * opacity * CGFloat(b + 1) / CGFloat(Layer.buckets)).cgColor
            h.lineWidth = width + 2
        }
    }

    /// Resamples the fields on screen. After the map moved the streaks start again; a new clock
    /// time keeps them flowing through the changed field.
    func refresh(reseed: Bool = true) {
        guard let map, bounds.width > 0 else { return }
        for l in [wind, current] {
            l.grid = Self.sample(l.source, kind: l.kind, map: map, view: self, size: bounds.size)
            let area = bounds.width * bounds.height
            let base = l.kind == .wind ? 800.0 : 900.0
            let n = l.grid.validCells.isEmpty ? 0 : Int(base * area / (1366 * 1024))
            if reseed || l.particles.count != n || isHidden {
                l.particles = (0..<n).map { _ in spawn(l, randomAge: true) }
            }
        }
        updateMask(map)
        isHidden = false
        let animate = !(wind.particles.isEmpty && current.particles.isEmpty)
        if animate && link == nil {
            let d = CADisplayLink(target: self, selector: #selector(tick(_:)))
            d.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
            d.add(to: .main, forMode: .common)
            link = d
            lastTick = 0
        } else if !animate {
            stop()
        }
        if UIAccessibility.isReduceMotionEnabled {
            // A still frame: advance each streak to its full length once.
            for _ in 0..<Self.trailLength(.wind) { step(1.0 / 30) }
            draw()
            link?.invalidate(); link = nil
        }
    }

    /// Cuts the streaks away along the drift tracks and around particles.
    private func updateMask(_ map: MKMapView) {
        guard !(clearance.lines.isEmpty && clearance.points.isEmpty) else { layer.mask = nil; return }
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = false
        let size = bounds.size
        let image = UIGraphicsImageRenderer(size: size, format: f).image { r in
            let g = r.cgContext
            g.setFillColor(UIColor.black.cgColor)
            g.fill(CGRect(origin: .zero, size: size))
            g.setBlendMode(.clear)
            g.setLineWidth(16)
            g.setLineCap(.round)
            g.setLineJoin(.round)
            for line in clearance.lines where line.count > 1 {
                g.addLines(between: line.map { map.convert($0, toPointTo: self) })
                g.strokePath()
            }
            for c in clearance.points {
                let p = map.convert(c, toPointTo: self)
                g.fillEllipse(in: CGRect(x: p.x - 6, y: p.y - 6, width: 12, height: 12))
            }
        }
        let m = (layer.mask as? CALayer) ?? CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        m.frame = bounds
        m.contents = image.cgImage
        layer.mask = m
        CATransaction.commit()
    }

    /// The map started moving: hide the streaks, which are in screen space.
    func pause() {
        isHidden = true
        stop()
    }

    private func stop() {
        link?.invalidate()
        link = nil
        for l in [wind, current] { (l.shapes + l.halos).forEach { $0.path = nil } }
    }

    override func removeFromSuperview() {
        stop()
        super.removeFromSuperview()
    }

    // MARK: Animation

    @objc private func tick(_ d: CADisplayLink) {
        let dt = lastTick == 0 ? 1.0 / 30 : min(0.1, d.timestamp - lastTick)
        lastTick = d.timestamp
        step(CGFloat(dt))
        draw()
    }

    private func spawn(_ l: Layer, randomAge: Bool) -> Particle {
        var p = Particle()
        guard let cell = l.grid.validCells.randomElement() else { return p }
        let g = l.grid
        p.x = (CGFloat(cell % g.cols) + CGFloat.random(in: 0..<1)) * g.step
        p.y = (CGFloat(cell / g.cols) + CGFloat.random(in: 0..<1)) * g.step
        p.life = Int.random(in: 40...110)
        p.age = randomAge ? Int.random(in: 0..<p.life) : 0
        p.trail = [CGPoint(x: p.x, y: p.y)]
        return p
    }

    private func step(_ dt: CGFloat) {
        for l in [wind, current] {
            for i in l.particles.indices {
                var p = l.particles[i]
                p.age += 1
                guard p.age < p.life, let v = l.grid.velocity(p.x, p.y) else {
                    l.particles[i] = spawn(l, randomAge: false)
                    continue
                }
                p.x += v.dx * dt
                p.y += v.dy * dt
                p.trail.append(CGPoint(x: p.x, y: p.y))
                if p.trail.count > Self.trailLength(l.kind) { p.trail.removeFirst() }
                l.particles[i] = p
            }
        }
    }

    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [wind, current] {
            let paths = (0..<Layer.buckets).map { _ in CGMutablePath() }
            for p in l.particles where p.trail.count > 1 {
                // Older segments go to fainter layers, so each streak fades towards its tail.
                let n = p.trail.count
                for b in 0..<Layer.buckets {
                    let lo = (n - 1) * b / Layer.buckets, hi = (n - 1) * (b + 1) / Layer.buckets
                    guard hi > lo else { continue }
                    paths[b].move(to: p.trail[lo])
                    for k in (lo + 1)...hi { paths[b].addLine(to: p.trail[k]) }
                }
            }
            for b in 0..<Layer.buckets { l.shapes[b].path = paths[b]; l.halos[b].path = paths[b] }
        }
        CATransaction.commit()
    }

    // MARK: Sampling

    private static func sample(_ field: (any FlowField)?, kind: Kind, map: MKMapView, view: UIView, size: CGSize) -> Grid {
        var g = Grid()
        guard let field, !field.isEmpty else { return g }
        let limit = max(Units.metres(nm: 5), 2 * (field.typicalSpacing ?? Units.metres(nm: 15)))
        g.cols = Int(size.width / g.step) + 2
        g.rows = Int(size.height / g.step) + 2
        let n = g.cols * g.rows
        g.vx = Array(repeating: 0, count: n)
        g.vy = Array(repeating: 0, count: n)
        g.valid = Array(repeating: false, count: n)
        let scale = pointsPerSecondPerKnot(kind)
        for r in 0..<g.rows {
            for c in 0..<g.cols {
                let pt = CGPoint(x: CGFloat(c) * g.step, y: CGFloat(r) * g.step)
                let geo = GeoPoint(map.convert(pt, toCoordinateFrom: view))
                guard let v = field.value(at: geo, within: limit) else { continue }
                // Currents stop at the shore.
                if kind == .current, Coastline.shared?.isLand(geo) == true { continue }
                // Direction on screen (the map may be rotated): project a short step along the flow.
                let ahead = map.convert(geo.moved(bearing: v.toward, distance: 100).coordinate, toPointTo: view)
                let dx = ahead.x - pt.x, dy = ahead.y - pt.y
                let len = hypot(dx, dy)
                guard len > 0 else { continue }
                let speed = CGFloat(Units.knots(v.speed)) * scale
                let i = r * g.cols + c
                g.vx[i] = Float(dx / len * speed)
                g.vy[i] = Float(dy / len * speed)
                g.valid[i] = true
            }
        }
        g.validCells = (0..<n).filter { g.valid[$0] }
        return g
    }
}
