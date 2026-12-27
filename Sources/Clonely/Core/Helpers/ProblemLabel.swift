import Foundation

public enum ProblemLabel {
    private static let limit = 5
    private static let lock = NSLock()
    private static var labels: [String] = []

    public static var recent: [String] { lock.withLock { labels } }

    static func remember(_ label: String) {
        lock.withLock { labels = (labels.filter { $0 != label } + [label]).suffix(limit) }
    }

    static func text(for error: Error) -> String {
        let chain = PlainLanguage.causes(of: error as NSError)
        let first = caseName(of: error) ?? chain.first.map(code) ?? "unknown"
        return ([first] + chain.dropFirst().map(code)).joined(separator: " < ")
    }

    private static func code(_ error: NSError) -> String { "\(error.domain) \(error.code)" }

    private static func caseName(of error: Error) -> String? {
        let mirror = Mirror(reflecting: error)
        guard mirror.displayStyle == .enum else { return nil }
        let type = String(describing: Swift.type(of: error))
        guard let payload = mirror.children.first else { return "\(type).\(error)" }
        let values = [payload.value] + Mirror(reflecting: payload.value).children.map(\.value)
        let numbers = values.compactMap { $0 as? any BinaryInteger }.map { " \($0)" }.joined()
        return "\(type).\(payload.label ?? "")\(numbers)"
    }
}
