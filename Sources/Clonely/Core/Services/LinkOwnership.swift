import Foundation

public struct LinkOwner: Equatable {
    public let handlerLocation: URL
    public let linkSchemes: [String]
    public let applicationID: String
    public let parentID: String?
    public var sourceFamily: String { parentID ?? applicationID }

    public init(applicationID id: String, handlerLocation location: URL, parentID parent: String?, linkSchemes links: [String]) {
        (handlerLocation, applicationID) = (location, id)
        (linkSchemes, parentID) = (links, parent)
    }

    public init?(plist fields: [String: Any], handlerLocation location: URL) {
        guard let identifier = fields["CFBundleIdentifier"] as? String else { return nil }
        self.init(applicationID: identifier, handlerLocation: location,
                  parentID: fields[ClonelyPlistKey.sourceID] as? String,
                  linkSchemes: SchemeRegistry.schemes(in: fields))
    }

    public init?(handlerLocation location: URL) {
        guard let fields = ClonePlist.bundleMetadata(of: location) else { return nil }
        self.init(plist: fields, handlerLocation: location)
    }

    func isSibling(of peer: Self) -> Bool {
        applicationID != peer.applicationID && sourceFamily == peer.sourceFamily
    }
}

public enum LinkOwnership {
    public static let invocationFlag = "--clonely-link-follower"

    public static func requestsWorkspaceAgent(_ command: [String]) -> Bool {
        command.dropFirst().contains(Self.invocationFlag)
    }

    public static func leaseFile(userHome home: String) -> URL {
        CloneData.profileRoot(home).appending(path: "link-follower.lock")
    }

    public static func leaseRecord(pid process: pid_t, version revision: String = LauncherRevision.current) -> String {
        [String(process), revision].joined(separator: " ") + "\n"
    }

    public static func supersededProcess(leaseRecord record: String, current expected: String = LauncherRevision.current) -> pid_t? {
        var tokens = record.split(whereSeparator: { $0.isWhitespace }).makeIterator()
        guard let revision = Int(expected), let owner = tokens.next().flatMap({ pid_t($0) }), owner >= 2 else { return nil }
        let active = tokens.next().map { Int($0) ?? 0 } ?? 1
        return revision > active ? owner : nil
    }

    public static func familySchemes(of focused: LinkOwner, handlers lookup: (String) -> [LinkOwner]) -> [String] {
        focused.linkSchemes.filter { lookup($0).contains(where: focused.isSibling) }
    }

    public static func pendingRegistrations(activated focused: LinkOwner, shared links: [String],
                                      currentDefault owner: (String) -> URL?) -> [String] {
        let desired = focused.handlerLocation.standardizedFileURL
        return links.filter { desired != owner($0)?.standardizedFileURL }
    }

    public static func restorationTargets(linkSchemes managed: [String], currentDefault lookup: (String) -> LinkOwner?,
                                processIsActive active: (String) -> Bool, originalURL resolve: (String) -> URL?) -> [String: URL] {
        managed.reduce(into: [:]) { changes, key in
            if let app = lookup(key), let parent = app.parentID, !active(app.applicationID) {
                changes[key] = resolve(parent)
            }
        }
    }
}
