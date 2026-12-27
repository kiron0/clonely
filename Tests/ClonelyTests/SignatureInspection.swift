import Foundation
@testable import ClonelyKit

extension LocalSignature {
    static func signingStyle(_ file: URL) -> String? {
        guard let report = try? SystemTool("/usr/bin/codesign", arguments: ["-dv", file.path]),
              report.status == 0 else { return nil }
        return report.diagnostic.contains("Signature=adhoc") ? "adhoc" : "signed"
    }
}
