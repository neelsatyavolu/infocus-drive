import Foundation

/// What can be caught (`HARVEST_KINDS`, src/lib/thanksgiving-board.ts), in the web board's order.
/// The Portal also counts golden leaves; their points are in each total.
enum HarvestKind: String, LeaderboardKind {
    case leaves, pies, wishbones, giantTurkeys, pardons

    /// The web's column labels (`HARVEST_LABELS`).
    var label: String {
        switch self {
        case .leaves: "Leaves"
        case .pies: "Pies"
        case .wishbones: "Wishbones"
        case .giantTurkeys: "Giant turkeys"
        case .pardons: "Pardons"
        }
    }

    var systemImage: String {
        switch self {
        case .leaves: "leaf.fill"
        case .pies: "chart.pie.fill"
        case .wishbones: "sparkles"
        case .giantTurkeys: "bird.fill"
        case .pardons: "medal.fill"
        }
    }

    var minAgeMs: Int64 {
        switch self {
        case .pardons: 700
        case .giantTurkeys: 0
        default: 250
        }
    }

    static let board = LeaderboardStyle(
        season: "Thanksgiving",
        path: "api/thanksgiving",
        blurb: "Catch leaves, eat pies, snap wishbones, spot the giant turkey and pardon the ones that strut by (five taps each). Every catch counts one.",
        emptyMessage: "Catch a falling leaf or eat a pie on Home and you're first.",
        pointsLine: "leaves, pies, wishbones, giant turkeys and pardons, one point each",
        countsThrough: "November",
        revealLabel: "8:00 AM Fri, Nov 6"
    )
}

/// A season's kinds that count on a class leaderboard.
protocol LeaderboardKind: SeasonKind {
    var label: String { get }
    var systemImage: String { get }
    static var board: LeaderboardStyle { get }
}

/// What differs between seasons' leaderboards: the words and the Portal route.
struct LeaderboardStyle: Sendable {
    /// "Thanksgiving".
    let season: String
    /// `GET`/`POST` route.
    let path: String
    let blurb: String
    let emptyMessage: String
    /// How the contest banner explains points.
    let pointsLine: String
    /// The month the board keeps counting through.
    let countsThrough: String
    /// When the winner is revealed (the Portal's `revealLabel`).
    let revealLabel: String
}

/// One person on the board. Ranked rows carry `rank`; disqualified rows don't. Each kind is a
/// field named as the Portal names it; kinds the app doesn't know are left out (their points are
/// still in `total`).
struct SeasonEntry<Kind: LeaderboardKind>: Decodable, Identifiable, Equatable, Sendable {
    let userId: String
    let name: String
    let counts: [Kind: Int]
    let total: Int
    var rank: Int?

    var id: String { userId }

    init(userId: String, name: String, counts: [Kind: Int], total: Int, rank: Int?) {
        self.userId = userId
        self.name = name
        self.counts = counts
        self.total = total
        self.rank = rank
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        userId = try container.decode(String.self, forKey: AnyKey("userId"))
        name = try container.decode(String.self, forKey: AnyKey("name"))
        total = try container.decode(Int.self, forKey: AnyKey("total"))
        rank = try container.decodeIfPresent(Int.self, forKey: AnyKey("rank"))
        var counts: [Kind: Int] = [:]
        for kind in Kind.allCases {
            counts[kind] = try container.decodeIfPresent(Int.self, forKey: AnyKey(kind.rawValue)) ?? 0
        }
        self.counts = counts
    }

    func count(_ kind: Kind) -> Int { counts[kind] ?? 0 }

    private struct AnyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ string: String) { stringValue = string }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

/// The leaderboard contest (`contest` in the GET answer): when it closes, the prize, where it stands
/// and, after the reveal, who won.
struct LeaderboardContest: Decodable, Equatable, Sendable {
    /// open: the board is public. blind: the last hour, people see only their own points.
    /// closed: locked in, waiting for the reveal. revealed: the winner is out.
    enum Phase: String, Sendable { case open, blind, closed, revealed }

    /// Where a winner's prize went (`PrizeStatus`): `own-group`, `gifted` (`to` a group), `choosing`,
    /// `no-group`.
    struct Prize: Decodable, Equatable, Sendable {
        let kind: String
        var to: String?
    }

    struct Winner: Decodable, Equatable, Sendable {
        let userId: String
        let name: String
        var prize: Prize?
    }

    struct ContestResult: Decodable, Equatable, Sendable {
        let winners: [Winner]
        let total: Int
        /// Older Portals: winners with no package group this cycle (an exec adds their days by hand).
        var ungranted: [String]?
    }

    let closesAt: Date
    let prizeDays: Int
    let result: ContestResult?
    /// The Portal's phase name (unknown names are ignored).
    var phaseName: String?

    var phase: Phase? { phaseName.flatMap(Phase.init(rawValue:)) }

