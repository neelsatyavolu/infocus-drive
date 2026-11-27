import Foundation
import Observation

/// The seasons the app knows how to dress for. Ids match the Portal's `GET api/public/seasons`.
enum SeasonID: String, CaseIterable, Codable, Sendable, Identifiable {
    case halloween, thanksgiving, christmas

    var id: String { rawValue }

    /// Where this device keeps "turn the season off" (Settings → Appearance).
    var themeOffKey: String {
        self == .thanksgiving ? HarvestSeasonStore.Keys.themeOff : "\(rawValue).themeOff"
    }
}

/// `GET api/public/seasons`: each season's window (inclusive `MM-DD`, read in the device's local
/// time) and which one wins when windows overlap. Unknown ids are ignored, so the Portal can add
/// seasons before the app knows them.
struct SeasonCatalog: Codable, Equatable, Sendable {
    struct Window: Codable, Equatable, Sendable {
        let id: String
        let start: String
        let end: String
    }

    let seasons: [Window]
    let priority: [String]

    init(seasons: [Window], priority: [String]) {
        self.seasons = seasons
        self.priority = priority
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        seasons = try container.decode([Window].self, forKey: .seasons)
        priority = try container.decodeIfPresent([String].self, forKey: .priority) ?? []
    }

    /// Whether the Portal lists `season` and `now` falls in its window.
    func isInWindow(_ season: SeasonID, at now: Date, calendar: Calendar = .current) -> Bool {
        guard let today = Self.monthDay(of: now, calendar: calendar) else { return false }
        return seasons.contains { window in
            guard window.id == season.rawValue, let start = Self.monthDay(window.start), let end = Self.monthDay(window.end) else {
                return false
            }
            // A window can wrap the new year (12-20 to 01-05).
            return start <= end ? (start...end).contains(today) : (today >= start || today <= end)
        }
    }

    /// The season that's on at `now`: the first in `priority` whose window is open, skipping any in
    /// `skipping` (turned off on this device, so the next one shows, like the web's).
    func winner(at now: Date, skipping: Set<SeasonID> = [], calendar: Calendar = .current) -> SeasonID? {
        let open = SeasonID.allCases.filter { !skipping.contains($0) && isInWindow($0, at: now, calendar: calendar) }
        let ranked = priority.compactMap(SeasonID.init(rawValue:)) + seasons.compactMap { SeasonID(rawValue: $0.id) }
        return ranked.first(where: open.contains)
    }

    /// `"11-29"` → 1129.
    static func monthDay(_ text: String) -> Int? {
        let parts = text.split(separator: "-")
        guard parts.count == 2, let month = Int(parts[0]), let day = Int(parts[1]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        return month * 100 + day
    }

    static func monthDay(of date: Date, calendar: Calendar) -> Int? {
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return nil }
        return month * 100 + day
    }
}

/// Which season the app wears. Only seasons the Portal lists (`GET api/public/seasons`) turn on:
/// the last good answer is kept in UserDefaults and used when the Portal can't be reached, and a
/// device that has never had an answer (a Portal without the route answers 404) has no season.
/// Fetched at launch and whenever the app becomes active; the season stores ask it at local
/// midnight too.
///
/// DEBUG: `-InFocusSeason christmas|thanksgiving|halloween|off` forces one season (or none) every
/// day; `-InFocusHarvest on|off` still works and means thanksgiving or off.
@MainActor @Observable
final class SeasonGate {
    static let shared = SeasonGate()

    enum Override: Equatable, Sendable {
        case season(SeasonID)
        case off
    }

    static let cacheKey = "seasons.catalog"

    private let defaults: UserDefaults
    private let calendar: Calendar
    let forced: Override?
    /// The Portal's last good answer, or nil if this device never had one.
    private(set) var catalog: SeasonCatalog?

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current, forced: Override? = SeasonGate.launchOverride) {
        self.defaults = defaults
        self.calendar = calendar
        self.forced = forced
        catalog = Self.cached(in: defaults)
    }

    /// The Portal lists `season` and `now` is in its window (Settings shows its switches).
    func isInWindow(_ season: SeasonID, at now: Date) -> Bool {
        switch forced {
        case .season(let id): id == season
        case .off: false
        case nil: catalog?.isInWindow(season, at: now, calendar: calendar) ?? false
        }
    }

    /// The season showing at `now`: the Portal's priority, minus seasons turned off on this device.
    func winner(at now: Date) -> SeasonID? {
        switch forced {
        case .season(let id): defaults.bool(forKey: id.themeOffKey) ? nil : id
        case .off: nil
        case nil: catalog?.winner(at: now, skipping: turnedOff, calendar: calendar)
        }
    }

    private var turnedOff: Set<SeasonID> {
        Set(SeasonID.allCases.filter { defaults.bool(forKey: $0.themeOffKey) })
    }

    // MARK: Portal

    /// Asks the Portal. A failure keeps what's cached.
    func load(_ fetch: () async throws -> SeasonCatalog) async {
        guard let fresh = try? await fetch() else { return }
        if let data = try? JSONEncoder().encode(fresh) { defaults.set(data, forKey: Self.cacheKey) }
        if fresh != catalog { catalog = fresh }
    }

    /// `GET api/public/seasons` (no sign-in needed). The App Review sample app keeps its cache.
    func load(client: PortalClient) async {
        guard !SampleMode.isOn else { return }
        await load { try await client.get("api/public/seasons") }
    }

    static func cached(in defaults: UserDefaults) -> SeasonCatalog? {
        defaults.data(forKey: cacheKey).flatMap { try? JSONDecoder().decode(SeasonCatalog.self, from: $0) }
    }

    // MARK: Launch override

    nonisolated static var launchOverride: Override? {
        #if DEBUG
        let defaults = UserDefaults.standard
        if let value = defaults.string(forKey: "InFocusSeason") {
            if value == "off" { return .off }
            return SeasonID(rawValue: value).map(Override.season)
        }
        switch defaults.string(forKey: "InFocusHarvest") {
        case "on"?: return .season(.thanksgiving)
        case "off"?: return .off
        default: return nil
        }
        #else
        return nil
        #endif
    }
}
