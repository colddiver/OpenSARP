// Exporter for compare.py: runs OpenSARP's Monte Carlo engine on one search object of a
// .cansarp scenario, in OpenDrift-compatible settings, and writes JSON with
//   - the seeding (LKP or release line, σ, Leeway object type, number, jibing),
//   - the wind and current fields as the engine interpolates them, hourly on a regular
//     lat/lon grid (for OpenDrift's generic CF reader),
//   - the engine's particles every hour.
//
// Built by compare.py with the app's engine sources:
//   swiftc -O -o export tools/opendrift-compare/main.swift "OpenSARP/Model/"*.swift \
//     "OpenSARP/Engine/"{DriftEngine,MonteCarlo,Patterns,Coastline}.swift "OpenSARP/Engine/Probability/"*.swift
// Usage: export <scenario.opensarp> <target index> <hours> <particles> <step minutes> <out.json> [coastline.bin]

import Foundation

let args = CommandLine.arguments
guard args.count >= 7 else {
    FileHandle.standardError.write(Data("usage: export <scenario.opensarp> <target index> <hours> <particles> <step minutes> <out.json> [coastline.bin]\n".utf8))
    exit(2)
}
let dec = JSONDecoder()
dec.dateDecodingStrategy = .iso8601
func load() -> Scenario {
    do { return try dec.decode(Scenario.self, from: try Data(contentsOf: URL(fileURLWithPath: args[1]))) } catch {
        FileHandle.standardError.write(Data("cannot read scenario: \(error)\n".utf8)); exit(1)
    }
}
var s = load()
let index = Int(args[2]) ?? 0, hours = Double(args[3]) ?? 24, particles = Int(args[4]) ?? 2000
let stepMinutes = Double(args[5]) ?? 10
guard index < s.targets.count else { FileHandle.standardError.write(Data("no target \(index)\n".utf8)); exit(1) }
let coast = args.count > 7 ? try? Coastline(url: URL(fileURLWithPath: args[7])) : nil

// OpenDrift Leeway's model: current + leeway, no wind perturbation, no current noise,
// no CANSARP wind current; same step.
var t = s.targets[index]
t.reverseDrift = false
t.useLeeway = true
s.targets = [t]
s.settings.useLeeway = true
s.settings.useWindCurrent = false
s.settings.useSubjectiveCurrent = true
s.settings.monteCarlo.windSigma = 0
s.settings.monteCarlo.currentSigma = 0
s.settings.monteCarlo.particles = particles
s.settings.stepMinutes = stepMinutes
let start = t.time, end = t.time.addingTimeInterval(hours * 3600)
let result = MonteCarloEngine.run(s, timeline: start...end, coast: coast)[t.id]!

// Hourly particle positions.
var ours: [[String: Any]] = []
var bbox = (s: 90.0, n: -90.0, w: 180.0, e: -180.0)
var h = 0.0
while h <= hours + 1e-6 {
    let time = start.addingTimeInterval(h * 3600)
    if let snap = result.snapshot(at: time) {
        ours.append(["time": ISO8601DateFormatter().string(from: time),
                     "lat": snap.positions.map { $0.lat }, "lon": snap.positions.map { $0.lon }, "stranded": snap.stranded])
        for p in snap.positions {
            bbox = (min(bbox.s, p.lat), max(bbox.n, p.lat), min(bbox.w, p.lon), max(bbox.e, p.lon))
        }
    }
    h += 1
}

// Forcing on a regular grid around everything the particles visit (plus a margin).
let margin = 0.25
let (south, north, west, east) = (bbox.s - margin, bbox.n + margin, bbox.w - margin / cos(bbox.s * .pi / 180), bbox.e + margin / cos(bbox.s * .pi / 180))
let n = 40
let lats = (0..<n).map { south + (north - south) * Double($0) / Double(n - 1) }
let lons = (0..<n).map { west + (east - west) * Double($0) / Double(n - 1) }
let wind = ObservationField(s.winds, persist: s.settings.persistObservations, directionIsFrom: true)
let curr = ObservationField(s.currents, persist: s.settings.persistObservations, directionIsFrom: false)
var times: [String] = []
var wu: [[[Double]]] = [], wv: [[[Double]]] = [], cu: [[[Double]]] = [], cv: [[[Double]]] = []
h = -1
while h <= hours + 1 + 1e-6 {
    let time = start.addingTimeInterval(h * 3600)
    times.append(ISO8601DateFormatter().string(from: time))
    let fw = wind.frame(at: time), fc = curr.frame(at: time)
    func grid(_ f: ObservationField.Frame) -> ([[Double]], [[Double]]) {
        var u = [[Double]](), v = [[Double]]()
        for la in lats {
            var ru = [Double](), rv = [Double]()
            for lo in lons {
                if let x = f.value(at: GeoPoint(lat: la, lon: lo)) {
                    let r = x.toward * .pi / 180
                    ru.append(x.speed * sin(r)); rv.append(x.speed * cos(r))
                } else { ru.append(0); rv.append(0) }
            }
            u.append(ru); v.append(rv)
        }
        return (u, v)
    }
    let (a, b) = grid(fw), (c, d) = grid(fc)
    wu.append(a); wv.append(b); cu.append(c); cv.append(d)
    h += 1
}

var seed: [String: Any] = [
    "lat": t.position.lat, "lon": t.position.lon, "time": ISO8601DateFormatter().string(from: t.time),
    "sigma_m": Units.metres(nm: t.initialErrorNM) / 2, "object_type": t.leewayClassID, "object_name": t.leewayClass.key,
    "number": particles, "jibe_per_hour": s.settings.monteCarlo.jibePercentPerHour / 100,
    "release_hours": s.settings.monteCarlo.releaseWindowHours,
]
if let e = t.releaseEnd {
    seed["end_lat"] = e.lat; seed["end_lon"] = e.lon
    seed["end_sigma_m"] = Units.metres(nm: t.releaseEndErrorNM ?? t.initialErrorNM) / 2
}
if let a = t.seedArea, a.count >= 3 { seed["area_lat"] = a.map { $0.lat }; seed["area_lon"] = a.map { $0.lon } }

let out: [String: Any] = [
    "target": t.displayName, "hours": hours, "step_minutes": stepMinutes, "seed": seed,
    "grid": ["lat": lats, "lon": lons, "time": times, "wind_u": wu, "wind_v": wv, "current_u": cu, "current_v": cv],
    "ours": ours,
]
try JSONSerialization.data(withJSONObject: out).write(to: URL(fileURLWithPath: args[6]))
print("exported \(ours.count) hourly clouds of \(particles) particles; forcing \(times.count) h on \(n)×\(n)")
