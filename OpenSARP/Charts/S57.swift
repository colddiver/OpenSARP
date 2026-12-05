import Foundation
import MapKit

/// Decodes an IHO S-57 ENC cell (base cell `.000` plus sequential update files)
/// into renderable chart features.
nonisolated enum S57 {

    // Object class codes (S-57 Appendix A).
    enum Obj {
        static let BCNCAR = 5, BCNISD = 6, BCNLAT = 7, BCNSAW = 8, BCNSPP = 9
        static let BUAARE = 13, BOYCAR = 14, BOYINB = 15, BOYISD = 16, BOYLAT = 17, BOYSAW = 18, BOYSPP = 19
        static let COALNE = 30, DEPARE = 42, DEPCNT = 43, DRGARE = 46, LAKARE = 69
        static let LNDARE = 71, LNDMRK = 74, LIGHTS = 75, NAVLNE = 85, OBSTRN = 86
        static let RIVERS = 114, SLCONS = 122, SOUNDG = 129, UWTROC = 153, WRECKS = 159
        static let MCOVR = 302
    }
    // Attribute codes.
    enum Att {
        static let COLOUR = 75, DRVAL1 = 87, DRVAL2 = 88, OBJNAM = 116, VALDCO = 174, VALSOU = 179
    }

    struct Key: Hashable, Sendable {
        var rcnm: Int
        var rcid: Int
        init(rcnm: Int, rcid: Int) { self.rcnm = rcnm; self.rcid = rcid }
        init?(name: [UInt8]?) {
            guard let b = name, b.count >= 5 else { return nil }
            rcnm = Int(b[0])
            rcid = Int(b[1]) | Int(b[2]) << 8 | Int(b[3]) << 16 | Int(b[4]) << 24
        }
    }

    struct Pointer: Sendable {
        var key: Key
        var ornt: Int
        var usag: Int
        var topi: Int
        var mask: Int
    }

    struct Vector: Sendable {
        var coords: [(y: Int, x: Int, z: Int?)] = []
        var pointers: [Pointer] = []
    }

    struct Feature: Sendable {
        var objl: Int
        var prim: Int
        var attrs: [Int: String] = [:]
        var spatial: [Pointer] = []
    }

    struct Cell: Sendable {
        var name: String
        var compilationScale: Int = 0
        var comf = 10_000_000.0
        var somf = 10.0
        var edition = ""
        var updateNumber = 0
        var vectors: [Key: Vector] = [:]
        var features: [Key: Feature] = [:]
    }

    // MARK: - Parsing

    static func parse(base: Data, updates: [Data], name: String) throws -> Cell {
        var cell = Cell(name: name)
        try apply(base, to: &cell, isUpdate: false)
        for u in updates { try apply(u, to: &cell, isUpdate: true) }
        guard !cell.vectors.isEmpty || !cell.features.isEmpty else { throw ISO8211.ParseError.notS57 }
        return cell
    }

    private static func pointers(_ f: ISO8211.Field?) -> [Pointer] {
        guard let f else { return [] }
        return f.groups.compactMap { g in
            guard let k = Key(name: g["NAME"]?.bytes) else { return nil }
            return Pointer(key: k, ornt: g["ORNT"]?.int ?? 255, usag: g["USAG"]?.int ?? 255,
                           topi: g["TOPI"]?.int ?? 255, mask: g["MASK"]?.int ?? 255)
        }
    }

    private static func coords(_ r: ISO8211.Record) -> [(y: Int, x: Int, z: Int?)] {
        guard let f = r.field("SG2D") ?? r.field("SG3D") else { return [] }
        var out: [(y: Int, x: Int, z: Int?)] = []
        out.reserveCapacity(f.groups.count)
        for g in f.groups {
            let y: Int = g["YCOO"]?.int ?? 0
            let x: Int = g["XCOO"]?.int ?? 0
            let z: Int? = g["VE3D"]?.int
            out.append((y: y, x: x, z: z))
        }
        return out
    }

    /// Insert / delete / modify a range of a list using 1-based index (S-57 update mechanism).
    private static func edit<T>(_ list: inout [T], instruction: Int, index: Int, count: Int, new: [T]) {
        let i = max(0, min(index - 1, list.count))
        switch instruction {
        case 1: list.insert(contentsOf: new, at: i)
        case 2: list.removeSubrange(i..<min(list.count, i + count))
        case 3:
            for (k, v) in new.prefix(count).enumerated() where i + k < list.count { list[i + k] = v }
        default: break
        }
    }

    private static func apply(_ data: Data, to cell: inout Cell, isUpdate: Bool) throws {
        var reader = try ISO8211.Reader(data: data)
        while let r = try reader.next() {
            if let dspm = r.field("DSPM")?.first {
                if let c = dspm["COMF"]?.double, c > 0 { cell.comf = c }
                if let s = dspm["SOMF"]?.double, s > 0 { cell.somf = s }
                if let sc = dspm["CSCL"]?.int { cell.compilationScale = sc }
            }
            if let dsid = r.field("DSID")?.first {
                if !isUpdate { cell.edition = dsid["EDTN"]?.string ?? "" }
                cell.updateNumber = Int(dsid["UPDN"]?.string ?? "") ?? cell.updateNumber
            }
            if let vrid = r.field("VRID")?.first {
                let key = Key(rcnm: vrid["RCNM"]?.int ?? 0, rcid: vrid["RCID"]?.int ?? 0)
                let ruin = vrid["RUIN"]?.int ?? 1
                switch ruin {
                case 2: cell.vectors[key] = nil
                case 3:
                    guard var v = cell.vectors[key] else { break }
                    if let pc = r.field("VRPC")?.first {
                        edit(&v.pointers, instruction: pc["VPUI"]?.int ?? 0, index: pc["VPIX"]?.int ?? 1,
                             count: pc["NVPT"]?.int ?? 0, new: pointers(r.field("VRPT")))
                    }
                    if let cc = r.field("SGCC")?.first {
                        edit(&v.coords, instruction: cc["CCUI"]?.int ?? 0, index: cc["CCIX"]?.int ?? 1,
                             count: cc["CCNC"]?.int ?? 0, new: coords(r))
                    }
                    cell.vectors[key] = v
                default:
                    cell.vectors[key] = Vector(coords: coords(r), pointers: pointers(r.field("VRPT")))
                }
                continue
            }
            if let frid = r.field("FRID")?.first {
                let key = Key(rcnm: frid["RCNM"]?.int ?? 100, rcid: frid["RCID"]?.int ?? 0)
                let ruin = frid["RUIN"]?.int ?? 1
                var attrs: [Int: String] = [:]
                for f in r.all("ATTF") + r.all("NATF") {
                    for g in f.groups {
                        if let code = g["ATTL"]?.int { attrs[code] = g["ATVL"]?.string ?? "" }
                    }
                }
                switch ruin {
                case 2: cell.features[key] = nil
                case 3:
                    guard var feat = cell.features[key] else { break }
                    for (k, v) in attrs {
                        if v == "\u{7F}" { feat.attrs[k] = nil } else { feat.attrs[k] = v }
                    }
                    if let sc = r.field("FSPC")?.first {
                        edit(&feat.spatial, instruction: sc["FSUI"]?.int ?? 0, index: sc["FSIX"]?.int ?? 1,
                             count: sc["NSPT"]?.int ?? 0, new: pointers(r.field("FSPT")))
                    }
                    cell.features[key] = feat
                default:
                    cell.features[key] = Feature(objl: frid["OBJL"]?.int ?? 0, prim: frid["PRIM"]?.int ?? 255,
                                                 attrs: attrs, spatial: pointers(r.field("FSPT")))
                }
            }
        }
    }
}

