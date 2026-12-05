import MapKit
import UIKit

/// Map overlay wrapping one decoded ENC cell.
nonisolated final class ENCOverlay: NSObject, MKOverlay {
    let chart: ENCChart
    let boundingMapRect: MKMapRect
    let coordinate: CLLocationCoordinate2D
    var showSoundings = true

    init(chart: ENCChart) {
        self.chart = chart
        boundingMapRect = chart.bounds
        coordinate = MKMapPoint(x: chart.bounds.midX, y: chart.bounds.midY).coordinate
    }
}

/// Simplified S-52-style day palette rendering of an ENC cell.
nonisolated final class ENCRenderer: MKOverlayRenderer {
    private var chart: ENCChart { (overlay as! ENCOverlay).chart }

    static let land = UIColor(red: 0.96, green: 0.90, blue: 0.70, alpha: 1)
    static let builtUp = UIColor(red: 0.85, green: 0.78, blue: 0.58, alpha: 1)
    static let intertidal = UIColor(red: 0.62, green: 0.78, blue: 0.62, alpha: 1)
    static let shallow = UIColor(red: 0.55, green: 0.74, blue: 0.95, alpha: 1)
    static let medium = UIColor(red: 0.72, green: 0.85, blue: 0.98, alpha: 1)
    static let deep = UIColor(red: 0.90, green: 0.95, blue: 1.00, alpha: 1)
    static let deepest = UIColor(white: 0.99, alpha: 1)

    static func depthColour(_ d: Double?) -> UIColor {
        guard let d else { return medium }
        if d < 0 { return intertidal }
        if d < 5 { return shallow }
        if d < 10 { return medium }
        if d < 20 { return deep }
        return deepest
    }

    override func draw(_ mapRect: MKMapRect, zoomScale: MKZoomScale, in ctx: CGContext) {
        let lw = 1 / zoomScale
        let c = chart
        ctx.setLineJoin(.round)

        for a in c.areas where a.bounds.intersects(mapRect) {
            let fill: UIColor
            switch a.kind {
            case .depth, .dredged: fill = Self.depthColour(a.depth)
            case .land: fill = Self.land
            case .builtUp: fill = Self.builtUp
            case .lake: fill = Self.medium
            }
            let path = CGMutablePath()
            for ring in a.rings {
                path.addLines(between: ring.map { point(for: $0) })
                path.closeSubpath()
            }
            ctx.addPath(path)
            ctx.setFillColor(fill.cgColor)
            ctx.fillPath(using: .evenOdd)
            if a.kind == .dredged {
                ctx.addPath(path)
                ctx.setStrokeColor(UIColor.gray.cgColor)
                ctx.setLineWidth(lw)
                ctx.setLineDash(phase: 0, lengths: [4 * lw, 3 * lw])
                ctx.strokePath()
                ctx.setLineDash(phase: 0, lengths: [])
            }
        }

        for l in c.lines where l.bounds.intersects(mapRect) {
            let colour: UIColor, width: CGFloat
            switch l.kind {
            case .coastline: colour = .black; width = 1.4
            case .shoreline: colour = UIColor(white: 0.25, alpha: 1); width = 1
            case .depthContour: colour = UIColor(red: 0.35, green: 0.5, blue: 0.65, alpha: 0.8); width = 0.6
            case .navLine: colour = .black; width = 0.6
            }
            ctx.addLines(between: l.points.map { point(for: $0) })
            ctx.setStrokeColor(colour.cgColor)
            ctx.setLineWidth(width * lw)
            if l.kind == .navLine { ctx.setLineDash(phase: 0, lengths: [6 * lw, 4 * lw]) }
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
        }

        // Symbols scale with the screen, not the map.
        let r = 4 * lw
        for p in c.points where mapRect.contains(p.point) {
            let pt = point(for: p.point)
            let colour = Self.s57Colour(p.colour)
            switch p.kind {
            case .light:
                ctx.setFillColor(UIColor.magenta.withAlphaComponent(0.8).cgColor)
                ctx.fillEllipse(in: CGRect(x: pt.x - r * 0.9, y: pt.y - r * 2.6, width: r * 1.8, height: r * 2.6))
            case .buoy:
                ctx.setFillColor((colour ?? .darkGray).cgColor)
                ctx.fillEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r))
                ctx.setStrokeColor(UIColor.black.cgColor); ctx.setLineWidth(0.6 * lw)
                ctx.strokeEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r))
            case .beacon:
                ctx.setFillColor((colour ?? .black).cgColor)
                ctx.fill(CGRect(x: pt.x - r * 0.7, y: pt.y - r * 2, width: r * 1.4, height: r * 2))
            case .wreck, .obstruction, .rock:
                ctx.setStrokeColor(UIColor.black.cgColor)
                ctx.setLineWidth(0.8 * lw)
                ctx.move(to: CGPoint(x: pt.x - r, y: pt.y)); ctx.addLine(to: CGPoint(x: pt.x + r, y: pt.y))
                ctx.move(to: CGPoint(x: pt.x, y: pt.y - r)); ctx.addLine(to: CGPoint(x: pt.x, y: pt.y + r))
                if p.kind != .rock { ctx.strokeEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r)) }
                ctx.strokePath()
            case .landmark:
                ctx.setStrokeColor(UIColor.black.cgColor); ctx.setLineWidth(0.8 * lw)
                ctx.strokeEllipse(in: CGRect(x: pt.x - r, y: pt.y - r, width: 2 * r, height: 2 * r))
            }
        }

        // Soundings only when zoomed in enough to read them.
        let showSoundings = (overlay as! ENCOverlay).showSoundings
        if showSoundings && zoomScale > 0.03 {
            UIGraphicsPushContext(ctx)
            let font = UIFont.systemFont(ofSize: 9 * lw, weight: .regular)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(white: 0.3, alpha: 1)]
            for s in c.soundings where mapRect.contains(s.point) {
                let pt = point(for: s.point)
                let text = s.depth < 31 && s.depth != s.depth.rounded()
                    ? String(format: "%.1f", s.depth) : String(Int(s.depth.rounded()))
                let size = (text as NSString).size(withAttributes: attrs)
                (text as NSString).draw(at: CGPoint(x: pt.x - size.width / 2, y: pt.y - size.height / 2), withAttributes: attrs)
            }
            UIGraphicsPopContext()
        }
    }

    static func s57Colour(_ code: Int?) -> UIColor? {
        switch code {
        case 1: .white
        case 2: .black
        case 3: .systemRed
        case 4: .systemGreen
        case 5: .systemBlue
        case 6: .systemYellow
        case 7: .gray
        case 8: .brown
        case 9: UIColor(red: 1, green: 0.75, blue: 0, alpha: 1)
        case 10: .purple
        case 11: .orange
        case 12: .magenta
        case 13: .systemPink
        default: nil
        }
    }
}

