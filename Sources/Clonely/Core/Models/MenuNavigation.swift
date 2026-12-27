import Foundation

public struct MenuNavigation {
    public enum Move { case next, previous, first, last }

    private let titles: [String?]

    public init(titles: [String?]) { self.titles = titles }

    public func index(from current: Int?, moving move: Move) -> Int? {
        let reachable = titles.indices.filter { titles[$0] != nil }
        switch move {
        case .first: return reachable.first
        case .last: return reachable.last
        case .next: return current.flatMap { start in reachable.first { $0 > start } } ?? reachable.first
        case .previous: return current.flatMap { start in reachable.last { $0 < start } } ?? reachable.last
        }
    }

    public func index(matching typed: String, from current: Int?) -> Int? {
        let options: String.CompareOptions = [.anchored, .caseInsensitive, .diacriticInsensitive]
        let matches = titles.indices.filter { titles[$0]?.range(of: typed, options: options) != nil }
        guard typed.count > 1 else { return current.flatMap { start in matches.first { $0 > start } } ?? matches.first }
        return current.flatMap { start in matches.first { $0 >= start } } ?? matches.first
    }
}