// MARK: - Renderable chart

nonisolated enum ENCAreaKind: Int, Sendable { case depth = 0, dredged, lake, builtUp, land }
nonisolated enum ENCLineKind: Sendable { case coastline, depthContour, shoreline, navLine }
nonisolated enum ENCPointKind: Sendable { case light, buoy, beacon, wreck, obstruction, rock, landmark }

nonisolated struct ENCArea: @unchecked Sendable {
    var kind: ENCAreaKind
    var depth: Double?
    var rings: [[MKMapPoint]]
    var bounds: MKMapRect
}
nonisolated struct ENCLine: @unchecked Sendable {
    var kind: ENCLineKind
    var points: [MKMapPoint]
    var bounds: MKMapRect
    var depth: Double?
}
nonisolated struct ENCPoint: @unchecked Sendable {
    var kind: ENCPointKind
    var point: MKMapPoint
    var colour: Int?
    var name: String?
}
nonisolated struct ENCSounding: @unchecked Sendable {
    var point: MKMapPoint
    var depth: Double
}

nonisolated struct ENCChart: @unchecked Sendable, Identifiable {
    var id: String { name }
    var name: String
    var scale: Int
    var edition: String
    var updateNumber: Int
    var bounds: MKMapRect
    var areas: [ENCArea]
    var lines: [ENCLine]
    var points: [ENCPoint]
    var soundings: [ENCSounding]

    var featureCount: Int { areas.count + lines.count + points.count + soundings.count }

    init(cell: S57.Cell) {
        name = cell.name
        scale = cell.compilationScale
        edition = cell.edition
        updateNumber = cell.updateNumber
        let comf = cell.comf, somf = cell.somf

        func mp(_ c: (y: Int, x: Int, z: Int?)) -> MKMapPoint {
            MKMapPoint(CLLocationCoordinate2D(latitude: Double(c.y) / comf, longitude: Double(c.x) / comf))
        }
        // Resolve an edge into an oriented coordinate list with its end nodes.
        func edge(_ p: S57.Pointer) -> (pts: [MKMapPoint], start: S57.Key?, end: S57.Key?)? {
            guard let e = cell.vectors[p.key] else { return nil }
            let begin = e.pointers.first { $0.topi == 1 }?.key
            let finish = e.pointers.first { $0.topi == 2 }?.key
            var pts: [MKMapPoint] = []
            if let b = begin, let n = cell.vectors[b]?.coords.first { pts.append(mp(n)) }
            pts += e.coords.map(mp)
            if let f = finish, let n = cell.vectors[f]?.coords.first { pts.append(mp(n)) }
            if p.ornt == 2 { return (pts.reversed(), finish, begin) }
            return (pts, begin, finish)
        }
        func rect(_ pts: [MKMapPoint]) -> MKMapRect {
            guard let f = pts.first else { return .null }
            var minX = f.x, maxX = f.x, minY = f.y, maxY = f.y
            for p in pts { minX = min(minX, p.x); maxX = max(maxX, p.x); minY = min(minY, p.y); maxY = max(maxY, p.y) }
            return MKMapRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
        func rings(_ f: S57.Feature) -> [[MKMapPoint]] {
            var segs = f.spatial.compactMap(edge)
            var out: [[MKMapPoint]] = []
            while !segs.isEmpty {
                var cur = segs.removeFirst()
                var ring = cur.pts
                let startKey = cur.start
                var guardCount = 0
                while cur.end != startKey || startKey == nil, guardCount < 100_000 {
                    guardCount += 1
                    if let i = segs.firstIndex(where: { $0.start == cur.end && $0.start != nil }) {
                        cur = segs.remove(at: i)
                    } else if let i = segs.firstIndex(where: { $0.end == cur.end && $0.end != nil }) {
                        let s = segs.remove(at: i)
                        cur = (s.pts.reversed(), s.end, s.start)
                    } else { break }
                    ring += cur.pts.dropFirst()
                }
                if ring.count >= 3 { out.append(ring) }
            }
            return out
        }
        func double(_ s: String?) -> Double? { s.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } }

        var areas: [ENCArea] = [], lines: [ENCLine] = [], points: [ENCPoint] = [], soundings: [ENCSounding] = []
        var total = MKMapRect.null

        for f in cell.features.values {
            switch f.prim {
            case 3: // area
                let kind: ENCAreaKind
                switch f.objl {
                case S57.Obj.DEPARE: kind = .depth
                case S57.Obj.DRGARE: kind = .dredged
                case S57.Obj.LNDARE: kind = .land
                case S57.Obj.BUAARE: kind = .builtUp
                case S57.Obj.LAKARE, S57.Obj.RIVERS: kind = .lake
                default: continue
                }
                let r = rings(f)
                guard !r.isEmpty else { continue }
                let b = rect(r.flatMap { $0 })
                total = total.union(b)
                areas.append(ENCArea(kind: kind, depth: double(f.attrs[S57.Att.DRVAL1]), rings: r, bounds: b))
            case 2: // line
                let kind: ENCLineKind
                switch f.objl {
                case S57.Obj.COALNE: kind = .coastline
                case S57.Obj.DEPCNT: kind = .depthContour
                case S57.Obj.SLCONS, S57.Obj.LNDARE: kind = .shoreline
                case S57.Obj.NAVLNE: kind = .navLine
                default: continue
                }
                for seg in f.spatial.compactMap(edge) where seg.pts.count >= 2 {
                    let b = rect(seg.pts)
                    total = total.union(b)
                    lines.append(ENCLine(kind: kind, points: seg.pts, bounds: b, depth: double(f.attrs[S57.Att.VALDCO])))
                }
            case 1: // point
                if f.objl == S57.Obj.SOUNDG {
                    for p in f.spatial {
                        guard let v = cell.vectors[p.key] else { continue }
                        for c in v.coords {
                            soundings.append(ENCSounding(point: mp(c), depth: Double(c.z ?? 0) / somf))
                        }
                    }
                    continue
                }
                let kind: ENCPointKind
                switch f.objl {
                case S57.Obj.LIGHTS: kind = .light
                case S57.Obj.BOYCAR, S57.Obj.BOYINB, S57.Obj.BOYISD, S57.Obj.BOYLAT, S57.Obj.BOYSAW, S57.Obj.BOYSPP: kind = .buoy
                case S57.Obj.BCNCAR, S57.Obj.BCNISD, S57.Obj.BCNLAT, S57.Obj.BCNSAW, S57.Obj.BCNSPP: kind = .beacon
                case S57.Obj.WRECKS: kind = .wreck
                case S57.Obj.OBSTRN: kind = .obstruction
                case S57.Obj.UWTROC: kind = .rock
                case S57.Obj.LNDMRK: kind = .landmark
                default: continue
                }
                guard let p = f.spatial.first, let c = cell.vectors[p.key]?.coords.first else { continue }
                let colour = f.attrs[S57.Att.COLOUR].flatMap { Int($0.split(separator: ",").first ?? "") }
                points.append(ENCPoint(kind: kind, point: mp(c), colour: colour, name: f.attrs[S57.Att.OBJNAM]))
            default: continue
            }
        }
        // Paint order: deep water first, land on top.
        areas.sort { ($0.kind.rawValue, -($0.depth ?? 0)) < ($1.kind.rawValue, -($1.depth ?? 0)) }
        self.areas = areas
        self.lines = lines
        self.points = points
        self.soundings = soundings
        self.bounds = total
    }
}