/// Online ENC chart display from an ArcGIS Maritime Chart Service (vector ENC data rendered
/// server-side with S-52 symbology), requested as Web Mercator WMS tiles.
nonisolated final class WMSChartTileOverlay: MKTileOverlay {
    enum Source: Sendable {
        /// NOAA ENC Chart Display Service: US waters.
        case noaa
        /// Canadian Hydrographic Service ENC Maritime Chart Service (DFO), published under the
        /// Open Government Licence – Canada. Not for navigation.
        case chs

        var endpoint: String {
            switch self {
            case .noaa: "https://gis.charttools.noaa.gov/arcgis/rest/services/MCS/NOAAChartDisplay/MapServer/exts/MaritimeChartService/WMSServer"
            case .chs: "https://egisp.dfo-mpo.gc.ca/arcgis/rest/services/chs/ENC_MaritimeChartService/MapServer/exts/MaritimeChartService/WMSServer"
            }
        }

        /// CHS layer 0 (chart display information) outlines every cell's limits, and 8, 9, 11 and 12
        /// (data quality, low accuracy, shallow water, overscale) cover the chart in patterns: left out.
        /// The CHS server idles when unused: the first tiles can take a minute while it wakes.
        /// Folder name in the tile cache; changing the layers starts a fresh cache.
        var cacheName: String {
            switch self {
            case .noaa: "noaa-" + layers.replacingOccurrences(of: ",", with: "-")
            case .chs: "chs-" + layers.replacingOccurrences(of: ",", with: "-")
            }
        }

        var layers: String {
            switch self {
            case .noaa: "0,1,2,3,4,5,6,7"
            case .chs: "1,2,3,4,5,6,7,10"
            }
        }
    }

    let source: Source

    init(_ source: Source) {
        self.source = source
        super.init(urlTemplate: nil)
        canReplaceMapContent = false
        minimumZ = 3
        maximumZ = 19
        tileSize = CGSize(width: 256, height: 256)
    }

    override func url(forTilePath path: MKTileOverlayPath) -> URL {
        let worldSize = 40_075_016.685_578_49
        let origin = worldSize / 2
        let tiles = Double(1 << path.z)
        let span = worldSize / tiles
        let minX = -origin + Double(path.x) * span
        let maxY = origin - Double(path.y) * span
        let bbox = String(format: "%.3f,%.3f,%.3f,%.3f", minX, maxY - span, minX + span, maxY)
        var c = URLComponents(string: source.endpoint)!
        c.queryItems = [
            .init(name: "SERVICE", value: "WMS"), .init(name: "REQUEST", value: "GetMap"),
            .init(name: "VERSION", value: "1.3.0"), .init(name: "LAYERS", value: source.layers),
            .init(name: "STYLES", value: ""), .init(name: "CRS", value: "EPSG:3857"),
            .init(name: "BBOX", value: bbox), .init(name: "WIDTH", value: "256"), .init(name: "HEIGHT", value: "256"),
            .init(name: "FORMAT", value: "image/png"), .init(name: "TRANSPARENT", value: "TRUE"),
        ]
        return c.url!
    }

    /// Tiles come through our own session rather than MapKit's loader: the CHS server sometimes
    /// answers a GetMap with an HTML page and status 200 (one of the back ends behind its load
    /// balancer), which MapKit would take as a finished, empty tile and never request again.
    /// Only PNG data counts as a tile; anything else is retried, and a tile that still fails is
    /// reported as an error so MapKit asks for it again the next time it is shown.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        // No cookies: the load balancer's affinity cookie would pin every request to one back end.
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        // An idle CHS server takes up to a minute or more to answer its first requests.
        config.timeoutIntervalForRequest = 90
        config.httpMaximumConnectionsPerHost = 6
        // The servers mark tiles as already expired (max-age=0), so URLCache never serves them:
        // ChartTileCache keeps them instead.
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    private static let attempts = 4

    override func loadTile(at path: MKTileOverlayPath, result: @escaping (Data?, (any Error)?) -> Void) {
        let key = ChartTileCache.Key(source: source.cacheName, z: path.z, x: path.x, y: path.y)
        let cached = ChartTileCache.tile(key)
        if let cached, cached.fresh { result(cached.data, nil); return }
        let request = URLRequest(url: url(forTilePath: path))
        Task.detached {
            var failure: (any Error)? = URLError(.cannotDecodeContentData)
            for attempt in 0..<Self.attempts {
                if attempt > 0 { try? await Task.sleep(for: .seconds(Double(attempt))) }
                do {
                    let (data, response) = try await Self.session.data(for: request)
                    if Self.isPNG(data), (response as? HTTPURLResponse)?.statusCode == 200 {
                        ChartTileCache.store(data, key)
                        result(data, nil); return
                    }
                    failure = URLError(.cannotDecodeContentData)
                } catch {
                    failure = error
                    if (error as? URLError)?.code == .cancelled { break }
                }
            }
            // Offline or the server is down: an expired tile beats a blank square.
            if let cached { result(cached.data, nil) } else { result(nil, failure) }
        }
    }

    private static func isPNG(_ data: Data) -> Bool {
        data.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    }
}

