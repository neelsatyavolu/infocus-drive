import XCTest
@testable import InFocusPortal

@MainActor
final class SeasonQuietTests: XCTestCase {
    func testQuietWhileAnyPlayerIsOnScreen() {
        let quiet = SeasonQuiet()
        XCTAssertFalse(quiet.isQuiet)
        quiet.enter()
        quiet.enter()
        quiet.leave()
        XCTAssertTrue(quiet.isQuiet, "a player pushed over another keeps the decor away")
        quiet.leave()
        XCTAssertFalse(quiet.isQuiet)
    }

    func testExtraLeaveNeverGoesNegative() {
        let quiet = SeasonQuiet()
        quiet.leave()
        quiet.enter()
        XCTAssertTrue(quiet.isQuiet)
    }
}
