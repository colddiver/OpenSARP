import Foundation

/// Probability map: the weighted particles of every search object gathered into square
/// cells (SAROPS displays its particle distribution the same way). A cell's probability is
/// the share of the total probability in it. With several search objects, each object's
/// cloud counts by its current share of the likelihood (`ObjectShares`), so the map shows
/// where the missing vessel or its people most probably are, whatever form they are in.
///
/// Particles searched without success carry less weight (see `SearchEffort`), so well
/// searched cells drop in probability and the rest of the map rises.
nonisolated struct ProbabilityGrid: Sendable {
    struct Cell: Sendable {
        var col: Int
        var row: Int
        var probability: Double
    }

    /// Local frame of the grid: cell (c, r) spans x ∈ [c·size, (c+1)·size), same for y.
    var origin: GeoPoint
    var cellSize: Double          // metres
    /// Cells holding any probability.
    var cells: [Cell]
    var maxProbability: Double
    /// Cells at or above these probabilities hold 50 % / 90 % of the total.
    var threshold50: Double
    var threshold90: Double
    /// Number of cells (and their area) making up the 50 % / 90 % areas.
    var cells50: Int
    var cells90: Int

    var cellAreaNM2: Double { Units.nm(cellSize) * Units.nm(cellSize) }

    func corners(_ c: Cell) -> [GeoPoint] {
        let x0 = Double(c.col) * cellSize, y0 = Double(c.row) * cellSize
        let x1 = x0 + cellSize, y1 = y0 + cellSize
        return [GeoPoint.fromLocal(x: x0, y: y0, origin: origin), GeoPoint.fromLocal(x: x1, y: y0, origin: origin),
                GeoPoint.fromLocal(x: x1, y: y1, origin: origin), GeoPoint.fromLocal(x: x0, y: y1, origin: origin)]
    }

    /// Probability of the cell containing `p` (0 outside the grid).
    func probability(at p: GeoPoint) -> Double {
        let v = p.localXY(from: origin)
        let c = Int(floor(v.x / cellSize)), r = Int(floor(v.y / cellSize))
        return cells.first { $0.col == c && $0.row == r }?.probability ?? 0
    }

    static let minimumCell = Units.metres(nm: 0.1)
    static let particlesPerCell = 8.0

    /// Probability that tops the colour scale: the 98th percentile cell, so a few cells where
    /// particles pile up (aground on a point, say) do not wash the rest of the map out.
    var colourScaleTop: Double {
        let sorted = cells.map(\.probability).sorted()
        guard !sorted.isEmpty else { return 0 }
        return sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.98))]
    }

    /// Grids the frames' weighted particles. The cell size is the smallest that gives
    /// `cellsAcross` cells across any one object's cloud while holding about 8 particles a
    /// cell, and at least 0.1 NM.
    static func build(_ frames: [EnsembleFrame], shares: [UUID: Double] = [:], cellsAcross: Int) -> ProbabilityGrid? {
        let used = frames.filter { $0.positions.count >= 10 }
        guard !used.isEmpty, let origin = ParticleStats.centroid(used.flatMap(\.hull)) else { return nil }
        let xy = used.map { f in f.positions.map { $0.localXY(from: origin) } }
        var size = Double.infinity
        for (f, pts) in zip(used, xy) {
            let w = (pts.map(\.x).max()! - pts.map(\.x).min()!), h = (pts.map(\.y).max()! - pts.map(\.y).min()!)
            // Enough particles per cell (about 8 on average over the hull) that the map shows
            // the distribution rather than the sampling noise of the particles.
            let hullArea = Units.metres(nm: 1) * Units.metres(nm: 1) * PODCalculator.areaNM2(f.hull)
            let byCount = (hullArea * particlesPerCell / Double(pts.count)).squareRoot()
            size = min(size, max(max(w, h) / Double(max(4, cellsAcross)), byCount))
        }
        // A tight cloud (all aground at one spot, or just released) would give cells of a few
        // metres; search planning has no use for cells under a tenth of a mile.
        size = max(size, minimumCell)
        struct Key: Hashable { var c: Int; var r: Int }
        var mass: [Key: Double] = [:]
        let shareSum = used.map { shares[$0.targetID] ?? 1 }.reduce(0, +)
        for (f, pts) in zip(used, xy) {
            let share = shareSum > 0 ? (shares[f.targetID] ?? 1) / shareSum : 1 / Double(used.count)
            guard share > 0 else { continue }
            for (p, w) in zip(pts, f.weights) where w > 0 {
                mass[Key(c: Int(floor(p.x / size)), r: Int(floor(p.y / size))), default: 0] += w * share
            }
        }
        let cells = mass.map { Cell(col: $0.key.c, row: $0.key.r, probability: $0.value) }
        let sorted = cells.map(\.probability).sorted(by: >)
        func threshold(_ level: Double) -> (Double, Int) {
            var acc = 0.0
            for (i, v) in sorted.enumerated() { acc += v; if acc >= level - 1e-9 { return (v, i + 1) } }
            return (sorted.last ?? 0, sorted.count)
        }
        let (t50, n50) = threshold(0.5), (t90, n90) = threshold(0.9)
        return ProbabilityGrid(origin: origin, cellSize: size, cells: cells, maxProbability: sorted.first ?? 0,
                               threshold50: t50, threshold90: t90, cells50: n50, cells90: n90)
    }
}
