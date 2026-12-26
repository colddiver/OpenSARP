import Foundation
import UniformTypeIdentifiers

extension UTType {
    /// An OpenSARP scenario (.opensarp, JSON), declared in OpenSARP-Info.plist.
    nonisolated static let openSARPScenario = UTType(exportedAs: "com.colddiver.opensarp.scenario", conformingTo: .json)
    /// The same file from before the app was renamed (.cansarp), declared as an imported type
    /// so those files still open in the app.
    nonisolated static let legacyCansarpScenario = UTType(importedAs: "com.colddiver.cansarp.scenario", conformingTo: .json)
}

/// Cases and scenarios are stored as JSON in Documents/Cases/<case>/<scenario>.opensarp
/// (visible in the Files app). This replaces the per-case .dat files of CANSARP 5.
enum CaseStore {
    struct Entry: Identifiable, Hashable {
        var id: URL { url }
        var caseName: String
        var scenarioName: String
        var modified: Date
        var url: URL
        var isTraining: Bool
    }

    static var root: URL {
        let u = URL.documentsDirectory.appending(path: "Cases", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func url(for s: Scenario) -> URL {
        root.appending(path: safe(s.caseName), directoryHint: .isDirectory)
            .appending(path: safe(s.name) + "." + fileExtension)
    }

    /// Extension of scenario files, and of those saved before the app was renamed OpenSARP.
    static let fileExtension = "opensarp"
    static let legacyFileExtension = "cansarp"

    static func isScenarioFile(_ url: URL) -> Bool {
        [fileExtension, legacyFileExtension].contains(url.pathExtension.lowercased())
    }

    /// Renames a legacy .cansarp file in the Cases folder to .opensarp, so that saving it does not
    /// leave the old file beside the new one. Returns the file's URL afterwards (unchanged if it is
    /// not a legacy file or a .opensarp file of that name already exists).
    @discardableResult
    static func migrateLegacyFile(_ url: URL) -> URL {
        guard url.pathExtension.lowercased() == legacyFileExtension else { return url }
        let new = url.deletingPathExtension().appendingPathExtension(fileExtension)
        do {
            try FileManager.default.moveItem(at: url, to: new)
            return new
        } catch {
            return url
        }
    }

    static func safe(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        return s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespaces)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    static func save(_ s: Scenario) throws {
        let u = url(for: s)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(s).write(to: u, options: .atomic)
    }

    static func load(_ url: URL) throws -> Scenario {
        try decoder.decode(Scenario.self, from: Data(contentsOf: url))
    }

    /// Reads a scenario from a file outside the app (security-scoped URL from the Files app).
    static func loadExternal(_ url: URL) throws -> Scenario {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        return try load(url)
    }

    static func exists(_ s: Scenario) -> Bool {
        let u = url(for: s)
        // A legacy file counts too: it is renamed to this name when the cases are listed.
        return [u, u.deletingPathExtension().appendingPathExtension(legacyFileExtension)]
            .contains { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    /// The scenario renamed "<name> (2)", "<name> (3)"… to the first name not saved in its case.
    static func withUniqueName(_ s: Scenario) -> Scenario {
        guard exists(s) else { return s }
        var c = s
        c.id = UUID()
        var n = 2
        repeat { c.name = "\(s.name) (\(n))"; n += 1 } while exists(c)
        return c
    }

    static func delete(_ url: URL) {
        try? FileManager.default.removeItem(at: url)
        let dir = url.deletingLastPathComponent()
        if (try? FileManager.default.contentsOfDirectory(atPath: dir.path()))?.isEmpty == true {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    static func list() -> [Entry] {
        let fm = FileManager.default
        var out: [Entry] = []
        for dir in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            for f in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            where isScenarioFile(f) {
                let f = migrateLegacyFile(f)
                guard let s = try? load(f) else { continue }
                out.append(Entry(caseName: s.caseName, scenarioName: s.name, modified: s.modified, url: f, isTraining: s.isTraining))
            }
        }
        return out.sorted { $0.modified > $1.modified }
    }

    // MARK: Saved views (View Manager)

    static var viewsURL: URL { URL.documentsDirectory.appending(path: "views.json") }

    static func loadViews() -> [SavedView] {
        (try? Data(contentsOf: viewsURL)).flatMap { try? decoder.decode([SavedView].self, from: $0) } ?? []
    }

    static func saveViews(_ v: [SavedView]) {
        try? encoder.encode(v).write(to: viewsURL, options: .atomic)
    }
}
