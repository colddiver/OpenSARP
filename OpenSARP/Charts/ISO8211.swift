import Foundation

/// Minimal ISO/IEC 8211 reader sufficient for IHO S-57 ENC cells.
/// The Data Descriptive Record (DDR) supplies the subfield formats; data records are
/// decoded generically into named subfield values.
nonisolated enum ISO8211 {

    enum ParseError: Error, LocalizedError {
        case truncated, badLeader, notS57
        var errorDescription: String? {
            switch self {
            case .truncated: "The chart file is truncated."
            case .badLeader: "The file is not a valid ISO 8211 file."
            case .notS57: "The file is not an S-57 ENC cell."
            }
        }
    }

    enum Value: Sendable {
        case int(Int)
        case double(Double)
        case string(String)
        case bytes([UInt8])

        var int: Int? {
            switch self {
            case .int(let v): v
            case .double(let v): Int(v)
            case .string(let s): Int(s.trimmingCharacters(in: .whitespaces))
            case .bytes: nil
            }
        }
        var double: Double? {
            switch self {
            case .int(let v): Double(v)
            case .double(let v): v
            case .string(let s): Double(s.trimmingCharacters(in: .whitespaces))
            case .bytes: nil
            }
        }
        var string: String? {
            switch self {
            case .string(let s): s
            case .int(let v): String(v)
            case .double(let v): String(v)
            case .bytes: nil
            }
        }
        var bytes: [UInt8]? { if case .bytes(let b) = self { return b }; return nil }
    }

    /// One field occurrence. `groups` holds the repeating groups of subfields
    /// (a single group for non-repeating fields).
    struct Field: Sendable {
        var tag: String
        var groups: [[String: Value]]
        var first: [String: Value] { groups.first ?? [:] }
    }

    struct Record: Sendable {
        var fields: [Field]
        func field(_ tag: String) -> Field? { fields.first { $0.tag == tag } }
        func all(_ tag: String) -> [Field] { fields.filter { $0.tag == tag } }
    }

    enum FormatKind: Sendable { case ascii(width: Int?), int(width: Int?), real(width: Int?), bits(width: Int), binary(bytes: Int, signed: Bool) }

    struct FieldDefinition: Sendable {
        var labels: [String]
        var repeating: Bool
        var formats: [FormatKind]
    }

    static let unitTerminator: UInt8 = 0x1F
    static let fieldTerminator: UInt8 = 0x1E

    struct Reader {
        let data: [UInt8]
        var definitions: [String: FieldDefinition] = [:]
        var offset = 0

        init(data: Data) throws {
            self.data = [UInt8](data)
            try readDDR()
        }

        private func ascii(_ start: Int, _ len: Int) -> String {
            guard start >= 0, start + len <= data.count else { return "" }
            return String(decoding: data[start..<(start + len)], as: UTF8.self)
        }
        private func asciiInt(_ start: Int, _ len: Int) -> Int? {
            Int(ascii(start, len).trimmingCharacters(in: .whitespaces))
        }

        private struct Leader {
            var recordLength: Int
            var baseAddress: Int
            var sizeLength: Int
            var sizePos: Int
            var sizeTag: Int
        }

        private func leader(at o: Int) throws -> Leader {
            guard o + 24 <= data.count else { throw ParseError.truncated }
            guard let len = asciiInt(o, 5), let base = asciiInt(o + 12, 5),
                  let sl = asciiInt(o + 20, 1), let sp = asciiInt(o + 21, 1), let st = asciiInt(o + 23, 1)
            else { throw ParseError.badLeader }
            return Leader(recordLength: len, baseAddress: base, sizeLength: sl, sizePos: sp, sizeTag: st)
        }

        /// Returns (tag, absolute start, length) for each directory entry.
        private func directory(_ l: Leader, at o: Int) -> [(String, Int, Int)] {
            var entries: [(String, Int, Int)] = []
            var p = o + 24
            let entrySize = l.sizeTag + l.sizeLength + l.sizePos
            while p < o + l.baseAddress - 1, data[p] != fieldTerminator {
                let tag = ascii(p, l.sizeTag)
                let len = asciiInt(p + l.sizeTag, l.sizeLength) ?? 0
                let pos = asciiInt(p + l.sizeTag + l.sizeLength, l.sizePos) ?? 0
                entries.append((tag, o + l.baseAddress + pos, len))
                p += entrySize
            }
            return entries
        }

        private mutating func readDDR() throws {
            let l = try leader(at: 0)
            for (tag, start, len) in directory(l, at: 0) {
                guard start + len <= data.count else { throw ParseError.truncated }
                // Field controls (9 bytes for S-57), then name, UT, array descriptor, UT, format controls, FT.
                var parts: [[UInt8]] = []
                var cur: [UInt8] = []
                for b in data[(start + 9)..<(start + len)] {
                    if b == unitTerminator || b == fieldTerminator { parts.append(cur); cur = [] } else { cur.append(b) }
                }
                guard parts.count >= 3 else { continue }
                var desc = String(decoding: parts[1], as: UTF8.self)
                let fmt = String(decoding: parts[2], as: UTF8.self)
                var repeating = false
                if desc.hasPrefix("*") { repeating = true; desc.removeFirst() }
                let labels = desc.split(separator: "!").map { String($0).replacingOccurrences(of: "*", with: "") }
                definitions[tag] = FieldDefinition(labels: labels, repeating: repeating, formats: Self.parseFormats(fmt))
            }
            offset = l.recordLength
        }

        static func parseFormats(_ s: String) -> [FormatKind] {
            var body = s.trimmingCharacters(in: .whitespaces)
            if body.hasPrefix("(") && body.hasSuffix(")") { body = String(body.dropFirst().dropLast()) }
            var out: [FormatKind] = []
            for raw in splitTopLevel(body) {
                var item = raw.trimmingCharacters(in: .whitespaces)
                var count = 1
                let digits = item.prefix { $0.isNumber }
                if !digits.isEmpty { count = Int(digits) ?? 1; item.removeFirst(digits.count) }
                if item.hasPrefix("(") && item.hasSuffix(")") {
                    let inner = parseFormats(item)
                    for _ in 0..<count { out += inner }
                    continue
                }
                guard let kind = parseOne(item) else { continue }
                out += Array(repeating: kind, count: count)
            }
            return out
        }

        private static func splitTopLevel(_ s: String) -> [String] {
            var parts: [String] = [], cur = "", depth = 0
            for ch in s {
                if ch == "(" { depth += 1 } else if ch == ")" { depth -= 1 }
                if ch == "," && depth == 0 { parts.append(cur); cur = "" } else { cur.append(ch) }
            }
            if !cur.isEmpty { parts.append(cur) }
            return parts
        }

        private static func parseOne(_ item: String) -> FormatKind? {
            guard let c = item.first else { return nil }
            var width: Int? = nil
            if let o = item.firstIndex(of: "("), let e = item.firstIndex(of: ")") {
                width = Int(item[item.index(after: o)..<e])
            }
            switch c {
            case "A": return .ascii(width: width)
            case "I": return .int(width: width)
            case "R": return .real(width: width)
            case "B": return .bits(width: width ?? 0)
            case "b":
                let rest = Array(item.dropFirst())
                guard rest.count >= 2, let kind = rest[0].wholeNumberValue, let n = rest[1].wholeNumberValue else { return nil }
                return .binary(bytes: n, signed: kind == 2)
            default: return nil
            }
        }

        /// Next data record, or nil at end of file.
        mutating func next() throws -> Record? {
            guard offset + 24 <= data.count else { return nil }
            let o = offset
            let l = try leader(at: o)
            guard l.recordLength > 0 else { throw ParseError.badLeader }
            offset += l.recordLength
            var fields: [Field] = []
            for (tag, start, len) in directory(l, at: o) {
                guard start + len <= data.count else { throw ParseError.truncated }
                if tag == "0001" { continue }
                guard let def = definitions[tag] else { continue }
                fields.append(Field(tag: tag, groups: decode(def, start: start, end: start + len)))
            }
            return Record(fields: fields)
        }

        private func decode(_ def: FieldDefinition, start: Int, end: Int) -> [[String: Value]] {
            var groups: [[String: Value]] = []
            var p = start
            let stop = data[end - 1] == fieldTerminator ? end - 1 : end
            guard !def.formats.isEmpty else { return [] }
            repeat {
                var g: [String: Value] = [:]
                for (i, label) in def.labels.enumerated() {
                    let fmt = def.formats[min(i, def.formats.count - 1)]
                    guard p < stop || isFixedZero(fmt) else { break }
                    let (v, n) = read(fmt, at: p, limit: stop)
                    g[label] = v
                    p += n
                }
                groups.append(g)
            } while def.repeating && p < stop
            return groups
        }

        private func isFixedZero(_ f: FormatKind) -> Bool { false }

        private func read(_ f: FormatKind, at p: Int, limit: Int) -> (Value, Int) {
            func variable() -> (String, Int) {
                var e = p
                while e < limit, data[e] != unitTerminator { e += 1 }
                let s = String(decoding: data[p..<e], as: UTF8.self)
                return (s, e - p + (e < limit ? 1 : 0))
            }
            switch f {
            case .ascii(let w):
                if let w { return (.string(ascii(p, min(w, max(0, limit - p)))), w) }
                let (s, n) = variable(); return (.string(s), n)
            case .int(let w):
                if let w { return (.int(asciiInt(p, w) ?? 0), w) }
                let (s, n) = variable(); return (.int(Int(s.trimmingCharacters(in: .whitespaces)) ?? 0), n)
            case .real(let w):
                if let w { return (.double(Double(ascii(p, w).trimmingCharacters(in: .whitespaces)) ?? 0), w) }
                let (s, n) = variable(); return (.double(Double(s.trimmingCharacters(in: .whitespaces)) ?? 0), n)
            case .bits(let bits):
                let n = bits / 8
                let e = min(p + n, data.count)
                return (.bytes(Array(data[p..<e])), n)
            case .binary(let n, let signed):
                guard p + n <= data.count else { return (.int(0), n) }
                var u: UInt64 = 0
                for k in 0..<n { u |= UInt64(data[p + k]) << (8 * UInt64(k)) }
                if signed {
                    let shift = UInt64(64 - 8 * n)
                    let v = Int64(bitPattern: u << shift) >> Int64(shift)
                    return (.int(Int(v)), n)
                }
                return (.int(Int(u)), n)
            }
        }
    }
}
