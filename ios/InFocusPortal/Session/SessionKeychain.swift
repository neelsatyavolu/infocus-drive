import Foundation
import Security

/// A Keychain copy of the Portal session cookie. The web view's cookie store
/// is the app's real session, but on some iPhones it comes back empty at
/// launch (cookies not yet loaded, or a natively set cookie that was never
/// written to disk), which showed the welcome screen to people who were still
/// signed in. Launch puts this copy back when the store has none.
enum SessionKeychain {
    /// What it takes to recreate the cookie.
    struct Saved: Codable, Equatable {
        let name: String
        let value: String
        let domain: String
        let path: String
        let expires: Date
        let secure: Bool

        init(name: String, value: String, domain: String, path: String, expires: Date, secure: Bool) {
            self.name = name
            self.value = value
            self.domain = domain
            self.path = path
            self.expires = expires
            self.secure = secure
        }

        /// nil for a cookie with no expiry date (nothing worth keeping past a relaunch).
        init?(_ cookie: HTTPCookie) {
            guard let expires = cookie.expiresDate, !cookie.value.isEmpty else { return nil }
            self.init(name: cookie.name, value: cookie.value, domain: cookie.domain,
                      path: cookie.path, expires: expires, secure: cookie.isSecure)
        }

        /// The cookie again, if it hasn't expired and belongs to `portal`.
        func cookie(portal: URL, now: Date = Date()) -> HTTPCookie? {
            guard expires > now, let host = portal.host,
                  PortalCookies.belongsToPortal(domain, portalHost: host) else { return nil }
            var properties: [HTTPCookiePropertyKey: Any] = [
                .name: name,
                .value: value,
                .domain: domain,
                .path: path,
                .expires: expires,
                .sameSitePolicy: HTTPCookieStringPolicy.sameSiteLax.rawValue,
                HTTPCookiePropertyKey("HttpOnly"): "TRUE",
            ]
            if secure { properties[.secure] = "TRUE" }
            return HTTPCookie(properties: properties)
        }
    }

    private static let service = "InFocusPortal.session"
    private static let account = "portal"
    /// Keychain items outlive deleting the app; this flag doesn't, so a fresh install starts signed out.
    static let installedKey = "sessionKeychain.installed"
    /// The last value written, so repeat saves of the same cookie skip the Keychain.
    private static var lastSaved: Saved?

    static func load() -> Saved? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: data)
    }

    static func save(_ cookie: HTTPCookie) {
        guard let saved = Saved(cookie), saved != lastSaved,
              let data = try? JSONEncoder().encode(saved) else { return }
        let update = [kSecValueData as String: data]
        var status = SecItemUpdate(baseQuery as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = baseQuery
            add[kSecValueData as String] = data
            // After first unlock: a notification can wake the app before the phone is unlocked again.
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(add as CFDictionary, nil)
        }
        if status == errSecSuccess { lastSaved = saved }
    }

    static func clear() {
        SecItemDelete(baseQuery as CFDictionary)
        lastSaved = nil
    }

    /// Once per install: drops a copy left behind by an earlier install of the app.
    static func forgetPreviousInstall(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: installedKey) else { return }
        clear()
        defaults.set(true, forKey: installedKey)
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
