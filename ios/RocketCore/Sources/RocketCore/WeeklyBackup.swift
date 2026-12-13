import Foundation

/// Weekly encrypted export of rocket-data, each project and the Canvas list to Files or iCloud Drive (Part 5B).
public struct BackupManifest: Codable, Equatable, Sendable {
    public var at: Date
    public var projects: [String]
    public var canvasCount: Int
    public var files: [String]
    public init(at: Date, projects: [String], canvasCount: Int, files: [String]) {
        self.at = at; self.projects = projects; self.canvasCount = canvasCount; self.files = files
    }
}

public enum WeeklyBackup {
    public static let interval: TimeInterval = 7 * 24 * 60 * 60
    public static let filePrefix = "rocket-backup-"
    public static let fileSuffix = ".tkb"

    public static func isDue(last: Date?, now: Date = Date()) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= interval
    }

    public static func filename(at: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: at)
        let y = c.year ?? 0, m = c.month ?? 0, d = c.day ?? 0
        return String(format: "%@%04d-%02d-%02d%@", filePrefix, y, m, d, fileSuffix)
    }

    /// Pack the listed files (paths + bytes) with a manifest. Encryption happens on the phone with CryptoKit.
    public static func pack(manifest: BackupManifest, files: [(name: String, data: Data)]) throws -> Data {
        var out: [String: String] = [
            "manifest": String(data: try JSONCoding.encoder.encode(manifest), encoding: .utf8) ?? "{}",
        ]
        for f in files {
            let safe = f.name.replacingOccurrences(of: "..", with: "_")
            out[safe] = f.data.base64EncodedString()
        }
        return try JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])
    }

    public static func unpack(_ data: Data) throws -> (manifest: BackupManifest, files: [String: Data]) {
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: String],
              let raw = o["manifest"], let mdata = raw.data(using: .utf8) else {
            throw FriendlyError("That backup file couldn't be read.")
        }
        let manifest = try JSONCoding.decoder.decode(BackupManifest.self, from: mdata)
        var files: [String: Data] = [:]
        for (k, v) in o where k != "manifest" {
            files[k] = Data(base64Encoded: v) ?? Data()
        }
        return (manifest, files)
    }
}
