import SwiftUI

/// The signed-in app: one NavigationStack per tab, role-aware titles, badges.
struct MainTabView: View {
    @Environment(Router.self) private var router
    @Environment(SessionStore.self) private var session
    @State private var width: CGFloat = 0
    /// The keyboard is up: the tab bar steps aside.
    @State private var typing = false

    /// Content stays a readable column on iPad and in landscape (DESIGN.md §10: ~720–900pt).
    static let maxContentWidth: CGFloat = 900

    /// Nil on phones: lists keep their own margins there.
    static func readableInset(for width: CGFloat) -> CGFloat? {
        width > maxContentWidth ? (width - maxContentWidth) / 2 : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: Binding(get: { router.selectedTab }, set: { router.select($0) })) {
                ForEach(AppTab.visible(for: session.user)) { tab in
                    NavigationStack(path: router.path(tab)) {
                        root(for: tab)
                            .brandRootBar(barTitle(for: tab))
                            .modifier(SampleTagToolbar(isSample: session.user?.sampleOnly == true))
                            .seasonCounter(on: tab)
                            .navigationDestination(for: Route.self) { RouteDestination(route: $0).brandBar(pushed: true) }
                    }
                    .contentMargins(.horizontal, Self.readableInset(for: width), for: .scrollContent)
                    .toolbar(.hidden, for: .tabBar)
                    .tag(tab)
                }
            }
            if !typing { BrandTabBar() }
        }
        .background(Brand.background.ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        .tint(Brand.green)
        .fullScreenCover(item: Binding(get: { router.activeCall }, set: { router.activeCall = $0 })) { call in
            MeetingCallScreen(meetingId: call.id) { router.activeCall = nil }
        }
        .fullScreenCover(isPresented: Binding(get: { router.showingWrapped }, set: { router.showingWrapped = $0 })) {
            WrappedScreen { router.showingWrapped = false }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    /// Home greets you; the others say where you are.
    private func barTitle(for tab: AppTab) -> String {
        tab == .home ? "Hi, \(session.user?.displayName ?? "there")" : tab.title(for: session.user)
    }

    @ViewBuilder
    private func root(for tab: AppTab) -> some View {
        switch tab {
        case .home: HomeTab()
        case .work: WorkTab()
        case .calendar: CalendarTab()
        case .messages: MessagesTab()
        case .more: MoreTab()
        }
    }
}
