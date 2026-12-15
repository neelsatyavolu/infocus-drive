import XCTest
@testable import InFocusPortal

final class WrappedTests: XCTestCase {
    private let portal = URL(string: "https://portal.example.edu")!

    private func user(_ role: PlatformRole?) -> PortalUser {
        var user = PortalUser.sample
        user.role = role
        user.sampleOnly = false
        return user
    }

    func testMatchesOnlyWrappedOnThePortalHost() {
        XCTAssertTrue(Wrapped.isWrappedURL(URL(string: "https://portal.example.edu/wrapped")!, portal: portal))
        XCTAssertFalse(Wrapped.isWrappedURL(URL(string: "https://portal.example.edu/w/abc.def")!, portal: portal))
        XCTAssertFalse(Wrapped.isWrappedURL(URL(string: "https://other.example.edu/wrapped")!, portal: portal))
    }

    func testClosesWhenThePageLeavesWrapped() {
        XCTAssertTrue(WrappedController.isLeaveURL(URL(string: "https://portal.example.edu/dashboard")!, portal: portal))
        XCTAssertFalse(WrappedController.isLeaveURL(URL(string: "https://portal.example.edu/wrapped")!, portal: portal))
        XCTAssertFalse(WrappedController.isLeaveURL(URL(string: "https://portal.example.edu/w/abc.def")!, portal: portal))
        XCTAssertFalse(WrappedController.isLeaveURL(URL(string: "about:blank")!, portal: portal))
    }

    func testHomeCardOnlyForTheSuperAdminBeforeRelease() {
        let before = Wrapped.releaseAt.addingTimeInterval(-60)
        XCTAssertTrue(Wrapped.showsCard(for: user(.superAdmin), now: before))
        XCTAssertFalse(Wrapped.showsCard(for: user(.adviser), now: before))
        XCTAssertFalse(Wrapped.showsCard(for: user(nil), now: before))
        XCTAssertTrue(Wrapped.showsCard(for: user(nil), now: Wrapped.releaseAt))
        XCTAssertTrue(Wrapped.showsCard(for: user(.adviser), now: Wrapped.releaseAt))
        XCTAssertFalse(Wrapped.showsCard(for: user(nil), now: Wrapped.closesAt))
        XCTAssertFalse(Wrapped.showsCard(for: nil, now: Wrapped.releaseAt))
    }

    @MainActor
    func testAWrappedLinkOpensFullScreen() {
        let router = Router()
        router.portal = portal
        router.open(URL(string: "https://portal.example.edu/wrapped")!)
        XCTAssertTrue(router.showingWrapped)
        router.reset()
        XCTAssertFalse(router.showingWrapped)
    }
}
