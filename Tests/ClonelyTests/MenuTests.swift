import XCTest
@testable import ClonelyKit

final class MenuTests: XCTestCase {
    private let menu = MenuNavigation(titles: ["Open", "Quit", nil, "Show in Finder", nil, "Duplicate", "Delete"])

    func testArrowsSkipWhatCannotBeChosenAndWrapAround() {
        XCTAssertEqual(menu.index(from: nil, moving: .next), 0)
        XCTAssertEqual(menu.index(from: nil, moving: .previous), 6)
        XCTAssertEqual(menu.index(from: 1, moving: .next), 3)
        XCTAssertEqual(menu.index(from: 3, moving: .previous), 1)
        XCTAssertEqual(menu.index(from: 6, moving: .next), 0)
        XCTAssertEqual(menu.index(from: 0, moving: .previous), 6)
        XCTAssertEqual(menu.index(from: 3, moving: .first), 0)
        XCTAssertEqual(menu.index(from: 3, moving: .last), 6)
        XCTAssertNil(MenuNavigation(titles: [nil, nil]).index(from: nil, moving: .next))
    }

    func testTypingFindsAnItem() {
        XCTAssertEqual(menu.index(matching: "q", from: nil), 1)
        XCTAssertEqual(menu.index(matching: "d", from: nil), 5)
        XCTAssertEqual(menu.index(matching: "d", from: 5), 6)
        XCTAssertEqual(menu.index(matching: "d", from: 6), 5)
        XCTAssertEqual(menu.index(matching: "de", from: 5), 6)
        XCTAssertEqual(menu.index(matching: "del", from: 6), 6)
        XCTAssertNil(menu.index(matching: "x", from: 3))
        XCTAssertEqual(MenuNavigation(titles: ["Émile"]).index(matching: "e", from: nil), 0)
    }

    func testMenusStayOnTheScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: 200, height: 300)
        func place(_ placement: MenuPlacement) -> CGRect { placement.frame(for: size, on: screen) }
        XCTAssertEqual(place(.below(CGRect(x: 700, y: 600, width: 100, height: 36))), CGRect(x: 600, y: 294, width: 200, height: 300))
        XCTAssertEqual(place(.below(CGRect(x: 700, y: 100, width: 100, height: 36))).minY, 142)
        XCTAssertEqual(place(.below(CGRect(x: 10, y: 600, width: 40, height: 36))).minX, 0)
        XCTAssertEqual(place(.at(CGPoint(x: 100, y: 700))), CGRect(x: 100, y: 400, width: 200, height: 300))
        XCTAssertEqual(place(.at(CGPoint(x: 950, y: 50))), CGRect(x: 750, y: 50, width: 200, height: 300))
        XCTAssertEqual(place(.beside(CGRect(x: 100, y: 500, width: 200, height: 32))).minX, 302)
        XCTAssertEqual(place(.beside(CGRect(x: 750, y: 500, width: 200, height: 32))).maxX, 748)
        for corner in [CGPoint(x: 0, y: 0), CGPoint(x: 1000, y: 800), CGPoint(x: 0, y: 800), CGPoint(x: 1000, y: 0)] {
            XCTAssertTrue(screen.contains(place(.at(corner))))
        }
    }
}
