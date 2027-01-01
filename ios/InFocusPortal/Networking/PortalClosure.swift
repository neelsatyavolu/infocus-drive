import Foundation

/// The Portal's "closed to students" notice, as the Portal words it (`HUB_CLOSED_NOTICE` in the
/// Portal's `src/lib/portal-closure.ts`). Any API call can answer 403 with it in `error.details`.
/// The words and the time all come from the Portal, so it can close, reword or reopen without
/// an app release.
struct PortalClosure: Decodable, Equatable, Sendable {
    let title: String
    let message: String
    /// When the app checks again by itself.
    let reopensAt: Date?
    /// "Thursday, January 7 at 9:00 AM", in the school's time zone.
    let reopensLabel: String?

    static let code = "PORTAL_CLOSED"

    private struct Envelope: Decodable {
        struct Body: Decodable { let details: Details }
        struct Details: Decodable { let code: String }
        let error: Body
    }

    private struct Notice: Decodable {
        struct Body: Decodable { let details: PortalClosure }
        let error: Body
    }

    /// The notice in an error answer, or nil when it's any other error.
    static func from(_ data: Data) -> PortalClosure? {
        let decoder = PortalJSON.decoder()
        guard (try? decoder.decode(Envelope.self, from: data))?.error.details.code == code else { return nil }
        return (try? decoder.decode(Notice.self, from: data))?.error.details
    }
}
