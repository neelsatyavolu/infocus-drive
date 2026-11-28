import Foundation
import Observation

/// This device's state for Christmas or Halloween (Thanksgiving keeps `HarvestSeasonStore`): whether
/// the Portal lists the season today, the person's switches (Settings → Appearance), whether this
/// year's welcome was seen, what was caught here, and the counts that never reached the Portal
/// (sent once a year as `carryOver`). Kept in UserDefaults under `<season>.…`. Setting `isOn` also
/// flips `SeasonPalette`, which the Brand colors read.
@MainActor @Observable
final class SeasonStore {
    static let christmas = SeasonStore(season: .christmas)
    static let halloween = SeasonStore(season: .halloween)

    let season: SeasonID
    private let defaults: UserDefaults
    private let clock: () -> Date
    private let calendar: Calendar
    private let gate: SeasonGate

    /// The Portal lists the season for today (or it's forced): Settings shows its switches.
    private(set) var isSeason = false
    /// The theme is showing: in season, first in the Portal's order and not turned off here.
    private(set) var isOn = false

    var themeOff: Bool {
        didSet {
            defaults.set(themeOff, forKey: season.themeOffKey)
            refresh()
        }
    }

    /// Christmas: no falling snow on this device.
    var snowOff: Bool { didSet { defaults.set(snowOff, forKey: key("snowOff")) } }

    /// Christmas: no visitors (presents, gingerbread, cocoa, the sleigh) on this device; the lights
    /// and snow stay (the web's Visitors switch).
    var visitorsOff: Bool { didSet { defaults.set(visitorsOff, forKey: key("visitorsOff")) } }

    /// Caught on this device, ever, by the Portal's kind names.
    private(set) var counts: [String: Int]

    init(season: SeasonID, defaults: UserDefaults = .standard, calendar: Calendar = .current,
         clock: @escaping () -> Date = Date.init, gate: SeasonGate? = nil) {
        self.season = season
        self.defaults = defaults
        self.calendar = calendar
        self.clock = clock
        self.gate = gate ?? .shared
        themeOff = defaults.bool(forKey: season.themeOffKey)
        snowOff = defaults.bool(forKey: "\(season.rawValue).snowOff")
        visitorsOff = defaults.bool(forKey: "\(season.rawValue).visitorsOff")
        counts = defaults.dictionary(forKey: "\(season.rawValue).counts") as? [String: Int] ?? [:]
        refresh()
    }

    /// Re-reads the date and the Portal's seasons.
    func refresh() {
        let now = clock()
        isSeason = gate.isInWindow(season, at: now)
        let on = isSeason && !themeOff && gate.winner(at: now) == season
        if on != isOn { isOn = on }
        SeasonPalette.claim(season, on)
    }

    // MARK: Welcome

    var needsWelcome: Bool {
        isOn && defaults.string(forKey: key("welcomedYear")) != year
    }

    func markWelcomed() {
        defaults.set(year, forKey: key("welcomedYear"))
    }

    private var year: String { String(calendar.component(.year, from: clock())) }

    // MARK: Counts on this device

    func count(_ kind: String) -> Int { counts[kind] ?? 0 }

    /// Adds one and returns the new count shown (`shown`).
    @discardableResult
    func bump(_ kind: String) -> Int {
        counts[kind, default: 0] += 1
        defaults.set(counts, forKey: key("counts"))
        unsent[kind, default: 0] += 1
        return shown(kind)
    }

    // MARK: Counts from every device

    /// This year's catches by kind as the Portal last counted them (every device), or nil before it
    /// first answered.
    private(set) var synced: [String: Int]?
    /// Caught here since then and not counted by the Portal yet.
    private var unsent: [String: Int] = [:]

    /// What the counters show: the Portal's count plus what's still on its way, or this device's own
    /// count before the Portal has answered.
    func shown(_ kind: String) -> Int {
        guard let synced else { return count(kind) }
        return (synced[kind] ?? 0) + (unsent[kind] ?? 0)
    }

    /// The Portal's count arrived (`GET`'s `viewerCounts` or a send's `counts`). `sent` are the kinds
    /// of the batch it answered, now inside its count.
    func applySynced(_ counts: [String: Int], sent: [String] = []) {
        settle(sent)
        synced = counts
    }

    /// Catches the Portal refused for good: they'll never be in its count.
    func settle(_ kinds: [String]) {
        for kind in kinds { unsent[kind] = max(0, (unsent[kind] ?? 0) - 1) }
    }

    // MARK: Carry-over

    /// Catches the Portal refused because it had no route for them yet (404): kept for `carryOver`.
    func keepUnsynced(_ kinds: [String]) {
        var unsynced = self.unsynced
        for kind in kinds { unsynced[kind, default: 0] += 1 }
        defaults.set(unsynced, forKey: key("unsynced"))
    }

    var unsynced: [String: Int] { defaults.dictionary(forKey: key("unsynced")) as? [String: Int] ?? [:] }

    /// What to send as `carryOver`, by the web's names (`SeasonID.carryOverKey`), or nil when there's
    /// nothing or it already went this year.
    var carryOver: [String: Int]? {
        guard defaults.string(forKey: key("carriedYear")) != year else { return nil }
        var carry: [String: Int] = [:]
        for (kind, count) in unsynced where count > 0 {
            guard let name = season.carryOverKey(for: kind) else { continue }
            carry[name, default: 0] += count
        }
        return carry.isEmpty ? nil : carry
    }

    /// The carry-over reached the Portal.
    func carried() {
        defaults.set(year, forKey: key("carriedYear"))
        defaults.removeObject(forKey: key("unsynced"))
    }

    private func key(_ name: String) -> String { "\(season.rawValue).\(name)" }
}

/// Settings → Appearance → Holiday extras (the web's switch of the same name): off hides every
/// season's visitors, decorations over the screens, welcome and giant turkey on this device, but keeps
/// the season's colors. One switch for every holiday; it stays off for later seasons too.
@MainActor @Observable
final class HolidayExtras {
    static let shared = HolidayExtras()
    private let defaults: UserDefaults
    static let key = "seasons.extrasOff"

    var off: Bool { didSet { defaults.set(off, forKey: Self.key) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        off = defaults.bool(forKey: Self.key)
    }
}

extension SeasonID {
    /// The web's localStorage name for a kind's count in `carryOver` (Christmas `gifts`/`treats`,
    /// Halloween `smashed`/`candy`), or nil if the web never kept it.
    func carryOverKey(for kind: String) -> String? {
        switch (self, kind) {
        case (.christmas, "gifts"): "gifts"
        case (.christmas, "gingerbread"), (.christmas, "cocoa"): "treats"
        case (.halloween, "pumpkins"): "smashed"
        case (.halloween, "candy"): "candy"
        default: nil
        }
    }
}
