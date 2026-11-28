import Foundation

/// A season leaderboard's Portal calls (`GET`/`POST` `LeaderboardStyle.path`). DEBUG stub sessions
/// read a fictional board and send nowhere; the App Review sample account never gets here (its row
/// is hidden and the screen says no).
struct LeaderboardAPI<Kind: LeaderboardKind & SampleBoard>: Sendable {
    var board: @Sendable () async throws -> SeasonBoard<Kind>
    var send: @Sendable (SeasonBatch<Kind>) async throws -> Void
    /// The same POST, answering the viewer's catches by kind afterwards (`counts`, every device).
    var sendCounting: @Sendable (SeasonBatch<Kind>) async throws -> [String: Int]? = { _ in nil }

    static func live(_ client: PortalClient) -> Self {
        Self(board: { try await client.get(Kind.board.path) },
             send: { batch in try await client.post(Kind.board.path, body: batch) },
             sendCounting: { batch in
                 let reply: SeasonSendReply = try await client.post(Kind.board.path, body: batch)
                 return reply.counts
             })
    }

    static func current(_ client: PortalClient) -> Self {
        SampleMode.isOn ? .stub : .live(client)
    }

    /// Fictional people only.
    static var stub: Self {
        Self(
            board: {
                try? await Task.sleep(nanoseconds: 250_000_000)
                return Kind.sampleBoard
            },
            send: { _ in }
        )
    }
}

/// `POST api/<season>`'s answer: the viewer's catches by kind, from every device.
struct SeasonSendReply: Decodable, Sendable {
    var counts: [String: Int]?
}

/// A fictional board for DEBUG stub sessions.
protocol SampleBoard: LeaderboardKind {
    static var sampleBoard: SeasonBoard<Self> { get }
}

typealias HarvestAPI = LeaderboardAPI<HarvestKind>

extension HarvestKind: SampleBoard {
    static var sampleBoard: HarvestBoard { .sample }
}

extension HarvestBoard {
    static var sample: HarvestBoard {
        HarvestBoard(
            year: 2026,
            rows: [
                HarvestEntry(userId: "stub-sage", name: "Sage",
                             counts: [.leaves: 61, .pies: 12, .wishbones: 1, .giantTurkeys: 2, .pardons: 4], total: 80, rank: 1),
                HarvestEntry(userId: "stub-abby", name: "Abby",
                             counts: [.leaves: 40, .pies: 9, .wishbones: 0, .giantTurkeys: 1, .pardons: 2], total: 52, rank: 2)
            ],
            disqualified: [
                HarvestEntry(userId: "stub-otto", name: "Otto",
                             counts: [.leaves: 900, .pies: 0, .wishbones: 0, .giantTurkeys: 0, .pardons: 0], total: 900, rank: nil)
            ],
            viewerId: "stub-abby",
            contest: Contest(closesAt: Date(timeIntervalSince1970: 1_793_951_999), prizeDays: 2, result: nil)
        )
    }
}
