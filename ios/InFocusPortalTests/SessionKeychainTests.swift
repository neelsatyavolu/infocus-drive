import WebKit
import XCTest
@testable import InFocusPortal

/// The Keychain copy that keeps people signed in when the web view's cookie store comes back empty.
@MainActor
final class SessionKeychainTests: XCTestCase {
    private let portal = URL(string: "https://portal.example.com")!
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() async throws {
        UserDefaults.standard.set(true, forKey: SessionKeychain.installedKey) // not a fresh install
        SessionKeychain.clear()
        await clearStore()
    }

    override func tearDown() async throws {
        SessionKeychain.clear()
        await clearStore()
    }

    private func sessionCookie(domain: String = ".portal.example.com", expires: Date? = nil, value: String = "t0k") -> HTTPCookie {
        HTTPCookie(properties: [
            .name: PortalCookies.sessionCookieName, .value: value, .domain: domain, .path: "/",
            .expires: expires ?? Date().addingTimeInterval(3600), .secure: "TRUE",
        ])!
    }

    private func clearStore() async {
        await PortalCookies.clear(portalHost: "portal.example.com")
    }

    // MARK: Saved ↔ cookie

    func testSavedRoundTripsTheCookie() throws {
        let original = sessionCookie(expires: now.addingTimeInterval(60))
        let saved = try XCTUnwrap(SessionKeychain.Saved(original))
        let cookie = try XCTUnwrap(saved.cookie(portal: portal, now: now))
        XCTAssertEqual(cookie.name, original.name)
        XCTAssertEqual(cookie.value, "t0k")
        XCTAssertEqual(cookie.domain, ".portal.example.com")
        XCTAssertEqual(cookie.path, "/")
        XCTAssertEqual(cookie.expiresDate, now.addingTimeInterval(60))
        XCTAssertTrue(cookie.isSecure)
        XCTAssertTrue(cookie.isHTTPOnly)
    }

    func testExpiredOrForeignCopiesAreNotRestored() throws {
        let expired = try XCTUnwrap(SessionKeychain.Saved(sessionCookie(expires: now.addingTimeInterval(-1))))
        XCTAssertNil(expired.cookie(portal: portal, now: now))
        let foreign = try XCTUnwrap(SessionKeychain.Saved(sessionCookie(domain: ".other.test", expires: now.addingTimeInterval(60))))
        XCTAssertNil(foreign.cookie(portal: portal, now: now))
    }

    func testCookiesWithoutAnExpiryAreNotSaved() {
        let sessionOnly = HTTPCookie(properties: [.name: "s", .value: "v", .domain: "portal.example.com", .path: "/"])!
        XCTAssertNil(SessionKeychain.Saved(sessionOnly))
    }

    // MARK: Keychain

    func testSaveLoadAndClear() throws {
        let cookie = sessionCookie()
        SessionKeychain.save(cookie)
        XCTAssertEqual(SessionKeychain.load(), SessionKeychain.Saved(cookie))
        SessionKeychain.save(sessionCookie(value: "newer"))
        XCTAssertEqual(SessionKeychain.load()?.value, "newer", "a renewed cookie replaces the copy")
        SessionKeychain.clear()
        XCTAssertNil(SessionKeychain.load())
    }

    func testFreshInstallForgetsAnEarlierInstallsCopy() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "SessionKeychainTests"))
        defaults.removePersistentDomain(forName: "SessionKeychainTests")
        SessionKeychain.save(sessionCookie())
        SessionKeychain.forgetPreviousInstall(defaults: defaults)
        XCTAssertNil(SessionKeychain.load())
        SessionKeychain.save(sessionCookie())
        SessionKeychain.forgetPreviousInstall(defaults: defaults)
        XCTAssertNotNil(SessionKeychain.load(), "only the first launch of an install clears it")
        defaults.removePersistentDomain(forName: "SessionKeychainTests")
    }

    // MARK: Launch

    func testLaunchPutsTheSessionBackWhenTheStoreLostIt() async {
        SessionKeychain.save(sessionCookie())
        await PortalCookies.restoreSaved(portal: portal)
        let value = await PortalCookies.session(portal)
        XCTAssertEqual(value, "t0k")
    }

    func testSeeingASessionInTheStoreSavesIt() async {
        await WKWebsiteDataStore.default().httpCookieStore.setCookie(sessionCookie(value: "from-web"))
        _ = await PortalCookies.session(portal)
        XCTAssertEqual(SessionKeychain.load()?.value, "from-web", "email-code sign-ins land here")
    }

    func testSignOutClearsTheCopy() async {
        SessionKeychain.save(sessionCookie())
        await PortalCookies.clear(portalHost: "portal.example.com")
        XCTAssertNil(SessionKeychain.load())
        await PortalCookies.restoreSaved(portal: portal)
        let value = await PortalCookies.session(portal)
        XCTAssertNil(value)
    }
}
