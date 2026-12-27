import Foundation
import Security

public struct BackupKeychain: Sendable {
    public enum KeychainError: Error, Equatable {
        case storageError(OSStatus)
    }

    private let service: String

    public init(service: String = "io.coreify.clonely.backup") { self.service = service }

    public static func label(for cloneName: String) -> String { "Clonely backup: \(cloneName)" }

    private func item(_ backup: UUID) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: backup.uuidString]
    }

    public func save(_ password: String, for backup: UUID, cloneName: String, fileName: String) throws {
        var attributes = item(backup)
        attributes[kSecValueData] = Data(password.utf8)
        attributes[kSecAttrLabel] = Self.label(for: cloneName)
        attributes[kSecAttrDescription] = "Clonely backup password"
        attributes[kSecAttrComment] = "Password of \(fileName)"
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError.storageError(status) }
    }

    public func hasPassword(for backup: UUID) -> Bool {
        var query = item(backup)
        query[kSecReturnAttributes] = true
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    public func password(for backup: UUID) -> String? {
        var query = item(backup)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return (result as? Data).flatMap { String(data: $0, encoding: .utf8) }
    }

    @discardableResult
    public func removePassword(for backup: UUID) -> Bool {
        SecItemDelete(item(backup) as CFDictionary) == errSecSuccess
    }
}