/// Online chart tiles kept in memory and on disk (in Caches, which iOS may purge when space runs
/// low), so panning and zooming back over an area doesn't download it again. Tiles are reused
/// for two weeks, then fetched again; an expired tile is still shown when the fetch fails.
nonisolated enum ChartTileCache {
    struct Key: Sendable {
        let source: String
        let z: Int, x: Int, y: Int
        var name: String { "\(source)/\(z)/\(x)/\(y)" }
    }

    static let maxAge: TimeInterval = 14 * 86_400

    nonisolated(unsafe) private static let memory: NSCache<NSString, NSData> = {
        let c = NSCache<NSString, NSData>()
        c.totalCostLimit = 48 << 20
        return c
    }()

    static var directory: URL {
        URL.cachesDirectory.appending(path: "ChartTiles", directoryHint: .isDirectory)
    }

    private static func file(_ key: Key) -> URL {
        directory.appending(path: key.name + ".png", directoryHint: .notDirectory)
    }

    static func tile(_ key: Key) -> (data: Data, fresh: Bool)? {
        if let d = memory.object(forKey: key.name as NSString) { return (d as Data, true) }
        let url = file(key)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        let fresh = Date().timeIntervalSince(modified) < maxAge
        if fresh { memory.setObject(data as NSData, forKey: key.name as NSString, cost: data.count) }
        return (data, fresh)
    }

    static func store(_ data: Data, _ key: Key) {
        memory.setObject(data as NSData, forKey: key.name as NSString, cost: data.count)
        let url = file(key)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// Bytes on disk.
    static func size() -> Int {
        guard let e = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.fileAllocatedSizeKey]) else { return 0 }
        var total = 0
        for case let url as URL in e {
            total += (try? url.resourceValues(forKeys: [.fileAllocatedSizeKey]))?.fileAllocatedSize ?? 0
        }
        return total
    }

    static func clear() {
        memory.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
    }
}
