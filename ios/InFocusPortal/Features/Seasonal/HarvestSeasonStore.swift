import Foundation
import Observation
import UIKit

/// This device's Thanksgiving state: whether it's the season today, the person's choices
/// (theme off, giant turkey off; Settings → Appearance), whether this year's welcome was seen,
/// and the leaves and pies caught here. Kept in UserDefaults. The season comes from the Portal
/// (`SeasonGate`: only when `GET api/public/seasons` lists it, and Christmas wins Nov 29–30).
/// Setting `isOn` also flips `SeasonPalette`, which the Brand colors read.
@MainActor @Observable
final class HarvestSeasonStore {
    static let shared = HarvestSeasonStore()

    private let defaults: UserDefaults
    private let clock: () -> Date
    private let calendar: Calendar
    private let forced: Bool?
    private let gate: SeasonGate

    /// The Portal lists Thanksgiving for today (or forced): Settings shows its switches.
    private(set) var isSeason = false
    /// The harvest theme is showing: in season, first in the Portal's order and not turned off here.
    private(set) var isOn = false

    var themeOff: Bool {
        didSet {
            defaults.set(themeOff, forKey: Keys.themeOff)
            refresh()
        }
    }

    var turkeyOff: Bool { didSet { defaults.set(turkeyOff, forKey: Keys.turkeyOff) } }

    private(set) var leaves: Int
    private(set) var pies: Int

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current,
         clock: @escaping () -> Date = Date.init, forced: Bool? = nil, gate: SeasonGate? = nil) {
        self.defaults = defaults
        self.calendar = calendar
        self.clock = clock
        self.forced = forced
        self.gate = gate ?? .shared
        themeOff = defaults.bool(forKey: Keys.themeOff)
        turkeyOff = defaults.bool(forKey: Keys.turkeyOff)
        leaves = defaults.integer(forKey: Keys.leaves)
        pies = defaults.integer(forKey: Keys.pies)
        refresh()
    }

    /// Re-reads the date and the Portal's seasons. Call when the app comes back, at local midnight,
    /// when the clock changes and when another season's switch changes.
    func refresh() {
        let now = clock()
        isSeason = forced ?? gate.isInWindow(.thanksgiving, at: now)
        let on = isSeason && !themeOff && (forced ?? (gate.winner(at: now) == .thanksgiving))
        if on != isOn { isOn = on }
        SeasonPalette.claim(.thanksgiving, on)
    }

    // MARK: Welcome

    var needsWelcome: Bool {
        isOn && HarvestSeason.needsWelcome(stored: defaults.string(forKey: Keys.welcomed), now: clock(), calendar: calendar)
    }

    func markWelcomed() {
        defaults.set(String(calendar.component(.year, from: clock())), forKey: Keys.welcomed)
    }

    // MARK: Counts on this device

    func countLeaf() -> Int {
        leaves += 1
        defaults.set(leaves, forKey: Keys.leaves)
        return leaves
    }

    func countPie() -> Int {
        pies += 1
        defaults.set(pies, forKey: Keys.pies)
        return pies
    }

    enum Keys {
        static let themeOff = "harvest.themeOff"
        static let turkeyOff = "harvest.turkeyOff"
        static let welcomed = "harvest.welcomedYear"
        static let leaves = "harvest.leaves"
        static let pies = "harvest.pies"
    }
}

/// UIKit pieces that resolved a Brand color before the palette changed pick up the new one.
@MainActor
enum HarvestRedraw {
    static func uikit() {
        for scene in UIApplication.shared.connectedScenes {
            guard let windows = (scene as? UIWindowScene)?.windows else { continue }
            for window in windows {
                // Re-sends tintColorDidChange down the tree, so dynamic tints resolve again.
                window.tintAdjustmentMode = .dimmed
                window.tintAdjustmentMode = .automatic
                window.setNeedsLayout()
            }
        }
    }
}

extension SeasonPalette {
    /// Puts `season`'s colors on, or takes them off if they're the ones showing.
    static func claim(_ season: SeasonID, _ on: Bool) {
        if on { set(season) } else if active == season { set(nil) }
    }
}
