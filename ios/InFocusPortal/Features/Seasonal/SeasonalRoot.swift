import SwiftUI
import UIKit

extension View {
    /// The seasons at the app's root (RootView): asks the Portal which seasons are on
    /// (`SeasonGate`), redraws everything in the season's colors when it starts, ends or is turned
    /// off, shows the yearly welcome and the visitors on Home, and sends the tallies when the app
    /// goes to the background.
    func seasons() -> some View { modifier(SeasonalRoot()) }
}

private struct SeasonalRoot: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @Environment(SessionStore.self) private var session
    @Environment(Router.self) private var router
    @Environment(\.portalClient) private var client
    @Environment(\.scenePhase) private var scenePhase
    @State private var gate = SeasonGate.shared
    @State private var harvest = HarvestSeasonStore.shared
    @State private var christmas = SeasonStore.christmas
    @State private var halloween = SeasonStore.halloween
    @State private var extras = HolidayExtras.shared
    @State private var quiet = SeasonQuiet.shared
    @State private var harvestPlay: HarvestPlay?
    @State private var christmasTally: SeasonTally<ChristmasKind>?
    @State private var halloweenPlay: HalloweenPlay?
    @State private var welcoming: SeasonID?
    /// The season whose welcome is (or was last) on screen.
    @State private var welcomed: SeasonID?
    /// The welcome stepped aside for the notifications offer; it comes back after.
    @State private var welcomeDeferred = false

    func body(content: Content) -> some View {
        content
            // Brand's colors read the season when they draw, so a new identity redraws them all.
            .id(active)
            .overlay {
                if showsVisitors { visitors }
            }
            .sheet(item: $welcoming, onDismiss: welcomeClosed) { season in
                welcome(season)
            }
            .task(id: welcomeReady) { await welcomeIfNeeded() }
            .task { await refreshAtMidnight() }
            .task { await loadSeasons() }
            .task(id: christmasCountsKey) { await loadChristmasCounts() }
            .onAppear { makePlays() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                refreshAll()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    refreshAll()
                    Task { await loadSeasons() }
                    Task { await loadChristmasCounts() }
                case .background: flushInBackground()
                default: break
                }
            }
            .onChange(of: active) { _, _ in HarvestRedraw.uikit() }
            .onChange(of: gate.catalog) { _, _ in refreshAll() }
            // Turning one season off can bring the next one in the Portal's order back (Nov 29–30).
            .onChange(of: harvest.themeOff) { _, _ in refreshAll() }
            .onChange(of: christmas.themeOff) { _, _ in refreshAll() }
            .onChange(of: halloween.themeOff) { _, _ in refreshAll() }
            .onChange(of: model.offeringNotifications) { _, offering in
                guard offering, welcoming != nil else { return }
                welcomeDeferred = true
                welcoming = nil
            }
    }

    /// The season showing now (at most one is on).
    private var active: SeasonID? {
        if harvest.isOn { return .thanksgiving }
        if christmas.isOn { return .christmas }
        if halloween.isOn { return .halloween }
        return nil
    }

    private var isClassMember: Bool {
        model.phase == .signedIn && session.user != nil && session.user?.sampleOnly == false
    }

    /// Every tab and screen (sheets and calls cover it), like the web's goodies on every page.
    private var showsVisitors: Bool {
        active != nil && isClassMember && scenePhase == .active && welcoming == nil && !model.offeringNotifications
            && router.activeCall == nil && !extras.off && !quiet.isQuiet
    }

    @ViewBuilder private var visitors: some View {
        switch active {
        case .thanksgiving?:
            if let harvestPlay { HarvestLayer(play: harvestPlay, season: harvest) }
        case .christmas?:
            if let christmasTally { ChristmasLayer(tally: christmasTally, season: christmas) }
        case .halloween?:
            if let halloweenPlay { HalloweenLayer(play: halloweenPlay, season: halloween) }
        case nil:
            EmptyView()
        }
    }

    private func refreshAll() {
        harvest.refresh()
        christmas.refresh()
        halloween.refresh()
    }

    private func loadSeasons() async {
        await gate.load(client: client)
        refreshAll()
    }

    /// Reloads the Christmas totals when the season comes on or someone else signs in.
    private var christmasCountsKey: String? {
        christmas.isOn && isClassMember ? session.user?.email : nil
    }

    /// The viewer's Christmas catches from every device (`GET api/christmas`'s `viewerCounts`), for
    /// the counter in the top bar and the "+1 · 12 presents" cheers.
    private func loadChristmasCounts() async {
        guard christmasCountsKey != nil, !SampleMode.isOn else { return }
        guard let board = try? await ChristmasAPI.current(client).board(), let counts = board.viewerCounts else { return }
        christmas.applySynced(counts)
    }

    private func makePlays() {
        let client = client
        if harvestPlay == nil {
            let tally = HarvestTally(send: { batch in try await HarvestAPI.current(client).send(batch) })
            #if DEBUG
            let firstGiant: TimeInterval? = UserDefaults.standard.bool(forKey: "InFocusHarvestGiant") ? 6 : nil
            #else
            let firstGiant: TimeInterval? = nil
            #endif
            harvestPlay = HarvestPlay(tally: tally, firstGiantIn: firstGiant)
        }
        if christmasTally == nil {
            let store = christmas
            let tally = SeasonTally<ChristmasKind>(send: { batch in
                let counts = try await ChristmasAPI.current(client).sendCounting(batch)
                if let counts { await store.applySynced(counts, sent: batch.catches.map(\.kind.rawValue)) }
            })
            christmas.connect(tally)
            christmasTally = tally
        }
        if halloweenPlay == nil {
            let tally = SeasonTally<HalloweenKind>(send: { batch in try await HalloweenAPI.current(client).send(batch) })
            halloween.connect(tally)
            halloweenPlay = HalloweenPlay(tally: tally, api: HalloweenAPI.current(client))
        }
    }

    // MARK: Welcome

    private var welcomeReady: Bool {
        active != nil && isClassMember && !model.offeringNotifications && !extras.off
    }

    private var needsWelcome: Bool {
        switch active {
        case .thanksgiving?: harvest.needsWelcome
        case .christmas?: christmas.needsWelcome
        case .halloween?: halloween.needsWelcome
        case nil: false
        }
    }

    private func welcomeIfNeeded() async {
        guard welcomeReady, needsWelcome else { return }
        // Give a fresh sign-in a moment to ask about notifications first.
        await harvestSleep(2.5)
        guard !Task.isCancelled, welcomeReady, needsWelcome else { return }
        welcomeDeferred = false
        welcomed = active
        welcoming = active
    }

    @ViewBuilder private func welcome(_ season: SeasonID) -> some View {
        switch season {
        case .thanksgiving:
            ThanksgivingWelcome(openLeaderboard: { openLeaderboard(.leaderboard) }, close: { welcoming = nil })
        case .christmas:
            ChristmasWelcome(openLeaderboard: { openLeaderboard(.christmasLeaderboard) }, close: { welcoming = nil })
        case .halloween:
            HalloweenWelcome(close: { welcoming = nil })
        }
    }

    private func welcomeClosed() {
        if welcomeDeferred { return }
        switch welcomed {
        case .thanksgiving?: harvest.markWelcomed()
        case .christmas?: christmas.markWelcomed()
        case .halloween?: halloween.markWelcomed()
        case nil: break
        }
    }

    private func openLeaderboard(_ route: SeasonalRoute) {
        welcoming = nil
        router.select(.more)
        router.push(.seasonal(route), on: .more)
    }

    // MARK: Clock

    private func refreshAtMidnight() async {
        while !Task.isCancelled {
            let midnight = HarvestSeason.nextMidnight(after: Date())
            await harvestSleep(midnight.timeIntervalSinceNow + 1)
            refreshAll()
        }
    }

    // MARK: Tallies

    private func flushInBackground() {
        let harvestTally = harvestPlay?.tally
        let christmasTally = christmasTally
        let halloweenTally = halloweenPlay?.tally
        let application = UIApplication.shared
        var taskId = UIBackgroundTaskIdentifier.invalid
        taskId = application.beginBackgroundTask(withName: "Season tally") {
            application.endBackgroundTask(taskId)
        }
        Task {
            await harvestTally?.flush()
            await christmasTally?.flush()
            await halloweenTally?.flush()
            application.endBackgroundTask(taskId)
        }
    }
}

extension SeasonStore {
    /// Hooks a tally to this store's carry-over: sent once a year, and catches the Portal had no
    /// route for (404, before it was deployed) kept for the next one.
    func connect<Kind: SeasonKind>(_ tally: SeasonTally<Kind>) {
        tally.carryOver = carryOver
        tally.onCarried = { [weak self] in self?.carried() }
        tally.onRefused = { [weak self] batch, error in
            self?.settle(batch.map(\.kind.rawValue))
            guard case PortalError.notFound = error else { return }
            self?.keepUnsynced(batch.map(\.kind.rawValue))
        }
    }
}
