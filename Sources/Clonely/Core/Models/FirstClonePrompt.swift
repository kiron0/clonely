import Foundation

public enum FirstClonePrompt {
    public static func dialogCopy(cloneName clone: String, sourceTitle source: String, sourceID id: String,
                                  mentionsMenuBar: Bool) -> (title: String, message: String) {
        var paragraphs = ["Open it and sign in with your other account. \(source) keeps the account it has now."]
        if RefreshPrompt.expectsKeychainPrompt(sourceID: id) {
            paragraphs.append("If macOS asks for your Mac password, choose Always Allow. \(clone) needs it to keep its own sign-in.")
        }
        if mentionsMenuBar { paragraphs.append("Your clones are also in the menu bar, one click away.") }
        return ("\(clone) is ready", paragraphs.joined(separator: "\n\n"))
    }
}
