import Foundation
import os

public protocol PlainError: Error {
    var explanation: String { get }
}

public enum PlainLanguage {
    private static let log = Logger(subsystem: "io.coreify.clonely", category: "problems")

    public static let tryAgain = "Try again. If it keeps happening, restart your Mac."

    public static func explain(_ error: Error, otherwise fallback: String = tryAgain) -> String {
        record(error)
        if let plain = error as? PlainError { return plain.explanation }
        for cause in causes(of: error as NSError) {
            if let text = systemExplanation(cause) { return text }
        }
        return fallback
    }

    public static func record(_ error: Error) {
        let label = ProblemLabel.text(for: error)
        ProblemLabel.remember(label)
        log.error("\(label, privacy: .public) \(String(reflecting: error), privacy: .private)")
    }

    static func causes(of error: NSError) -> [NSError] {
        var chain: [NSError] = []
        var next: NSError? = error
        while let current = next, chain.count < 8 {
            chain.append(current)
            next = current.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return chain
    }

    private static func systemExplanation(_ error: NSError) -> String? {
        switch (error.domain, error.code) {
        case (NSCocoaErrorDomain, NSFileWriteOutOfSpaceError), (NSPOSIXErrorDomain, Int(ENOSPC)), (NSPOSIXErrorDomain, Int(EDQUOT)):
            return "Your Mac is out of storage space. Free up some space, then try again."
        case (NSCocoaErrorDomain, NSFileWriteNoPermissionError), (NSCocoaErrorDomain, NSFileReadNoPermissionError),
             (NSPOSIXErrorDomain, Int(EPERM)), (NSPOSIXErrorDomain, Int(EACCES)):
            return "macOS didn\u{2019}t allow it. Open System Settings \u{203A} Privacy & Security \u{203A} App Management, turn on Clonely, then try again."
        case (NSCocoaErrorDomain, NSFileWriteVolumeReadOnlyError), (NSPOSIXErrorDomain, Int(EROFS)):
            return "This disk can\u{2019}t be changed. Move the app to your Applications folder, then try again."
        case (NSCocoaErrorDomain, NSFileNoSuchFileError), (NSCocoaErrorDomain, NSFileReadNoSuchFileError), (NSPOSIXErrorDomain, Int(ENOENT)):
            return "Something Clonely needed was moved or deleted. Check that the original app is still installed, then try again."
        case (NSURLErrorDomain, _):
            return "Check your internet connection, then try again."
        default:
            return nil
        }
    }
}

public enum OriginalAppError: PlainError, Equatable {
    case missing(String)

    public var explanation: String {
        switch self {
        case .missing(let name): return "\(name) isn\u{2019}t on this Mac any more. Install it again, then try again."
        }
    }
}

public enum ClonelyInstallError: PlainError {
    case damaged

    public var explanation: String {
        "Clonely is missing one of its own files. Download it again and replace the one you have. Your clones stay as they are."
    }
}
