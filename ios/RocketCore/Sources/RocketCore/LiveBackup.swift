import Foundation

/// A streamed, encrypted dump of an app's `_live` schema, stored as a time-limited
/// GitHub release asset and never committed (rule 18, 47).
public enum LiveBackup {
    public static func tag(appId: String) -> String { "live-backup-\(appId)" }

    public static func assetName(appId: String, at: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        var cal = calendar
        cal.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let c = cal.dateComponents([.year, .month, .day], from: at)
        return String(format: "live-%@-%04d-%02d-%02d.tlb", appId, c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Only letters, digits and underscore — used as SQL identifiers, never interpolated raw from the owner.
    public static func isIdentifier(_ name: String) -> Bool {
        let ok = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_"))
        return !name.isEmpty && name.unicodeScalars.allSatisfy { ok.contains($0) } && (name.first!.isLetter || name.first == "_")
    }

    public static func tablesSQL(schema: String) throws -> String {
        guard isIdentifier(schema) else { throw FriendlyError("That database name isn't safe to read.") }
        return "select tablename from pg_tables where schemaname = '\(schema)' order by 1;"
    }

    public static func dumpSQL(schema: String, table: String) throws -> String {
        guard isIdentifier(schema), isIdentifier(table) else { throw FriendlyError("That table name isn't safe to read.") }
        return "select * from \"\(schema)\".\"\(table)\";"
    }

    public static func parseTables(_ data: Data) -> [String] {
        var found: [String] = []
        if let arr = try? JSONSerialization.jsonObject(with: data) {
            found.append(contentsOf: names(in: arr))
        }
        return found.filter(isIdentifier)
    }

    /// Writes a JSON dump incrementally so a large `_live` is not held as one blob (rule 47).
    public static func writeDump(schema: String, at: Date, tables: [(name: String, rows: Data)], to handle: FileHandle) throws {
        let header = "{\"schema\":\(jsonString(schema)),\"at\":\(jsonString(ISO8601DateFormatter().string(from: at))),\"tables\":{"
        try handle.write(contentsOf: Data(header.utf8))
        for (i, t) in tables.enumerated() {
            if i > 0 { try handle.write(contentsOf: Data(",".utf8)) }
            try handle.write(contentsOf: Data("\(jsonString(t.name)):".utf8))
            if t.rows.isEmpty { try handle.write(contentsOf: Data("[]".utf8)) }
            else { try handle.write(contentsOf: t.rows) }
        }
        try handle.write(contentsOf: Data("}}".utf8))
    }

    private static func jsonString(_ s: String) -> String {
        var out = "\""
        for ch in s.unicodeScalars {
            switch ch {
            case "\\": out += "\\\\"
            case "\"": out += "\\\""
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default: out += String(ch)
            }
        }
        out += "\""
        return out
    }

    private static func names(in value: Any) -> [String] {
        if let s = value as? String { return [s] }
        if let arr = value as? [Any] {
            return arr.flatMap { names(in: $0) }
        }
        if let o = value as? [String: Any] {
            for key in ["tablename", "table_name", "name"] {
                if let s = o[key] as? String { return [s] }
            }
            return o.values.flatMap { names(in: $0) }
        }
        return []
    }
}