    enum CodingKeys: String, CodingKey {
        case closesAt, prizeDays, result
        case phaseName = "phase"
    }
}

/// `GET api/thanksgiving` / `GET api/christmas` (app/api/thanksgiving/route.ts). While the board is
/// dark (`hidden`) the rows are empty and only `viewerTotal` is the viewer's. The exec review list is
/// left to the web.
struct SeasonBoard<Kind: LeaderboardKind>: Decodable, Equatable, Sendable {
    typealias Contest = LeaderboardContest

    let year: Int
    let rows: [SeasonEntry<Kind>]
    let disqualified: [SeasonEntry<Kind>]
    let viewerId: String?
    let contest: Contest?
    /// The standings are dark until the reveal.
    var hidden: Bool?
    /// The viewer's own points, ranked or not.
    var viewerTotal: Int?
    /// The viewer's own catches by kind, from every device (Christmas), even while the board is dark.
    var viewerCounts: [String: Int]?

    var isHidden: Bool { hidden == true }

    var isEmpty: Bool { rows.isEmpty && disqualified.isEmpty }

    /// The viewer was caught by the cheat checks (the web shows "You're disqualified for now").
    var viewerDisqualified: Bool {
        guard let viewerId else { return false }
        return disqualified.contains { $0.userId == viewerId }
    }

    func isViewer(_ entry: SeasonEntry<Kind>) -> Bool { entry.userId == viewerId }
}

typealias HarvestEntry = SeasonEntry<HarvestKind>
typealias HarvestBoard = SeasonBoard<HarvestKind>

/// The contest banner's words (components/thanksgiving/contest-banner.tsx), for a phone.
struct ContestBannerText: Equatable {
    let headline: String
    let detail: String

    init(contest: LeaderboardContest, viewerId: String?, now: Date = Date(), timeZone: TimeZone = .current,
         style: LeaderboardStyle = HarvestKind.board) {
        let closes = Self.closesLabel(contest.closesAt, timeZone: timeZone)
        let days = Self.days(contest.prizeDays)
        let freeDays = "\(contest.prizeDays) free extension \(contest.prizeDays == 1 ? "day" : "days")"
        if now <= contest.closesAt {
            headline = freeDays.uppercased()
            detail = "Whoever is #1 on the leaderboard at \(closes) wins \(days) for their whole package group. It's the total that counts: \(style.pointsLine)."
        } else if let result = contest.result, !result.winners.isEmpty {
            let mine = result.winners.first { $0.userId == viewerId }
            if let mine {
                headline = "YOU WON \(freeDays.uppercased())"
                detail = "You were #1 at \(closes) with \(result.total). \(Self.prizeNote(mine, ungranted: result.ungranted ?? []))"
            } else {
                headline = "\(Self.joinNames(result.winners.map(\.name)).uppercased()) WON"
                detail = "\(freeDays.prefix(1).uppercased())\(freeDays.dropFirst()) for their package group, #1 at \(closes) with \(result.total). The board keeps counting through \(style.countsThrough) for bragging rights."
            }
        } else if contest.phase == .closed {
            headline = "LOCKED IN"
            detail = "The contest closed at \(closes). The winner is revealed at \(style.revealLabel)."
        } else {
            headline = "THE CONTEST IS OVER"
            detail = "The board keeps counting through \(style.countsThrough) for bragging rights."
        }
    }

    private static func days(_ count: Int) -> String {
        "\(count) extension \(count == 1 ? "day" : "days")"
    }

    private static func prizeNote(_ winner: LeaderboardContest.Winner, ungranted: [String]) -> String {
        if ungranted.contains(winner.userId) || winner.prize?.kind == "no-group" {
            return "You're not on a package group this cycle, so an exec will add the days by hand."
        }
        switch winner.prize?.kind {
        case "choosing"?:
            return "Your group already turned in its Final Cut, so pick a group still working on the Portal's leaderboard page."
        case "gifted"?:
            return "You gave the days to \(winner.prize?.to ?? "another group")."
        default:
            return "The days are already on your group's package. Check Extension requests."
        }
    }

    /// "11:59 PM Thu, Nov 5" in the viewer's time zone (the web's `closesLabel`).
    static func closesLabel(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "h:mm a EEE, MMM d"
        return formatter.string(from: date)
    }

    /// Time left before the close ("2d 4h left", "3h 12m left", "8m left"), nil once it's closed.
    static func countdown(to closesAt: Date, now: Date = Date()) -> String? {
        let left = Int(closesAt.timeIntervalSince(now))
        guard left > 0 else { return nil }
        let days = left / 86_400, hours = left % 86_400 / 3_600, minutes = max(1, left % 3_600 / 60)
        if days > 0 { return "\(days)d \(hours)h left" }
        if hours > 0 { return "\(hours)h \(left % 3_600 / 60)m left" }
        return "\(minutes)m left"
    }

    static func joinNames(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }
}
