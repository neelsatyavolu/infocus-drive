import Foundation
import Observation

/// The Halloween season (Oct 15 – 31 while the Portal lists it; src/lib/halloween.ts): pumpkin and
/// witch-purple colors, the Halloween logos, a cobweb and visitors on Home. No leaderboard: the
/// pumpkins smashed and candy caught are kept on the Portal (`api/halloween`), so every device and
/// the web show the same totals.
enum HalloweenKind: String, SeasonKind {
    case pumpkins, candy

    var minAgeMs: Int64 { 250 }
}

/// `GET api/halloween`: the signed-in person's synced totals this year.
struct HalloweenTotals: Decodable, Equatable, Sendable {
    let year: Int
    let pumpkins: Int
    let candy: Int

    func count(_ kind: HalloweenKind) -> Int {
        switch kind {
        case .pumpkins: pumpkins
        case .candy: candy
        }
    }
}

/// Halloween's Portal calls. DEBUG stub sessions read fictional totals and send nowhere.
struct HalloweenAPI: Sendable {
    static let path = "api/halloween"

    var totals: @Sendable () async throws -> HalloweenTotals
    var send: @Sendable (SeasonBatch<HalloweenKind>) async throws -> Void

    static func live(_ client: PortalClient) -> HalloweenAPI {
        HalloweenAPI(totals: { try await client.get(path) },
                     send: { batch in try await client.post(path, body: batch) })
    }

    static func current(_ client: PortalClient) -> HalloweenAPI {
        SampleMode.isOn ? .stub : .live(client)
    }

    static let stub = HalloweenAPI(totals: { HalloweenTotals(year: 2026, pumpkins: 12, candy: 30) }, send: { _ in })
}

/// What outlives Home's layer: the tally, and the Portal's totals plus what's been caught since
/// they were read (Home's counter shows these; before the first read, this device's own counts).
@MainActor @Observable
final class HalloweenPlay {
    let tally: SeasonTally<HalloweenKind>
    private let api: HalloweenAPI
    private(set) var synced: HalloweenTotals?
    private var since: [HalloweenKind: Int] = [:]

    init(tally: SeasonTally<HalloweenKind>, api: HalloweenAPI) {
        self.tally = tally
        self.api = api
    }

    /// Sends what's waiting, then reads the Portal's totals (a failure keeps what's showing).
    func loadTotals() async {
        await tally.flush()
        guard let totals = try? await api.totals() else { return }
        synced = totals
        since = [:]
    }

    func caught(_ kind: HalloweenKind) {
        since[kind, default: 0] += 1
    }

    /// The count Home shows: synced plus since, or `local` before the Portal answered.
    func total(_ kind: HalloweenKind, local: Int) -> Int {
        guard let synced else { return local }
        return synced.count(kind) + (since[kind] ?? 0)
    }
}
