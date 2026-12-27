import CryptoKit
import Foundation
import Security

struct BundleSeal {
    private static let listPath = "Contents/_CodeSignature/CodeResources"
    private typealias Entries = [String: Any]

    private let list: [String: Any]

    init?(original: URL) {
        guard let list = Self.read(original.appending(path: Self.listPath)),
              list["files"] is Entries, list["files2"] is Entries else { return nil }
        self.list = list
    }

    func nestedCode(excluding signed: [String]) -> [String] {
        let entries = list["files2"] as? Entries ?? [:]
        return entries.compactMap { path, value in
            (value as? Entries)?["cdhash"] != nil && !signed.contains(path) ? path : nil
        }.sorted()
    }

    func apply(to bundle: URL, launcher name: String, signed nested: [String], added resources: [String]) throws -> Bool {
        let contents = bundle.appending(path: "Contents")
        guard let stub = try SignedStub(info: contents.appending(path: "Info.plist"), launcher: contents.appending(path: "MacOS/\(name)"), name: name),
              let rules = list["rules"] as? NSDictionary, let rules2 = list["rules2"] as? NSDictionary,
              rules == stub.list["rules"] as? NSDictionary, rules2 == stub.list["rules2"] as? NSDictionary,
              var older = list["files"] as? Entries, var newer = list["files2"] as? Entries else { return false }
        newer["embedded.provisionprofile"] = nil
        for path in resources {
            let bytes = try Data(contentsOf: contents.appending(path: path), options: .mappedIfSafe)
            older[path] = Data(Insecure.SHA1.hash(data: bytes))
            newer[path] = ["hash2": Data(SHA256.hash(data: bytes))]
        }
        for path in nested {
            guard let entry = Self.entry(ofCodeAt: contents.appending(path: path)) else { return false }
            newer[path] = entry
        }
        let updated = list.merging(["files": older, "files2": newer]) { _, replacement in replacement }
        let bytes = try PropertyListSerialization.data(fromPropertyList: updated, format: .xml, options: 0)
        guard let program = CodeDirectoryPatch.replacingResourceSeal(in: stub.program, with: Data(SHA256.hash(data: bytes))) else { return false }
        let target = contents.appending(path: "MacOS/\(name)")
        try program.write(to: target, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
        try FileManager.default.createDirectory(at: contents.appending(path: "_CodeSignature"), withIntermediateDirectories: true)
        try bytes.write(to: bundle.appending(path: Self.listPath), options: .atomic)
        return true
    }

    private static func read(_ file: URL) -> [String: Any]? {
        guard let bytes = try? Data(contentsOf: file) else { return nil }
        return try? PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any]
    }

    private static func entry(ofCodeAt location: URL) -> Entries? {
        var code: SecStaticCode?
        var details: CFDictionary?
        var rule: SecRequirement?
        var text: CFString?
        guard SecStaticCodeCreateWithPath(location as CFURL, [], &code) == errSecSuccess, let code,
              SecCodeCopySigningInformation(code, [], &details) == errSecSuccess,
              let hash = (details as? [CFString: Any])?[kSecCodeInfoUnique] as? Data,
              SecCodeCopyDesignatedRequirement(code, [], &rule) == errSecSuccess, let rule,
              SecRequirementCopyString(rule, [], &text) == errSecSuccess, let text else { return nil }
        return ["cdhash": hash, "requirement": text as String]
    }

    private struct SignedStub {
        let program: Data
        let list: [String: Any]

        init?(info: URL, launcher: URL, name: String) throws {
            let files = FileManager.default
            let folder = files.temporaryDirectory.appending(path: "clonely-seal-" + UUID().uuidString)
            let contents = folder.appending(path: "Stub.app/Contents")
            defer { try? files.removeItem(at: folder) }
            try files.createDirectory(at: contents.appending(path: "MacOS"), withIntermediateDirectories: true)
            try files.copyItem(at: info, to: contents.appending(path: "Info.plist"))
            try files.copyItem(at: launcher, to: contents.appending(path: "MacOS/\(name)"))
            try LocalSignature.signLocally(contents.deletingLastPathComponent())
            guard let list = BundleSeal.read(contents.appending(path: "_CodeSignature/CodeResources")) else { return nil }
            self.list = list
            program = try Data(contentsOf: contents.appending(path: "MacOS/\(name)"))
        }
    }
}

enum CodeDirectoryPatch {
    private static let resourceSlot = 3

    static func replacingResourceSeal(in program: Data, with seal: Data) -> Data? {
        var bytes = [UInt8](program)
        guard seal.count == 32, let slices = slices(of: bytes), !slices.isEmpty else { return nil }
        for slice in slices {
            guard let signature = signatureOffset(in: bytes, slice: slice), let slot = resourceSealOffset(in: bytes, signature: signature),
                  slot + seal.count <= bytes.count else { return nil }
            bytes.replaceSubrange(slot..<(slot + seal.count), with: seal)
        }
        return Data(bytes)
    }

    private static func number(_ bytes: [UInt8], _ offset: Int, bigEndian: Bool) -> Int? {
        guard offset >= 0, offset + 4 <= bytes.count else { return nil }
        let value = bytes[offset..<(offset + 4)].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        return Int(bigEndian ? value : value.byteSwapped)
    }

    private static func slices(of bytes: [UInt8]) -> [Int]? {
        guard let magic = number(bytes, 0, bigEndian: true) else { return nil }
        guard magic == 0xCAFE_BABE else { return magic == 0xCFFA_EDFE ? [0] : nil }
        guard let count = number(bytes, 4, bigEndian: true), count < 16 else { return nil }
        let offsets = (0..<count).compactMap { number(bytes, 8 + $0 * 20 + 8, bigEndian: true) }
        return offsets.count == count && offsets.allSatisfy { number(bytes, $0, bigEndian: true) == 0xCFFA_EDFE } ? offsets : nil
    }

    private static func signatureOffset(in bytes: [UInt8], slice: Int) -> Int? {
        guard let count = number(bytes, slice + 16, bigEndian: false) else { return nil }
        var command = slice + 32
        for _ in 0..<count {
            guard let kind = number(bytes, command, bigEndian: false), let size = number(bytes, command + 4, bigEndian: false), size >= 8 else { return nil }
            if kind == 0x1D { return number(bytes, command + 8, bigEndian: false).map { slice + $0 } }
            command += size
        }
        return nil
    }

    private static func resourceSealOffset(in bytes: [UInt8], signature: Int) -> Int? {
        guard number(bytes, signature, bigEndian: true) == 0xFADE_0CC0, let count = number(bytes, signature + 8, bigEndian: true), count < 32 else { return nil }
        var directories: [Int] = []
        for index in 0..<count {
            guard let kind = number(bytes, signature + 12 + index * 8, bigEndian: true),
                  let offset = number(bytes, signature + 16 + index * 8, bigEndian: true) else { return nil }
            if kind == 0 || (0x1000..<0x1010).contains(kind) { directories.append(signature + offset) }
        }
        guard directories.count == 1, let start = directories.first, number(bytes, start, bigEndian: true) == 0xFADE_0C02,
              let flags = number(bytes, start + 12, bigEndian: true), flags & 0x2 != 0,
              let hashes = number(bytes, start + 16, bigEndian: true),
              let special = number(bytes, start + 24, bigEndian: true), special >= resourceSlot,
              start + 38 <= bytes.count, bytes[start + 36] == 32, bytes[start + 37] == 2 else { return nil }
        return start + hashes - resourceSlot * 32
    }
}
