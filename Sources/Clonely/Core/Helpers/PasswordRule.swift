import Foundation

public enum PasswordRule: CaseIterable, Identifiable, Sendable {
    case length, letter, numberOrSymbol

    public static let minimumLength = 8

    public var id: Self { self }

    public var title: String {
        switch self {
        case .length: return "At least \(Self.minimumLength) characters"
        case .letter: return "A letter"
        case .numberOrSymbol: return "A number or symbol"
        }
    }

    public func isMet(by password: String) -> Bool {
        switch self {
        case .length: return password.count >= Self.minimumLength
        case .letter: return password.contains(where: \.isLetter)
        case .numberOrSymbol: return password.contains { !$0.isLetter && !$0.isWhitespace }
        }
    }

    public static func accepts(_ password: String) -> Bool { allCases.allSatisfy { $0.isMet(by: password) } }
}
