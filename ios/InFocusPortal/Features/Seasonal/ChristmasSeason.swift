import Foundation

/// The Christmas season (Nov 29 – Dec 31 while the Portal lists it; src/lib/christmas.ts): holly
/// and scarlet colors, the Santa-hat logos, gentle snow and visitors on Home, and the class
/// leaderboard (`/christmas`, `api/christmas`).
///
/// What counts (`CHRISTMAS_KINDS`): presents, gingerbread men and cocoa one point each, a shooting
/// star five. Santa's sleigh and the snow don't count.
enum ChristmasKind: String, LeaderboardKind, SampleBoard {
    case gifts, gingerbread, cocoa, stars

    var label: String {
        switch self {
        case .gifts: "Presents"
        case .gingerbread: "Gingerbread"
        case .cocoa: "Cocoa"
        case .stars: "Shooting stars"
        }
    }

    var systemImage: String {
        switch self {
        case .gifts: "gift.fill"
        case .gingerbread: "figure.run"
        case .cocoa: "mug.fill"
        case .stars: "star.fill"
        }
    }

    var minAgeMs: Int64 { 250 }

    static let board = LeaderboardStyle(
        season: "Christmas",
        path: "api/christmas",
        blurb: "Catch falling presents, chase the gingerbread man, sip the cocoa and wish on a shooting star. Presents, gingerbread and cocoa count one; a shooting star counts five.",
        emptyMessage: "Catch a falling present or sip some cocoa on Home and you're first.",
        pointsLine: "presents, gingerbread men and cocoa one point each, shooting stars five",
        countsThrough: "December",
        revealLabel: "8:00 AM Sat, Dec 12"
    )

    /// Fictional people only.
    static var sampleBoard: SeasonBoard<ChristmasKind> {
        SeasonBoard(
            year: 2026,
            rows: [
                SeasonEntry(userId: "stub-sage", name: "Sage", counts: [.gifts: 34, .gingerbread: 6, .cocoa: 9, .stars: 2],
                            total: 59, rank: 1),
                SeasonEntry(userId: "stub-abby", name: "Abby", counts: [.gifts: 21, .gingerbread: 4, .cocoa: 5, .stars: 1],
                            total: 35, rank: 2),
                SeasonEntry(userId: "stub-otto", name: "Otto", counts: [.gifts: 12, .gingerbread: 2, .cocoa: 3, .stars: 0],
                            total: 17, rank: 3)
            ],
            disqualified: [],
            viewerId: "stub-abby",
            contest: LeaderboardContest(closesAt: Date(timeIntervalSince1970: 1_797_062_399), prizeDays: 1, result: nil,
                                        phaseName: "open"),
            hidden: false,
            viewerTotal: 35
        )
    }
}

typealias ChristmasAPI = LeaderboardAPI<ChristmasKind>
