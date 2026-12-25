import Foundation
import Security

public protocol SecretStoring: Sendable {
    func save(secret: String, for account: String) throws
    func load(account: String) -> String?
    func delete(account: String)
}

public enum KeychainError: LocalizedError, Sendable {
    case encodingFailed
    case osStatus(OSStatus)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return "无法编码密钥数据"
        case .osStatus(let status):
            return "钥匙串操作失败 (OSStatus: \(status))"
        }
    }
}

/// Stores secrets in macOS Keychain, with a graceful fallback to an owner-only (0600)
/// file in Application Support when ad-hoc signed builds cannot access Keychain silently.
public final class KeychainStore: SecretStoring {
    private let service: String
    private let fallbackStore: FileSecretStore

    public init(service: String = "com.aiusagebar.credentials") {
        self.service = service
        self.fallbackStore = FileSecretStore()
    }

    public func save(secret: String, for account: String) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            delete(account: account)
            return
        }
        guard let data = trimmed.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            fallbackStore.delete(account: account)
            return
        }
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus == errSecSuccess {
                fallbackStore.delete(account: account)
                return
            }
        }

        // Graceful fallback for ad-hoc signed local builds
        try fallbackStore.save(secret: trimmed, for: account)
    }

    public func load(account: String) -> String? {
        if let local = fallbackStore.load(account: account) {
            return local
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (value?.isEmpty == false) ? value : nil
    }

    public func delete(account: String) {
        fallbackStore.delete(account: account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

public final class FileSecretStore: SecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
            self.fileURL = appSupport
                .appendingPathComponent("AIUsageBar", isDirectory: true)
                .appendingPathComponent("secrets.json")
        }
    }

    public func save(secret: String, for account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        var map = readMapUnlocked()
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            map.removeValue(forKey: account)
        } else {
            map[account] = trimmed
        }
        try writeMapUnlocked(map)
    }

    public func load(account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        let map = readMapUnlocked()
        guard let val = map[account], !val.isEmpty else { return nil }
        return val
    }

    public func delete(account: String) {
        lock.lock()
        defer { lock.unlock() }
        var map = readMapUnlocked()
        guard map.removeValue(forKey: account) != nil else { return }
        try? writeMapUnlocked(map)
    }

    private func readMapUnlocked() -> [String: String] {
        guard let data = try? Data(contentsOf: fileURL),
              let dict = try? JSONDecoder().decode([String: String].self, from: data) else {
            return [:]
        }
        return dict
    }

    private func writeMapUnlocked(_ map: [String: String]) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(map)
        try data.write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }
}

public final class InMemorySecretStore: SecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: String] = [:]

    public init(_ initial: [String: String] = [:]) {
        self.storage = initial
    }

    public func save(secret: String, for account: String) throws {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            storage.removeValue(forKey: account)
        } else {
            storage[account] = trimmed
        }
    }

    public func load(account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return storage[account]
    }

    public func delete(account: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: account)
    }
}
