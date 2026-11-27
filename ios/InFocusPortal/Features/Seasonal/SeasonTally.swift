import Foundation

/// What can be caught in a season, named as the Portal names it (`HARVEST_KINDS`, `CHRISTMAS_KINDS`,
/// Halloween's `pumpkins`/`candy`).
protocol SeasonKind: RawRepresentable, CaseIterable, Codable, Hashable, Sendable where RawValue == String {
    /// The least time on screen the Portal accepts for a tap (`CATCH_RULES.minAgeMs`), with a little room.
    var minAgeMs: Int64 { get }
}

/// One catch (`CatchInput`, src/lib/thanksgiving-guard.ts).
struct SeasonCatch<Kind: SeasonKind>: Encodable, Equatable, Sendable {
    let kind: Kind
    /// When it was caught (epoch ms, this device's clock).
    let at: Int64
    /// How long the visitor had been on screen (ms); nil for visitors nobody tapped (giant turkeys).
    let age: Int64?

    // `age` is required by the Portal's schema, so an untapped visitor sends `"age": null`.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(at, forKey: .at)
        try container.encode(age, forKey: .age)
    }

    enum CodingKeys: String, CodingKey { case kind, at, age }
}

/// `POST api/<season>`: a batch of catches, the device's clock when sent, never automation, and
/// once a year the counts this device kept before they could be synced (`carryOver`).
struct SeasonBatch<Kind: SeasonKind>: Encodable, Equatable, Sendable {
    let catches: [SeasonCatch<Kind>]
    let sentAt: Int64
    var automation = false
    var carryOver: [String: Int]?
}

/// Sends what this iPhone catches to the Portal, a few seconds' worth at a time, like the web's
/// components/thanksgiving/harvest-tally.ts. Each catch keeps the time it happened and how long its
/// visitor had been on screen, which the Portal's cheat checks read (src/lib/thanksgiving-guard.ts).
/// A batch that fails for a passing reason (offline, the Portal busy) goes back to the front of the
/// queue with the same times, so if the first send did land, the Portal drops the copy as a re-send
/// instead of counting it twice. Only one send runs at a time, so the timer and the app going to the
/// background never send the same batch twice.
@MainActor
final class SeasonTally<Kind: SeasonKind> {
    /// How long catches wait before going out together.
    nonisolated static var flushDelay: TimeInterval { 5 }
    /// After a failed send, the next try.
    nonisolated static var retryDelay: TimeInterval { 15 }
    /// Beyond this much unsent play (a long time offline), the oldest catches are dropped.
    nonisolated static var maxPending: Int { 1_000 }
    /// `MAX_CATCHES_PER_BATCH`.
    nonisolated static var maxBatch: Int { 200 }
    /// Taps closer together than this aren't counted: the Portal rejects clicks under 90 ms apart
    /// as a script's, and two fingers can land that close.
    nonisolated static var minGapMs: Int64 { 150 }

    private(set) var pending: [SeasonCatch<Kind>] = []
    /// Sent with the next batch, then never again (the Portal also takes it only once a year).
    var carryOver: [String: Int]?
    /// The carry-over reached the Portal.
    var onCarried: (() -> Void)?
    /// The Portal refused these catches for good (they won't be sent again).
    var onRefused: (([SeasonCatch<Kind>], Error) -> Void)?

    private var sending = false
    private var timer: Task<Void, Never>?
    private var lastTapAt: Int64?
    private let send: @Sendable (SeasonBatch<Kind>) async throws -> Void
    private let clock: () -> Date
    private let delay: TimeInterval

    init(send: @escaping @Sendable (SeasonBatch<Kind>) async throws -> Void,
         clock: @escaping () -> Date = Date.init, delay: TimeInterval = SeasonTally.flushDelay) {
        self.send = send
        self.clock = clock
        self.delay = delay
    }

    /// Counts a tapped catch whose visitor appeared at `bornAt`. Returns false (not counted) when
    /// the tap is too soon after the last one or the visitor too new, as the Portal would refuse it.
    @discardableResult
    func tap(_ kind: Kind, bornAt: Date) -> Bool {
        let at = Self.ms(clock())
        let age = at - Self.ms(bornAt)
        if let last = lastTapAt, at - last < Self.minGapMs { return false }
        guard age >= kind.minAgeMs else { return false }
        lastTapAt = at
        queue(SeasonCatch(kind: kind, at: at, age: age))
        return true
    }

    /// Counts a visitor that came on its own (no tap, so no reaction time).
    func arrived(_ kind: Kind) {
        queue(SeasonCatch(kind: kind, at: Self.ms(clock()), age: nil))
    }

    /// Sends everything waiting now (and the carry-over, if any). Returns once it's saved, or put
    /// back to try again.
    func flush() async {
        timer?.cancel()
        timer = nil
        guard !sending else { return }
        sending = true
        defer { sending = false }
        while !pending.isEmpty || carryOver != nil {
            let batch = Array(pending.prefix(Self.maxBatch))
            let carry = carryOver
            pending.removeFirst(batch.count)
            do {
                try await send(SeasonBatch(catches: batch, sentAt: Self.ms(clock()), carryOver: carry))
                if carry != nil {
                    carryOver = nil
                    onCarried?()
                }
            } catch {
                if Self.isRetryable(error) {
                    pending = Array((batch + pending).suffix(Self.maxPending))
                } else {
                    // A refused batch (the Portal said no) is dropped; anything queued meanwhile still goes.
                    // The carry-over waits for the next launch rather than riding along on every batch.
                    carryOver = nil
                    if !batch.isEmpty { onRefused?(batch, error) }
                }
                if !pending.isEmpty { schedule(after: Self.retryDelay) }
                return
            }
        }
    }

    private func queue(_ entry: SeasonCatch<Kind>) {
        pending = Array((pending + [entry]).suffix(Self.maxPending))
        if timer == nil, !sending { schedule(after: delay) }
    }

    private func schedule(after seconds: TimeInterval) {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            // Forget the timer first: flush() cancels a pending timer, and this one is about to send.
            self.timer = nil
            await self.flush()
        }
    }

    /// Worth sending again later: offline, the Portal down or busy, or too many sends at once.
    static func isRetryable(_ error: Error) -> Bool {
        guard let error = error as? PortalError else { return true }
        switch error {
        case .offline: return true
        case .server(let status, _): return status == 0 || status == 429 || status >= 500
        default: return false
        }
    }

    static func ms(_ date: Date) -> Int64 { Int64((date.timeIntervalSince1970 * 1000).rounded()) }
}
