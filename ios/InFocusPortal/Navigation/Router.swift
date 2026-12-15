import SwiftUI
import Observation

/// The selected tab and each tab's navigation path. Push from anywhere:
///
///     @Environment(Router.self) private var router
///     router.push(.work(.group(rowId: id, stage: nil)))
///     router.openPortal("announcements/submitted", title: "Submitted")
@MainActor @Observable
final class Router {
    var selectedTab: AppTab = .home
    private(set) var paths: [AppTab: [Route]] = [:]
    /// Where `openPortal` resolves relative paths.
    var portal: URL?
    /// The App Review sample app (`SampleMode`): every native screen, but no Portal
    /// web pages (the account can't see the class's pages on the website).
    var sampleOnly = false
    /// Called when the sample app refuses a web page (AppModel shows a notice).
    var onRefused: (() -> Void)?
    /// The meeting call shown full screen over the tabs (`MeetingCallScreen`).
    var activeCall: MeetingCall?
    /// InFocus Wrapped shown full screen over the tabs (`WrappedScreen`).
    var showingWrapped = false

    /// Open Wrapped full screen. The sample app has none (it's a Portal web page).
    func openWrapped() {
        guard !sampleOnly else {
            onRefused?()
            return
        }
        showingWrapped = true
    }

    /// Join a meeting: the call covers the whole app. The sample app has no calls
    /// (the call is a Portal web page).
    func joinMeeting(_ id: String) {
        guard !sampleOnly else {
            onRefused?()
            return
        }
        activeCall = MeetingCall(id: id)
    }

    func allows(_ tab: AppTab) -> Bool { true }

    func allows(_ route: Route) -> Bool {
        guard sampleOnly, case .portal = route else { return true }
        return false
    }

    func path(_ tab: AppTab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    /// Tapping the selected tab again goes back to its root (iOS convention).
    func select(_ tab: AppTab) {
        if tab == selectedTab { paths[tab] = [] }
        selectedTab = tab
    }

    func push(_ route: Route, on tab: AppTab? = nil) {
        if case .meetings(.call(let id)) = route { return joinMeeting(id) }
        if case .portal(let page) = route, let portal, Wrapped.isWrappedURL(page.url, portal: portal) { return openWrapped() }
        guard allows(route) else {
            onRefused?()
            return
        }
        let tab = tab ?? selectedTab
        paths[tab, default: []].append(route)
    }

    /// A Portal page in the in-app web view, on the current tab.
    func openPortal(_ path: String, title: String? = nil) {
        guard let portal else { return }
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let url = URL(string: trimmed, relativeTo: portal)?.absoluteURL else { return }
        push(.portal(PortalPage(url: url, title: title)))
    }

    /// A deep link: switch tab, reset it to its root, then push the screen.
    func open(_ url: URL) {
        guard let portal else { return }
        let match = DeepLink.resolve(url, portal: portal)
        if case .meetings(.call(let id))? = match.route { return joinMeeting(id) } // `/meet/<id>`: straight into the call
        if Wrapped.isWrappedURL(url, portal: portal) { return openWrapped() } // `/wrapped` (the launch push): full screen
        let tab = match.tab ?? selectedTab
        guard allows(tab), match.route.map(allows) ?? true else { // a web page in the sample app: Home
            selectedTab = .home
            paths[.home] = []
            onRefused?()
            return
        }
        selectedTab = tab
        paths[tab] = match.route.map { [$0] } ?? []
    }

    func reset() {
        activeCall = nil
        showingWrapped = false
        paths = [:]
        selectedTab = .home
        sampleOnly = false
    }
}
