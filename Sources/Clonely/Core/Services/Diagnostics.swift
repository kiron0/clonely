import Foundation

public enum Diagnostics {
    public static func report(releaseNumber: String, system: String, clones: [Clone],
                              running: Set<String>, damaged: Set<String>, problems: [String] = []) -> String {
        var lines = ["Clonely \(releaseNumber)", system, "Clones: \(clones.count), running: \(running.count)"]
        for (index, clone) in clones.enumerated() {
            var facts = ["\(clone.sourceTitle) \(clone.copiedRelease ?? "unknown version")",
                         "made with launcher \(clone.bootstrapRevision ?? "unknown")"]
            if running.contains(clone.profileKey) { facts.append("running") }
            if damaged.contains(clone.profileKey) { facts.append("needs repair") }
            lines.append("\(index + 1). \(facts.joined(separator: ", "))")
        }
        if !problems.isEmpty { lines.append("Recent problems: \(problems.joined(separator: ", "))") }
        return lines.joined(separator: "\n")
    }
}
