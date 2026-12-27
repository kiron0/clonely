import Foundation

public struct Shortcut: Codable, Equatable, Sendable {
    public struct Modifiers: OptionSet, Codable, Equatable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)
    }

    public let keyCode: Int
    public let modifiers: Modifiers
    public let key: String

    public init(keyCode: Int, modifiers: Modifiers, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key.uppercased()
    }

    public var label: String {
        let symbols: [(Modifiers, String)] = [(.control, "\u{2303}"), (.option, "\u{2325}"), (.shift, "\u{21E7}"), (.command, "\u{2318}")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + key
    }

    public var problem: String? {
        if modifiers.isDisjoint(with: [.control, .option, .command]) { return "Include \u{2318}, \u{2325} or \u{2303}." }
        if modifiers == .command || modifiers == [.command, .shift] {
            return "Other apps use \(label). Add \u{2325} or \u{2303} to it."
        }
        return nil
    }
}
