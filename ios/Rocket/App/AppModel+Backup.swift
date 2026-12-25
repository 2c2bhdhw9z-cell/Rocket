import Foundation
import CryptoKit
import RocketCore

extension AppModel {
    private static let lastBackupKey = "rocket.lastWeeklyBackup"

    var lastWeeklyBackup: Date? { UserDefaults.standard.object(forKey: Self.lastBackupKey) as? Date }

    var weeklyBackupDue: Bool { WeeklyBackup.isDue(last: lastWeeklyBackup) }

    /// Weekly encrypted export of rocket-data, projects and the Canvas list, to Files or iCloud Drive (Part 5B).
    func makeWeeklyBackup() async throws -> URL {
        guard let owner = storageOwner, let api else { throw FriendlyError("Sign in to GitHub first.") }
        var files: [(name: String, data: Data)] = []
        if let s = try? JSONCoding.encoder.encode(settings) { files.append(("settings.json", s)) }
        let slugs = projects.projects.map(\.slug)
        var canvasCount = 0
        for slug in slugs {
            if let f = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: "projects/\(slug)/canvas.json"),
               !f.content.isEmpty {
                files.append(("projects/\(slug)/canvas.json", f.content))
                if let c = try? JSONCoding.decoder.decode(Canvas.self, from: f.content) { canvasCount += c.items.count }
            }
            if let f = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: "projects/\(slug)/chats.json") {
                files.append(("projects/\(slug)/chats.json", f.content))
            }
            if let f = try? await api.getFile(owner: owner, repo: RocketDataRepo.name, path: "projects/\(slug)/roadmap.json") {
                files.append(("projects/\(slug)/roadmap.json", f.content))
            }
        }
        let manifest = BackupManifest(at: Date(), projects: slugs, canvasCount: canvasCount, files: files.map(\.name))
        let packed = try WeeklyBackup.pack(manifest: manifest, files: files)
        let key = backupKey()
        let sealed = try encryptBackup(packed, key: key)
        let name = WeeklyBackup.filename(at: Date())
        let dir = FileManager.default.url(forUbiquityContainerIdentifier: nil)?.appendingPathComponent("Documents")
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try sealed.write(to: url, options: Data.WritingOptions.atomic)
        UserDefaults.standard.set(Date(), forKey: Self.lastBackupKey)
        return url
    }

    private func backupKey() -> SymmetricKey { backupKey(account: "backup.weekly") }

    func backupKey(account: String) -> SymmetricKey {
        if let existing = Keychain.get(account: account), let data = Data(base64Encoded: existing) {
            return SymmetricKey(data: data)
        }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        Keychain.set(data.base64EncodedString(), account: account)
        return key
    }

    func encryptBackup(_ data: Data, key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.seal(data, using: key)
        guard let combined = box.combined else { throw FriendlyError("Couldn't encrypt the backup.") }
        return combined
    }
}
