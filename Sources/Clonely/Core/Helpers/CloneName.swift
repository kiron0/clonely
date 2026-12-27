import Foundation

public enum CloneName {
    public static let maximumBytes = 200

    public static func problem(with name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "Enter a name." }
        if trimmed.contains("/") || trimmed.contains(":") { return "A name can\u{2019}t use / or : in it." }
        if trimmed.hasPrefix(".") { return "A name can\u{2019}t start with a dot." }
        if trimmed.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) {
            return "A name can\u{2019}t use line breaks."
        }
        if trimmed.utf8.count > maximumBytes { return "That name is too long. Try a shorter one." }
        return nil
    }
}
