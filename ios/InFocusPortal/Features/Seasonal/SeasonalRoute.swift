import SwiftUI

/// Seasonal screens: the Thanksgiving leaderboard (`/thanksgiving`) and the Christmas one (`/christmas`).
enum SeasonalRoute: Hashable {
    case leaderboard
    case christmasLeaderboard

    static func deepLink(_ path: [String], _ query: [URLQueryItem]) -> DeepLinkMatch? {
        switch path {
        case ["thanksgiving"]: DeepLinkMatch(tab: .more, route: .seasonal(.leaderboard))
        case ["christmas"]: DeepLinkMatch(tab: .more, route: .seasonal(.christmasLeaderboard))
        default: nil
        }
    }
}

struct SeasonalDestination: View {
    let route: SeasonalRoute

    var body: some View {
        switch route {
        case .leaderboard: LeaderboardScreen<HarvestKind>()
        case .christmasLeaderboard: LeaderboardScreen<ChristmasKind>()
        }
    }
}
