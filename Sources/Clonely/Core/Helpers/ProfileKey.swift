import Foundation

public enum ProfileKey {
    private static let longestSocketPath = 103
    private static let longestSocketName = 16
    private static let shortestLimit = 8

    public static func allocate(for title: String, clones: [Clone], userHome home: String) -> String {
        let root = CloneData.profileRoot(home)
        return allocate(for: title, reserving: CloneTransfer.reservedProfileKeys(in: root, clones: clones),
                        longest: longestKey(userHome: home))
    }

    static func longestKey(userHome home: String) -> Int {
        let surroundings = CloneData.profileRoot(home).appending(path: "x/" + CodeEditor.userDataName).path.utf8.count - 1
        return max(shortestLimit, longestSocketPath - longestSocketName - 1 - surroundings)
    }

    private static func shorten(_ key: String, to length: Int) -> String {
        var short = key.prefix(length)
        while short.last == "-" { short.removeLast() }
        return String(short)
    }

    static func allocate(for title: String, reserving taken: Set<String>, longest limit: Int = .max) -> String {
        let latin = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
        let words = latin.lowercased().split { !$0.isASCII || !($0.isNumber || $0.isLetter) }
        let stem: String
        switch words.joined(separator: "-") {
        case "": stem = "clone"
        case "app": stem = "app-clone"
        case let key: stem = key
        }
        var candidate = shorten(stem, to: limit)
        var suffix = 1
        while taken.contains(candidate) {
            suffix += 1
            let ending = "-\(suffix)"
            candidate = shorten(stem, to: limit - ending.count) + ending
        }
        return candidate
    }
}
