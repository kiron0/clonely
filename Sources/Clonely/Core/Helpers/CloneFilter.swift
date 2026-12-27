import Foundation

public enum CloneFilter {
    public static func includesQuery(name label: String, sourcePath path: String, query search: String) -> Bool {
        let term = search.trimmingCharacters(in: .whitespaces)
        let source = URL(fileURLWithPath: path).lastPathComponent as NSString
        return term.isEmpty || [label, source.deletingPathExtension].contains { $0.localizedStandardContains(term) }
    }
}
