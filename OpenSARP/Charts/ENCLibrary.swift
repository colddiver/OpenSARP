import Foundation
import Compression
import Observation

/// Minimal ZIP reader (stored + deflate) used to unpack NOAA ENC downloads.
nonisolated enum ZipReader {
    struct Entry { var name: String; var data: Data }

    enum ZipError: Error, LocalizedError {
        case invalid, unsupported(String)
        var errorDescription: String? {
            switch self {
            case .invalid: "The ZIP archive is invalid."
            case .unsupported(let n): "Unsupported compression for \(n)."
            }
        }
    }

    static func entries(_ data: Data, include: (String) -> Bool) throws -> [Entry] {
        let b = [UInt8](data)
        func u16(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        // Locate end of central directory.
        var eocd = -1
        var i = b.count - 22
        while i >= max(0, b.count - 65_557) {
            if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 0x05, b[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.invalid }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        var out: [Entry] = []
        for _ in 0..<count {
            guard p + 46 <= b.count, u32(p) == 0x0201_4B50 else { throw ZipError.invalid }
            let method = u16(p + 10)
            let csize = u32(p + 20), usize = u32(p + 24)
            let nlen = u16(p + 28), elen = u16(p + 30), clen = u16(p + 32)
            let local = u32(p + 42)
            let name = String(decoding: b[(p + 46)..<(p + 46 + nlen)], as: UTF8.self)
            p += 46 + nlen + elen + clen
            guard include(name) else { continue }
            guard local + 30 <= b.count else { throw ZipError.invalid }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + csize <= b.count else { throw ZipError.invalid }
            let comp = Data(b[start..<(start + csize)])
            switch method {
            case 0: out.append(Entry(name: name, data: comp))
            case 8: out.append(Entry(name: name, data: try inflate(comp, size: usize)))
            default: throw ZipError.unsupported(name)
            }
        }
        return out
    }

    private static func inflate(_ data: Data, size: Int) throws -> Data {
        var dst = Data(count: max(size, 1))
        let n = dst.withUnsafeMutableBytes { d in
            data.withUnsafeBytes { s in
                compression_decode_buffer(d.bindMemory(to: UInt8.self).baseAddress!, size,
                                          s.bindMemory(to: UInt8.self).baseAddress!, data.count,
                                          nil, COMPRESSION_ZLIB)
            }
        }
        guard n == size else { throw ZipError.invalid }
        return dst
    }
}

/// Stores imported ENC cells in Documents/ENC/<CELL>/ and decodes them for display.
@Observable
final class ENCLibrary {
    struct CellInfo: Identifiable, Hashable {
        var id: String { name }
        var name: String
        var files: Int
        var enabled: Bool
    }

    private(set) var cells: [CellInfo] = []
    private(set) var charts: [String: ENCChart] = [:]
    var busy = false
    var lastError: String?
    var lastMessage: String?

    static var root: URL {
        let u = URL.documentsDirectory.appending(path: "ENC", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    private var disabled: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "enc.disabled") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "enc.disabled") }
    }

    var enabledCharts: [ENCChart] {
        cells.filter(\.enabled).compactMap { charts[$0.name] }
    }

    func reload() {
        let fm = FileManager.default
        let dirs = (try? fm.contentsOfDirectory(at: Self.root, includingPropertiesForKeys: nil)) ?? []
        let off = disabled
        cells = dirs.compactMap { d in
            let files = (try? fm.contentsOfDirectory(atPath: d.path())) ?? []
            guard files.contains(where: { $0.hasSuffix(".000") }) else { return nil }
            let name = d.lastPathComponent
            return CellInfo(name: name, files: files.count, enabled: !off.contains(name))
        }.sorted { $0.name < $1.name }
        Task { await decodeMissing() }
    }

    func setEnabled(_ name: String, _ on: Bool) {
        var d = disabled
        if on { d.remove(name) } else { d.insert(name) }
        disabled = d
        if let i = cells.firstIndex(where: { $0.name == name }) { cells[i].enabled = on }
    }

    func delete(_ name: String) {
        try? FileManager.default.removeItem(at: Self.root.appending(path: name))
        charts[name] = nil
        reload()
    }

    private func decodeMissing() async {
        let todo = cells.map(\.name).filter { charts[$0] == nil }
        guard !todo.isEmpty else { return }
        busy = true
        defer { busy = false }
        for name in todo {
            let dir = Self.root.appending(path: name)
            do {
                let chart = try await Task.detached(priority: .userInitiated) { try Self.decode(directory: dir, name: name) }.value
                charts[name] = chart
            } catch {
                lastError = "\(name): \(error.localizedDescription)"
            }
        }
    }

    nonisolated static func decode(directory: URL, name: String) throws -> ENCChart {
        let base = try Data(contentsOf: directory.appending(path: "\(name).000"))
        var updates: [Data] = []
        var n = 1
        while let d = try? Data(contentsOf: directory.appending(path: String(format: "%@.%03d", name, n))) {
            updates.append(d); n += 1
        }
        return ENCChart(cell: try S57.parse(base: base, updates: updates, name: name))
    }

    /// Import a .000 cell (with sibling update files) or a NOAA ENC .zip.
    func importFile(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            if url.pathExtension.lowercased() == "zip" {
                try importZip(try Data(contentsOf: url))
            } else {
                let name = url.deletingPathExtension().lastPathComponent.uppercased()
                let dir = Self.root.appending(path: name)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let src = url.deletingLastPathComponent()
                let siblings = (try? FileManager.default.contentsOfDirectory(at: src, includingPropertiesForKeys: nil)) ?? [url]
                for f in siblings where f.deletingPathExtension().lastPathComponent.uppercased() == name
                    && f.pathExtension.count == 3 && Int(f.pathExtension) != nil {
                    let dst = dir.appending(path: "\(name).\(f.pathExtension)")
                    try? FileManager.default.removeItem(at: dst)
                    try FileManager.default.copyItem(at: f, to: dst)
                }
                if !FileManager.default.fileExists(atPath: dir.appending(path: "\(name).000").path()) {
                    try FileManager.default.copyItem(at: url, to: dir.appending(path: "\(name).000"))
                }
                charts[name] = nil
                lastMessage = "Imported \(name)."
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        reload()
    }

    private func importZip(_ data: Data) throws {
        let entries = try ZipReader.entries(data) { name in
            let ext = (name as NSString).pathExtension
            return ext.count == 3 && Int(ext) != nil
        }
        guard !entries.isEmpty else { throw ZipReader.ZipError.invalid }
        var names = Set<String>()
        for e in entries {
            let file = (e.name as NSString).lastPathComponent
            let cell = (file as NSString).deletingPathExtension.uppercased()
            let dir = Self.root.appending(path: cell)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try e.data.write(to: dir.appending(path: "\(cell).\((file as NSString).pathExtension)"))
            names.insert(cell)
            charts[cell] = nil
        }
        lastMessage = "Imported \(names.sorted().joined(separator: ", "))."
    }

    /// Download a NOAA ENC cell by name, e.g. US5BOSCD (https://charts.noaa.gov/ENCs/).
    func download(cell raw: String) async {
        let cell = raw.trimmingCharacters(in: .whitespaces).uppercased()
        guard cell.range(of: "^[A-Z0-9]{8}$", options: .regularExpression) != nil,
              let url = URL(string: "https://charts.noaa.gov/ENCs/\(cell).zip") else {
            lastError = "Enter an 8-character ENC cell name such as US5BOSCD."
            return
        }
        busy = true
        defer { busy = false }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                lastError = "NOAA has no ENC named \(cell)."
                return
            }
            try importZip(data)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        reload()
    }
}
