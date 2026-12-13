import Foundation

/// Reads the provisioning profile the signing app put inside Rocket, so Settings can show
/// the App ID, team, entitlements and the certificate's end date (rule 49, 60).
struct SigningProfile {
    var name: String
    var teamName: String
    var appID: String
    var expiration: Date?
    var entitlements: [String: String]

    var isWildcard: Bool { appID.hasSuffix(".*") || appID.hasSuffix("*") }
    var hasPush: Bool { entitlements["aps-environment"] != nil }

    /// Days until the certificate ends; warnings at 30, 7 and 1 day.
    func daysLeft(now: Date = Date()) -> Int? {
        expiration.map { Int(($0.timeIntervalSince(now) / 86400).rounded(.down)) }
    }

    static func load() -> SigningProfile? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return parse(data)
    }

    static func parse(_ data: Data) -> SigningProfile? {
        // The profile is a signed envelope with a plain XML plist inside.
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any] else { return nil }
        let ents = plist["Entitlements"] as? [String: Any] ?? [:]
        var flat: [String: String] = [:]
        for (k, v) in ents {
            if let s = v as? String { flat[k] = s }
            else if let b = v as? Bool { flat[k] = b ? "yes" : "no" }
            else if let a = v as? [Any] { flat[k] = a.map { "\($0)" }.joined(separator: ", ") }
            else { flat[k] = "set" }
        }
        let appID = (ents["application-identifier"] as? String) ?? ""
        let prefix = ((plist["ApplicationIdentifierPrefix"] as? [String])?.first).map { $0 + "." } ?? ""
        return SigningProfile(
            name: plist["Name"] as? String ?? "Unknown",
            teamName: plist["TeamName"] as? String ?? "Unknown",
            appID: appID.hasPrefix(prefix) ? String(appID.dropFirst(prefix.count)) : appID,
            expiration: plist["ExpirationDate"] as? Date,
            entitlements: flat)
    }
}
