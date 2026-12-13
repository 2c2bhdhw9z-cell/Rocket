import Foundation
import Security
import RocketCore

/// Keys live only in the phone's Keychain, readable after first unlock, never synced (rule 1).
enum Keychain {
    static let service = "rocket"

    enum Item: String, CaseIterable {
        case githubToken = "github.token"          // JSON GitHubToken
        case oneproviderKey = "oneprovider.key"
        case e2bKeysProjectKey = "e2b.keys"        // the "keys" project: only the phone holds it
        case e2bSandboxesProjectKey = "e2b.sandboxes" // the "sandboxes" project: given to the build computer as a locked E2B Secret
        case workerSecret = "worker.secret"
        case supabaseToken = "supabase.token"

        var title: String {
            switch self {
            case .githubToken: return "GitHub sign-in"
            case .oneproviderKey: return "OneProvider key"
            case .e2bKeysProjectKey: return "E2B key (keys project)"
            case .e2bSandboxesProjectKey: return "E2B key (sandboxes project)"
            case .workerSecret: return "Build computer connection secret"
            case .supabaseToken: return "Supabase access token"
            }
        }
    }

    /// Keychain first, plus a copy in the app's own container: a sideloaded install is re-signed each
    /// time, which can hide (or refuse) the Keychain, and the container survives the update.
    static let store = SecretStore(
        keychain: SystemKeychain(service: service),
        files: SecretFiles(directory: URL.applicationSupportDirectory.appending(path: "Secrets", directoryHint: .isDirectory)))

    static func set(_ value: String?, for item: Item) { set(value, account: item.rawValue) }

    /// Keys for extra AI connections ("ai.<id>"): the same lock, one entry each.
    static func set(_ value: String?, account: String) { _ = try? store.save(value, account: account) }

    /// Like set, but says why when it could be kept nowhere.
    static func save(_ value: String?, for item: Item) throws { try store.save(value, account: item.rawValue) }

    static func get(_ item: Item) -> String? { get(account: item.rawValue) }

    static func get(account: String) -> String? { store.read(account: account) }

    static func has(_ item: Item) -> Bool { get(item) != nil }

    static func wipeAll() { Item.allCases.forEach { set(nil, for: $0) } }
}

/// The real Keychain. No access group is set, so it uses whatever group this install was signed with.
struct SystemKeychain: KeychainBackend {
    let service: String

    private func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func read(account: String) -> (value: String?, status: Int32) {
        var q = base(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        guard status == errSecSuccess, let d = out as? Data else { return (nil, status) }
        return (String(data: d, encoding: .utf8), status)
    }

    func write(_ value: String, account: String) -> Int32 {
        let data = Data(value.utf8)
        SecItemDelete(base(account) as CFDictionary)
        var add = base(account)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        var status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            status = SecItemUpdate(base(account) as CFDictionary,
                                   [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly] as CFDictionary)
        }
        return status
    }

    func delete(account: String) { SecItemDelete(base(account) as CFDictionary) }
}
