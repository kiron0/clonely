import Foundation

enum NumericParts {
    static func splitDigits(_ value: String) -> [Int]? {
        let words = value.components(separatedBy: ".")
        let digits = words.compactMap { part -> Int? in
            guard part.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(part)
        }
        return digits.count == words.count ? digits : nil
    }

    static func compare(_ a: [Int], _ b: [Int]) -> ComparisonResult {
        func significant(_ values: [Int]) -> ArraySlice<Int> {
            values.prefix((values.lastIndex(where: { $0 != 0 }) ?? -1) + 1)
        }
        let first = significant(a), second = significant(b)
        if first.elementsEqual(second) { return .orderedSame }
        return first.lexicographicallyPrecedes(second) ? .orderedAscending : .orderedDescending
    }
}

struct VersionFields {
    let release, build: [Int]?

    init(_ label: String) {
        var version = label.trimmingCharacters(in: .whitespaces)
        if version.last == ")", let boundary = version.lastIndex(of: "(") {
            let digits = version[boundary...].dropFirst().dropLast()
            build = digits.isEmpty ? [] : NumericParts.splitDigits(String(digits))
            version = version[..<boundary].trimmingCharacters(in: .whitespaces)
        } else {
            build = []
        }
        release = version.isEmpty ? [] : NumericParts.splitDigits(version)
    }
}

struct BundleVersion: Comparable {
    let short, build: [Int]

    init?(_ label: String) {
        let fields = VersionFields(label)
        guard let version = fields.release, let number = fields.build,
              version.count + number.count > 0 else { return nil }
        short = version
        build = number
    }

    static func < (a: Self, b: Self) -> Bool {
        let result = NumericParts.compare(a.short, b.short)
        return (result == .orderedSame ? NumericParts.compare(a.build, b.build) : result) == .orderedAscending
    }

    static func == (a: Self, b: Self) -> Bool { !(a < b || b < a) }
}
