import Foundation

public enum RefreshPrompt {
    public static let snoozeDuration: TimeInterval = 86_400

    public static func shouldOfferRefresh(savedRelease old: String?, installed new: String?, lastShown date: Date?, now: Date) -> Bool {
        if let date, date.addingTimeInterval(snoozeDuration) > now { return false }
        return LaunchPolicy.compareReleases(savedRelease: old, installed: new).requiresRefresh
    }

    public static func conciseLabel(_ label: String) -> String {
        let parts = label.components(separatedBy: " (")
        if parts.count == 2, parts[1] == parts[0] + ")" { return parts[0] }
        return label
    }

    public static func expectsKeychainPrompt(sourceID id: String) -> Bool {
        id == ClaudeCode.bundleID
    }

    public static func dialogCopy(cloneName clone: String, sourceTitle source: String, sourceID id: String,
                            savedRelease before: String, installed after: String) -> (title: String, message: String) {
        var paragraphs = [
            "\(source) is now \(conciseLabel(after)). \(clone) is still on \(conciseLabel(before)). Anything open in \(clone) closes when you relaunch to update. Save your work first."
        ]
        if expectsKeychainPrompt(sourceID: id) {
            paragraphs.append("If macOS asks for your Mac password afterwards, choose Always Allow. \(source) needs it to read its saved sign-in.")
        }
        return ("\(clone) has an update", paragraphs.joined(separator: "\n\n"))
    }
}
