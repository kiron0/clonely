import Foundation
import Security

struct SignedRights {
    let usesPasskeys, usesWorkSignIn: Bool
    let helpers: [String]

    init(_ app: URL) {
        let rights = Self.read(app) ?? [:]
        let domains = rights["com.apple.developer.associated-domains"] as? [String] ?? []
        let groups = rights["keychain-access-groups"] as? [String] ?? []
        usesPasskeys = domains.contains { $0.hasPrefix("webcredentials:") } || groups.contains { $0.hasSuffix(".webauthn") }
        usesWorkSignIn = groups.contains { $0.hasSuffix(".com.microsoft.workplacejoin") }
        helpers = ["Resources", "Helpers", "Library/LoginItems"]
            .flatMap { CloneStore.applications(in: app.appending(path: "Contents/\($0)")) }
            .filter { Self.read($0)?.keys.contains(where: Self.needsMaker) == true }
            .map { $0.deletingPathExtension().lastPathComponent }.sorted()
    }

    private static func needsMaker(_ right: String) -> Bool {
        ["com.apple.security.application-groups", "com.apple.application-identifier", "keychain-access-groups"].contains(right)
    }

    private static func read(_ app: URL) -> [String: Any]? {
        var code: SecStaticCode?
        var details: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details) == errSecSuccess else { return nil }
        return (details as? [CFString: Any])?[kSecCodeInfoEntitlementsDict] as? [String: Any]
    }
}
