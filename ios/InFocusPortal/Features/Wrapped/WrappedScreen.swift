import SwiftUI

/// InFocus Wrapped, the Semester 1 recap: the Portal's `/wrapped` story, full screen over the tabs
/// like a meeting call (no navigation bar or tab bar). The page draws its own close button and goes
/// to another page when closed, which closes this screen.
enum Wrapped {
    /// 12:00 PM Pacific, Dec 15, 2026: the Portal's `WRAPPED_RELEASE_AT`.
    static let releaseAt = Date(timeIntervalSince1970: 1_797_364_800)
    /// Two weeks later, 12:00 PM Pacific on Dec 29: the Portal's `WRAPPED_CLOSES_AT`. The Home card
    /// stays up the whole time, watched or not, so it's always one tap to watch again.
    static let closesAt = Date(timeIntervalSince1970: 1_798_574_400)

    /// `/wrapped` on the Portal host.
    static func isWrappedURL(_ url: URL, portal: URL) -> Bool {
        url.host?.lowercased() == portal.host?.lowercased() && url.path == "/wrapped"
    }

    /// The Home card: everyone once it's out; before that only the super admin (the Portal
    /// shows anyone else a countdown anyway).
    static func showsCard(for user: PortalUser?, now: Date = .now) -> Bool {
        guard let user, !user.sampleOnly, now < closesAt else { return false }
        return now >= releaseAt || user.role == .superAdmin
    }
}

struct WrappedScreen: View {
    var onClose: () -> Void
    @StateObject private var story = WrappedController()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Brand.ink.ignoresSafeArea()
            PortalWebView(controller: story.web) // inside the safe area: the notch and home indicator stay clear
            if story.web.isLoading && !story.hasLoaded {
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let failure = story.web.failure {
                OfflineView(failure: failure) { story.web.retry(fallback: story.url) }
                    .background(Brand.background)
            }
            // The page's own close isn't there until it loads, or when it failed to.
            if story.web.failure != nil || !story.hasLoaded {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.lexend(17, .semibold))
                        .foregroundStyle(story.web.failure != nil ? Brand.foreground : .white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Close Wrapped")
                .padding(.trailing, 8)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: story.left) { _, left in if left { onClose() } }
    }
}

/// Owns Wrapped's web view and notices when the page leaves `/wrapped`.
@MainActor
final class WrappedController: ObservableObject {
    let web: PortalWebController
    let url: URL
    @Published private(set) var left = false
    @Published private(set) var hasLoaded = false

    private var observation: NSKeyValueObservation?
    private var loadingObservation: NSKeyValueObservation?

    init() {
        let portal = AppConfig.shared.portalURL ?? URL(string: "https://portal.invalid")!
        url = portal.appendingPathComponent("wrapped")
        web = PortalWebController(portal: portal, embedded: true)
        web.delegate = AppModel.shared
        web.webView.scrollView.refreshControl = nil // a pull must never restart the story
        web.webView.scrollView.bounces = false
        web.webView.isOpaque = false
        web.webView.backgroundColor = UIColor(Brand.ink)
        web.webView.scrollView.backgroundColor = UIColor(Brand.ink)
        // The page closes with a client-side navigation, so watch the URL, not navigation actions.
        observation = web.webView.observe(\.url, options: .new) { [weak self] webView, _ in
            MainActor.assumeIsolated {
                guard let self, let current = webView.url else { return }
                if Self.isLeaveURL(current, portal: portal) { self.left = true }
            }
        }
        loadingObservation = web.webView.observe(\.isLoading, options: .new) { [weak self] webView, _ in
            MainActor.assumeIsolated { if !webView.isLoading { self?.hasLoaded = true } }
        }
        web.load(url)
    }

    /// Any other Portal page (Close goes to `/dashboard`). A shared link (`/w/…`) and blank pages don't count.
    nonisolated static func isLeaveURL(_ url: URL, portal: URL) -> Bool {
        guard url.host?.lowercased() == portal.host?.lowercased() else { return false }
        return url.path != "/wrapped" && !url.path.hasPrefix("/w/") && !url.path.hasPrefix("/api/")
    }
}

/// Top of Home while Wrapped is out: an Ink plate with the green strip, one tap opens the story.
struct WrappedHomeCard: View {
    var open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Circle().fill(Color(hex: 0xEE3A2A)).frame(width: 7, height: 7)
                            Text("NEW · SEMESTER 1")
                                .font(.lexend(11, .medium))
                                .tracking(1.8)
                                .foregroundStyle(Color(hex: 0x2BB36E))
                        }
                        Text("Your InFocus Wrapped is here")
                            .font(.lexend(20, .semibold))
                            .foregroundStyle(Color(hex: 0xECEFEA))
                        Text("Rewatch it anytime until Dec 29.")
                            .font(.lexend(14))
                            .foregroundStyle(Color(hex: 0xDCE2DE))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(hex: 0xECEFEA))
                        .frame(width: 44, height: 44)
                        .background(Color(hex: 0x0B6E3E), in: RoundedRectangle(cornerRadius: 6))
                }
                .padding(16)
                Rectangle().fill(Color(hex: 0x0B6E3E)).frame(height: 4)
            }
            .background(Brand.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Your InFocus Wrapped is here. Watch it.")
    }
}
