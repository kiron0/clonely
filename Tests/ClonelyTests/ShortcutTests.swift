import XCTest
@testable import ClonelyKit

final class ShortcutTests: XCTestCase {
    func testLabelUsesMacOrder() {
        let shortcut = Shortcut(keyCode: 8, modifiers: [.command, .shift, .option, .control], key: "c")
        XCTAssertEqual(shortcut.label, "\u{2303}\u{2325}\u{21E7}\u{2318}C")
    }

    func testRejectsKeysWithoutAModifier() {
        XCTAssertNotNil(Shortcut(keyCode: 8, modifiers: [], key: "c").problem)
        XCTAssertNotNil(Shortcut(keyCode: 8, modifiers: .shift, key: "c").problem)
    }

    func testRejectsShortcutsAppsAlreadyUse() {
        XCTAssertNotNil(Shortcut(keyCode: 8, modifiers: .command, key: "c").problem)
        XCTAssertNotNil(Shortcut(keyCode: 8, modifiers: [.command, .shift], key: "c").problem)
        XCTAssertNil(Shortcut(keyCode: 8, modifiers: [.command, .option], key: "c").problem)
        XCTAssertNil(Shortcut(keyCode: 49, modifiers: .control, key: "Space").problem)
    }

    func testSurvivesSaving() throws {
        let shortcut = Shortcut(keyCode: 49, modifiers: [.control, .option], key: "Space")
        let data = try JSONEncoder().encode(shortcut)
        XCTAssertEqual(try JSONDecoder().decode(Shortcut.self, from: data), shortcut)
    }
}
