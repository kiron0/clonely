import AppKit

public enum SchemeRegistry {
    public static func privateSchemes(_ input: [String]) -> [String] {
        input.filter { value in
            switch value.lowercased() {
            case "file", "mailto", "http", "https": return false
            default: return true
            }
        }
    }

    static func registrations(in info: [String: Any]) -> [[String: Any]] {
        if info["CFBundleIdentifier"] as? String == DiscordLauncher.bundleID { return [] }
        let groups = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        return groups.compactMap { group in
            guard let raw = group["CFBundleURLSchemes"] as? [String] else { return nil }
            let local = privateSchemes(raw)
            if local.isEmpty { return nil }
            return group.merging(["CFBundleURLSchemes": local]) { _, replacement in replacement }
        }
    }

    static func schemes(in info: [String: Any]) -> [String] {
        registrations(in: info).flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    }

    private static func testURL(_ scheme: String) -> URL? {
        var components = URLComponents()
        guard scheme.range(of: "^[a-zA-Z][a-zA-Z0-9+.\\-]*\\z", options: .regularExpression) != nil else { return nil }
        components.scheme = scheme
        components.host = "clonely.local"
        return components.url
    }

    public static func candidates(for scheme: String) -> [LinkOwner] {
        guard let url = testURL(scheme) else { return [] }
        return NSWorkspace.shared.urlsForApplications(toOpen: url).compactMap(LinkOwner.init(handlerLocation:))
    }

    public static func registeredApp(forScheme value: String) -> URL? {
        testURL(value).flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
    }

    public static func registerApp(sourceURL app: URL, forScheme value: String, completion finish: @escaping (Error?) -> Void) {
        NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: value, completion: finish)
    }
}
