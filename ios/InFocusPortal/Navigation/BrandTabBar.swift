import SwiftUI

/// The tab bar, like the Portal's on phones: an opaque card-colored strip. The current tab is in
/// primary text with a filled icon, the rest are muted.
struct BrandTabBar: View {
    @Environment(Router.self) private var router
    @Environment(SessionStore.self) private var session
    @Environment(BadgeCenter.self) private var badges

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.visible(for: session.user)) { tab in item(tab) }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
        .background(Brand.card.ignoresSafeArea(edges: .bottom))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func item(_ tab: AppTab) -> some View {
        let current = router.selectedTab == tab
        let count = badges.count(tab)
        return Button { router.select(tab) } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.systemImage(for: session.user))
                    .symbolVariant(current ? .fill : .none)
                    .font(.system(size: 19))
                    .frame(height: 24)
                    .overlay(alignment: .topTrailing) {
                        if count > 0 { CountBadge(count: count).offset(x: 12, y: -4) }
                    }
                Text(tab.title(for: session.user))
                    .font(.custom("Lexend", fixedSize: 11).weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(current ? Brand.foreground : Brand.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: current)
        .accessibilityLabel(tab.title(for: session.user))
        .accessibilityValue(count > 0 ? "\(count) new" : "")
        .accessibilityAddTraits(current ? .isSelected : [])
        .accessibilityShowsLargeContentViewer()
    }
}

/// A small round count in the main button's color.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(.custom("Lexend", fixedSize: 11).weight(.semibold))
            .foregroundStyle(Brand.onPrimary)
            .padding(.horizontal, 5)
            .frame(minWidth: 18, minHeight: 18)
            .background(Brand.primary, in: Capsule())
    }
}
