import XCTest
@testable import InFocusPortal

private let pacific: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return calendar
}()

private func local(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    pacific.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// The Portal's answer from the contract (`GET api/public/seasons`), plus a season the app doesn't know.
private let seasonsJSON = """
{"data":{
  "seasons":[
    {"id":"halloween","start":"10-15","end":"10-31"},
    {"id":"thanksgiving","start":"11-01","end":"11-30"},
    {"id":"christmas","start":"11-29","end":"12-31"},
    {"id":"groundhog","start":"02-02","end":"02-02"}
  ],
  "priority":["christmas","thanksgiving","halloween"]
}}
"""

private func decodeCatalog(_ text: String = seasonsJSON) throws -> SeasonCatalog {
    try PortalJSON.decoder().decode(PortalJSON.DataEnvelope<SeasonCatalog>.self, from: Data(text.utf8)).data
}

private func stubClient() -> PortalClient {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubProtocol.self]
    return PortalClient(portal: URL(string: "https://portal.example.edu")!, session: URLSession(configuration: config), cookies: { [] })
}

final class SeasonCatalogTests: XCTestCase {
    func testDecodesAndIgnoresUnknownSeasons() throws {
        let catalog = try decodeCatalog()
        XCTAssertEqual(catalog.seasons.count, 4)
        XCTAssertEqual(catalog.priority, ["christmas", "thanksgiving", "halloween"])
        XCTAssertNil(catalog.winner(at: local(2027, 2, 2), calendar: pacific), "groundhog isn't a season this app knows")
    }

    func testHalloweenWindowEdges() throws {
        let catalog = try decodeCatalog()
        XCTAssertNil(catalog.winner(at: local(2027, 10, 14, 23, 59), calendar: pacific))
        XCTAssertEqual(catalog.winner(at: local(2027, 10, 15), calendar: pacific), .halloween)
        XCTAssertEqual(catalog.winner(at: local(2027, 10, 31, 23, 59), calendar: pacific), .halloween)
        XCTAssertEqual(catalog.winner(at: local(2027, 11, 1), calendar: pacific), .thanksgiving)
    }

    func testChristmasWinsTheEndOfNovember() throws {
        let catalog = try decodeCatalog()
        XCTAssertEqual(catalog.winner(at: local(2026, 11, 28, 23, 59), calendar: pacific), .thanksgiving)
        XCTAssertEqual(catalog.winner(at: local(2026, 11, 29), calendar: pacific), .christmas)
        XCTAssertEqual(catalog.winner(at: local(2026, 11, 30, 12), calendar: pacific), .christmas)
        XCTAssertTrue(catalog.isInWindow(.thanksgiving, at: local(2026, 11, 30, 12), calendar: pacific), "both are in window")
    }

    func testChristmasEndsAtNewYear() throws {
        let catalog = try decodeCatalog()
        XCTAssertEqual(catalog.winner(at: local(2026, 12, 31, 23, 59), calendar: pacific), .christmas)
        XCTAssertNil(catalog.winner(at: local(2027, 1, 1), calendar: pacific))
    }

    func testPriorityDecidesNotListOrder() throws {
        let reversed = try decodeCatalog(seasonsJSON.replacingOccurrences(of: #"["christmas","thanksgiving","halloween"]"#,
                                                                         with: #"["thanksgiving","christmas","halloween"]"#))
        XCTAssertEqual(reversed.winner(at: local(2026, 11, 29), calendar: pacific), .thanksgiving)
    }

    func testTurnedOffSeasonLetsTheNextOneIn() throws {
        let catalog = try decodeCatalog()
        XCTAssertEqual(catalog.winner(at: local(2026, 11, 30), skipping: [.christmas], calendar: pacific), .thanksgiving)
        XCTAssertNil(catalog.winner(at: local(2026, 12, 5), skipping: [.christmas], calendar: pacific))
    }

    func testWindowsThatWrapTheYear() {
        let catalog = SeasonCatalog(seasons: [.init(id: "christmas", start: "12-20", end: "01-05")], priority: [])
        XCTAssertEqual(catalog.winner(at: local(2026, 12, 25), calendar: pacific), .christmas)
        XCTAssertEqual(catalog.winner(at: local(2027, 1, 5), calendar: pacific), .christmas)
        XCTAssertNil(catalog.winner(at: local(2027, 1, 6), calendar: pacific))
    }

    func testLocalTimeNotUTC() throws {
        let catalog = try decodeCatalog()
        // 8 PM Pacific on Oct 14 is already Oct 15 in UTC.
        let evening = local(2027, 10, 14, 20)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertNil(catalog.winner(at: evening, calendar: pacific))
        XCTAssertEqual(catalog.winner(at: evening, calendar: utc), .halloween)
    }
}

@MainActor
final class SeasonGateTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "SeasonGateTests")!
        defaults.removePersistentDomain(forName: "SeasonGateTests")
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "SeasonGateTests")
        StubProtocol.handler = nil
        StubProtocol.lastRequest = nil
        SampleMode.set(false)
    }

    private func gate(_ forced: SeasonGate.Override? = nil) -> SeasonGate {
        SeasonGate(defaults: defaults, calendar: pacific, forced: forced)
    }

    func testNoAnswerEverMeansNoSeason() {
        let gate = gate()
        XCTAssertNil(gate.catalog)
        XCTAssertNil(gate.winner(at: local(2026, 12, 10)))
        XCTAssertFalse(gate.isInWindow(.christmas, at: local(2026, 12, 10)))
    }

    func testFetchesCachesAndKeepsTheCacheWhenThePortalFails() async throws {
        SampleMode.set(false)
        StubProtocol.handler = { _ in (200, Data(seasonsJSON.utf8)) }
        let first = gate()
        await first.load(client: stubClient())
        XCTAssertEqual(StubProtocol.lastRequest?.url?.path, "/api/public/seasons")
        XCTAssertEqual(first.winner(at: local(2026, 12, 10)), .christmas)

        // A later launch with the Portal down (or a Portal without the route) keeps the last answer.
        StubProtocol.handler = { _ in (404, Data(#"{"error":{"message":"Not found"}}"#.utf8)) }
        let second = gate()
        XCTAssertEqual(second.winner(at: local(2026, 12, 10)), .christmas, "read from the cache before any fetch")
        await second.load(client: stubClient())
        XCTAssertEqual(second.winner(at: local(2026, 11, 3)), .thanksgiving)
    }

    func testAPortalWithoutTheRouteNeverTurnsASeasonOn() async {
        StubProtocol.handler = { _ in (404, Data(#"{"error":{"message":"Not found"}}"#.utf8)) }
        let gate = gate()
        await gate.load(client: stubClient())
        XCTAssertNil(gate.catalog)
        XCTAssertNil(gate.winner(at: local(2026, 11, 26)))
    }

    func testOnlySeasonsThePortalListsTurnOn() async {
        let onlyHalloween = #"{"data":{"seasons":[{"id":"halloween","start":"10-15","end":"10-31"}],"priority":["halloween"]}}"#
        StubProtocol.handler = { _ in (200, Data(onlyHalloween.utf8)) }
        let gate = gate()
        await gate.load(client: stubClient())
        XCTAssertEqual(gate.winner(at: local(2026, 10, 20)), .halloween)
        XCTAssertNil(gate.winner(at: local(2026, 11, 26)), "Thanksgiving isn't listed")
    }

    func testTurnedOffOnThisDevice() async throws {
        defaults.set(try JSONEncoder().encode(decodeCatalog()), forKey: SeasonGate.cacheKey)
        defaults.set(true, forKey: SeasonID.christmas.themeOffKey)
        let gate = gate()
        XCTAssertEqual(gate.winner(at: local(2026, 11, 29)), .thanksgiving)
        XCTAssertTrue(gate.isInWindow(.christmas, at: local(2026, 11, 29)), "its switch still shows")
    }

    func testLaunchOverride() {
        XCTAssertEqual(gate(.season(.halloween)).winner(at: local(2026, 3, 1)), .halloween)
        XCTAssertTrue(gate(.season(.halloween)).isInWindow(.halloween, at: local(2026, 3, 1)))
        XCTAssertFalse(gate(.season(.halloween)).isInWindow(.christmas, at: local(2026, 3, 1)))
        XCTAssertNil(gate(.off).winner(at: local(2026, 12, 10)))
    }
}

@MainActor
final class SeasonStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var now = Date()

    override func setUp() {
        defaults = UserDefaults(suiteName: "SeasonStoreTests")!
        defaults.removePersistentDomain(forName: "SeasonStoreTests")
        if let catalog = try? decodeCatalog() {
            defaults.set(try? JSONEncoder().encode(catalog), forKey: SeasonGate.cacheKey)
        }
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: "SeasonStoreTests")
        // Put the app's palette back.
        HarvestSeasonStore.shared.refresh()
        SeasonStore.christmas.refresh()
        SeasonStore.halloween.refresh()
    }

    private func gate() -> SeasonGate { SeasonGate(defaults: defaults, calendar: pacific, forced: nil) }

    private func store(_ season: SeasonID, gate: SeasonGate) -> SeasonStore {
        SeasonStore(season: season, defaults: defaults, calendar: pacific, clock: { [unowned self] in now }, gate: gate)
    }

    func testChristmasTakesOverFromThanksgivingOnNovember29() {
        let gate = gate()
        now = local(2026, 11, 28, 12)
        let christmas = store(.christmas, gate: gate)
        let harvest = HarvestSeasonStore(defaults: defaults, calendar: pacific, clock: { [unowned self] in now }, gate: gate)
        XCTAssertTrue(harvest.isOn)
        XCTAssertFalse(christmas.isOn)

        now = local(2026, 11, 29)
        harvest.refresh()
        christmas.refresh()
        XCTAssertFalse(harvest.isOn)
        XCTAssertTrue(harvest.isSeason, "Thanksgiving's switches still show")
        XCTAssertTrue(christmas.isOn)
        XCTAssertEqual(SeasonPalette.active, .christmas)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(Brand.uiFill.resolvedColor(with: dark), UIColor(hex: 0x0A6B3C))
        XCTAssertEqual(Brand.uiGreen.resolvedColor(with: dark), UIColor(hex: 0x23A05C))
        XCTAssertEqual(HarvestArt.wordmark, "WordmarkChristmas")

        // Turning Christmas off here brings Thanksgiving back for its last two days.
        christmas.themeOff = true
        harvest.refresh()
        XCTAssertFalse(christmas.isOn)
        XCTAssertTrue(harvest.isOn)
        XCTAssertEqual(SeasonPalette.active, .thanksgiving)
    }

    func testHalloweenPaletteAndWelcomeOnceAYear() {
        now = local(2027, 10, 20)
        let halloween = store(.halloween, gate: gate())
        XCTAssertTrue(halloween.isOn)
        XCTAssertEqual(Brand.uiFill.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)), UIColor(hex: 0xB4440A))
        XCTAssertEqual(HarvestArt.brandMark, "BrandMarkHalloween")
        XCTAssertTrue(halloween.needsWelcome)
        halloween.markWelcomed()
        XCTAssertFalse(store(.halloween, gate: gate()).needsWelcome)
        now = local(2027, 11, 1)
        halloween.refresh()
        XCTAssertFalse(halloween.isOn)
        XCTAssertNotEqual(SeasonPalette.active, .halloween)
    }

    func testCountsAndCarryOverOnce() {
        now = local(2026, 12, 3)
        let christmas = store(.christmas, gate: gate())
        XCTAssertEqual(christmas.bump("gifts"), 1)
        XCTAssertEqual(christmas.bump("gifts"), 2)
        XCTAssertEqual(store(.christmas, gate: gate()).count("gifts"), 2, "kept on this device")
        XCTAssertNil(christmas.carryOver, "nothing went unsynced")

        christmas.keepUnsynced(["gifts", "gingerbread", "cocoa", "stars"])
        XCTAssertEqual(christmas.carryOver, ["gifts": 1, "treats": 2], "the web's names; stars were never kept on the web")
        christmas.carried()
        XCTAssertNil(christmas.carryOver)
        christmas.keepUnsynced(["gifts"])
        XCTAssertNil(christmas.carryOver, "once a year")
    }

    func testCountersShowThePortalsTotalsPlusWhatsOnItsWay() {
        now = local(2026, 12, 3)
        let christmas = store(.christmas, gate: gate())
        XCTAssertEqual(christmas.bump("gifts"), 1, "this device's own count before the Portal answers")

        christmas.applySynced(["gifts": 40, "cocoa": 2])
        XCTAssertEqual(christmas.shown("gifts"), 41, "every device, plus the catch not sent yet")
        XCTAssertEqual(christmas.christmasTreats, 2)

        XCTAssertEqual(christmas.bump("gifts"), 42)
        christmas.applySynced(["gifts": 42, "cocoa": 2], sent: ["gifts", "gifts"])
        XCTAssertEqual(christmas.shown("gifts"), 42, "the sent batch is inside the Portal's count now")

        christmas.bump("cocoa")
        christmas.settle(["cocoa"])
        XCTAssertEqual(christmas.shown("cocoa"), 2, "a refused catch never counts")
        XCTAssertEqual(christmas.count("gifts"), 2, "this device's own count is kept as before")
    }

    func testSnowSwitchIsKept() {
        now = local(2026, 12, 3)
        let christmas = store(.christmas, gate: gate())
        christmas.snowOff = true
        XCTAssertTrue(store(.christmas, gate: gate()).snowOff)
    }

    func testVisitorsAndHolidayExtrasSwitchesAreKept() {
        now = local(2026, 12, 3)
        let christmas = store(.christmas, gate: gate())
        XCTAssertFalse(christmas.visitorsOff)
        christmas.visitorsOff = true
        XCTAssertTrue(store(.christmas, gate: gate()).visitorsOff)
        XCTAssertTrue(christmas.isOn, "the theme stays on")

        let extras = HolidayExtras(defaults: defaults)
        XCTAssertFalse(extras.off)
        extras.off = true
        XCTAssertTrue(HolidayExtras(defaults: defaults).off)
    }
}

/// Every POST the stub saw, read on the test's thread.
private final class Posts: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [(path: String, body: [String: Any])] = []
    var replies: [Int] = []

    func record(_ request: URLRequest) -> Int {
        lock.lock(); defer { lock.unlock() }
        let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        requests.append((request.url?.path ?? "", body))
        return replies.isEmpty ? 200 : replies.removeFirst()
    }

    var all: [(path: String, body: [String: Any])] {
        lock.lock(); defer { lock.unlock() }
        return requests
    }
}

@MainActor
final class SeasonTallyTests: XCTestCase {
    private var now = Date(timeIntervalSince1970: 1_796_000_000)
    private let posts = Posts()
    private var defaults: UserDefaults!

    override func setUp() {
        SampleMode.set(false)
        defaults = UserDefaults(suiteName: "SeasonTallyTests")!
        defaults.removePersistentDomain(forName: "SeasonTallyTests")
        let posts = posts
        StubProtocol.handler = { request in
            let status = posts.record(request)
            return (status, Data(status == 200 ? #"{"data":{"total":3}}"#.utf8 : #"{"error":{"message":"No"}}"#.utf8))
        }
    }

    override func tearDown() {
        StubProtocol.handler = nil
        StubProtocol.lastRequest = nil
        defaults.removePersistentDomain(forName: "SeasonTallyTests")
    }

    private func advance(_ ms: Double) { now = now.addingTimeInterval(ms / 1000) }

    func testChristmasBatchesKindsToApiChristmas() async {
        let tally = SeasonTally<ChristmasKind>(send: ChristmasAPI.live(stubClient()).send, clock: { [unowned self] in now }, delay: 3_600)
        let born = now
        advance(1_200)
        XCTAssertTrue(tally.tap(.gifts, bornAt: born))
        advance(300)
        XCTAssertTrue(tally.tap(.gingerbread, bornAt: born))
        advance(300)
        XCTAssertTrue(tally.tap(.cocoa, bornAt: born))
        advance(300)
        XCTAssertTrue(tally.tap(.stars, bornAt: born))
        XCTAssertEqual(posts.all.count, 0, "batched, not sent per tap")
        await tally.flush()

        XCTAssertEqual(posts.all.count, 1)
        XCTAssertEqual(posts.all[0].path, "/api/christmas")
        let body = posts.all[0].body
        let catches = body["catches"] as? [[String: Any]] ?? []
        XCTAssertEqual(catches.map { $0["kind"] as? String }, ["gifts", "gingerbread", "cocoa", "stars"])
        XCTAssertEqual(catches.map { $0["age"] as? Int64 }, [1_200, 1_500, 1_800, 2_100])
        XCTAssertEqual(body["sentAt"] as? Int64, SeasonTally<ChristmasKind>.ms(now))
        XCTAssertEqual(body["automation"] as? Bool, false)
        XCTAssertNil(body["carryOver"], "no carry-over unless there's one")
    }

    func testCarryOverRidesTheFirstBatchOnly() async {
        now = local(2026, 12, 3)
        let store = SeasonStore(season: .christmas, defaults: defaults, calendar: pacific, clock: { [unowned self] in now },
                                gate: SeasonGate(defaults: defaults, calendar: pacific, forced: .season(.christmas)))
        store.keepUnsynced(["gifts", "gifts", "cocoa"])
        let tally = SeasonTally<ChristmasKind>(send: ChristmasAPI.live(stubClient()).send, clock: { [unowned self] in now }, delay: 3_600)
        store.connect(tally)
        let born = now
        advance(1_000)
        tally.tap(.gifts, bornAt: born)
        await tally.flush()
        advance(1_000)
        tally.tap(.gifts, bornAt: born)
        await tally.flush()

        XCTAssertEqual(posts.all.count, 2)
        XCTAssertEqual(posts.all[0].body["carryOver"] as? [String: Int], ["gifts": 2, "treats": 1])
        XCTAssertNil(posts.all[1].body["carryOver"])
        XCTAssertNil(store.carryOver, "sent this year")
    }

    func testCarryOverWaitsWhenThePortalIsBusy() async {
        posts.replies = [503, 200]
        let tally = SeasonTally<ChristmasKind>(send: ChristmasAPI.live(stubClient()).send, clock: { [unowned self] in now }, delay: 3_600)
        tally.carryOver = ["gifts": 4]
        var carried = 0
        tally.onCarried = { carried += 1 }
        await tally.flush()
        XCTAssertEqual(carried, 0)
        await tally.flush()
        XCTAssertEqual(carried, 1)
        XCTAssertEqual(posts.all.map { $0.body["carryOver"] as? [String: Int] }, [["gifts": 4], ["gifts": 4]])
        XCTAssertEqual((posts.all[1].body["catches"] as? [Any])?.count, 0, "carry-over alone")
    }

    func testCatchesThePortalHadNoRouteForAreKeptForTheCarryOver() async {
        posts.replies = [404]
        now = local(2026, 12, 3)
        let store = SeasonStore(season: .christmas, defaults: defaults, calendar: pacific, clock: { [unowned self] in now },
                                gate: SeasonGate(defaults: defaults, calendar: pacific, forced: .season(.christmas)))
        let tally = SeasonTally<ChristmasKind>(send: ChristmasAPI.live(stubClient()).send, clock: { [unowned self] in now }, delay: 3_600)
        store.connect(tally)
        let born = now
        advance(1_000)
        tally.tap(.gifts, bornAt: born)
        advance(300)
        tally.tap(.gingerbread, bornAt: born)
        await tally.flush()
        XCTAssertTrue(tally.pending.isEmpty)
        XCTAssertEqual(store.carryOver, ["gifts": 1, "treats": 1])
    }

    func testHalloweenPostsToApiHalloween() async {
        let tally = SeasonTally<HalloweenKind>(send: HalloweenAPI.live(stubClient()).send, clock: { [unowned self] in now }, delay: 3_600)
        tally.carryOver = ["smashed": 3, "candy": 9]
        let born = now
        advance(800)
        tally.tap(.pumpkins, bornAt: born)
        advance(300)
        tally.tap(.candy, bornAt: born)
        await tally.flush()
        XCTAssertEqual(posts.all.count, 1)
        XCTAssertEqual(posts.all[0].path, "/api/halloween")
        let catches = posts.all[0].body["catches"] as? [[String: Any]] ?? []
        XCTAssertEqual(catches.map { $0["kind"] as? String }, ["pumpkins", "candy"])
        XCTAssertEqual(catches.map { $0["age"] as? Int64 }, [800, 1_100])
        XCTAssertEqual(posts.all[0].body["carryOver"] as? [String: Int], ["smashed": 3, "candy": 9])
    }

    func testHalloweenStoreNamesTheWebsCounts() {
        let store = SeasonStore(season: .halloween, defaults: defaults, calendar: pacific, clock: { [unowned self] in now },
                                gate: SeasonGate(defaults: defaults, calendar: pacific, forced: .season(.halloween)))
        store.keepUnsynced(["pumpkins", "candy", "candy"])
        XCTAssertEqual(store.carryOver, ["smashed": 1, "candy": 2])
    }

    func testHalloweenTotalsDecodeAndCountOn() async throws {
        StubProtocol.handler = { request in
            XCTAssertEqual(request.url?.path, "/api/halloween")
            return (200, Data(#"{"data":{"year":2026,"pumpkins":14,"candy":40}}"#.utf8))
        }
        let api = HalloweenAPI.live(stubClient())
        let play = HalloweenPlay(tally: SeasonTally(send: { _ in }, delay: 3_600), api: api)
        XCTAssertEqual(play.total(.pumpkins, local: 3), 3, "this device's count until the Portal answers")
        await play.loadTotals()
        XCTAssertEqual(play.synced, HalloweenTotals(year: 2026, pumpkins: 14, candy: 40))
        play.caught(.pumpkins)
        XCTAssertEqual(play.total(.pumpkins, local: 3), 15)
        XCTAssertEqual(play.total(.candy, local: 3), 40)
    }
}

final class ChristmasBoardTests: XCTestCase {
    private let json = """
    {"data":{"year":2026,
      "rows":[
        {"userId":"u1","name":"Sage","gifts":3,"gingerbread":1,"cocoa":0,"stars":1,"bonus":0,"total":9,"rank":1},
        {"userId":"u2","name":"Abby","gifts":4,"gingerbread":0,"cocoa":1,"stars":0,"bonus":0,"total":5,"rank":2}
      ],
      "disqualified":[],
      "hidden":false,
      "viewerId":"u2",
      "viewerTotal":5,
      "contest":{"closesAt":"2026-12-11T23:59:59.999-08:00","prizeDays":1,"phase":"open","result":null},
      "review":null}}
    """

    private func board<K: LeaderboardKind>(_ text: String, as _: K.Type) throws -> SeasonBoard<K> {
        try PortalJSON.decoder().decode(PortalJSON.DataEnvelope<SeasonBoard<K>>.self, from: Data(text.utf8)).data
    }

    func testDecodesTheChristmasBoard() throws {
        let board = try board(json, as: ChristmasKind.self)
        XCTAssertEqual(board.rows.map(\.name), ["Sage", "Abby"])
        XCTAssertEqual(board.rows[0].count(.stars), 1)
        XCTAssertEqual(board.rows[1].count(.cocoa), 1)
        XCTAssertEqual(board.rows.filter(board.isViewer).map(\.name), ["Abby"])
        XCTAssertFalse(board.isHidden)
        XCTAssertEqual(board.viewerTotal, 5)
        XCTAssertEqual(board.contest?.phase, .open)
        XCTAssertEqual(board.contest?.prizeDays, 1)
        XCTAssertEqual(ChristmasKind.allCases.map(\.label), ["Presents", "Gingerbread", "Cocoa", "Shooting stars"])
    }

    func testDarkBoardHasOnlyTheViewersPoints() throws {
        let dark = json.replacingOccurrences(of: #""hidden":false"#, with: #""hidden":true"#)
            .replacingOccurrences(of: #""phase":"open""#, with: #""phase":"blind""#)
        let board = try board(dark.replacingOccurrences(of: #""rows":["#, with: #""rows":[],"old":["#), as: ChristmasKind.self)
        XCTAssertTrue(board.isHidden)
        XCTAssertTrue(board.rows.isEmpty)
        XCTAssertEqual(board.viewerTotal, 5)
        XCTAssertEqual(board.contest?.phase, .blind)
    }

    func testUnknownPhaseAndMissingNewFieldsStillDecode() throws {
        let odd = json.replacingOccurrences(of: #""phase":"open""#, with: #""phase":"intermission""#)
            .replacingOccurrences(of: #""hidden":false,"#, with: "")
            .replacingOccurrences(of: #""viewerTotal":5,"#, with: "")
        let board = try board(odd, as: ChristmasKind.self)
        XCTAssertNil(board.contest?.phase)
        XCTAssertFalse(board.isHidden)
        XCTAssertNil(board.viewerTotal)
    }

    func testThanksgivingRevealWithPrizeStatusDecodes() throws {
        let revealed = """
        {"data":{"year":2026,"rows":[{"userId":"u1","name":"Sage","leaves":30,"goldenLeaves":2,"pies":5,"wishbones":1,"giantTurkeys":1,"pardons":3,"bonus":4,"total":54,"rank":1}],
          "disqualified":[],"hidden":false,"viewerId":"u1","viewerTotal":54,
          "contest":{"closesAt":"2026-11-06T07:59:59.999Z","prizeDays":2,"phase":"revealed",
            "result":{"winners":[{"userId":"u1","name":"Sage","prize":{"kind":"choosing"}}],"total":54}},
          "review":null}}
        """
        let board = try board(revealed, as: HarvestKind.self)
        XCTAssertEqual(board.rows[0].total, 54)
        let contest = try XCTUnwrap(board.contest)
        XCTAssertEqual(contest.result?.winners.first?.prize?.kind, "choosing")
        let text = ContestBannerText(contest: contest, viewerId: "u1", now: Date(timeIntervalSince1970: 1_794_000_000))
        XCTAssertEqual(text.headline, "YOU WON 2 FREE EXTENSION DAYS")
        XCTAssertTrue(text.detail.contains("pick a group still working"))
    }

    func testChristmasBannerSaysOneDayAndCountsDown() throws {
        let la = TimeZone(identifier: "America/Los_Angeles")!
        let contest = try XCTUnwrap(board(json, as: ChristmasKind.self).contest)
        let open = ContestBannerText(contest: contest, viewerId: "u2", now: local(2026, 12, 1), timeZone: la, style: ChristmasKind.board)
        XCTAssertEqual(open.headline, "1 FREE EXTENSION DAY")
        XCTAssertTrue(open.detail.hasPrefix("Whoever is #1 on the leaderboard at 11:59 PM Fri, Dec 11 wins 1 extension day for their whole package group."))
        XCTAssertTrue(open.detail.contains("shooting stars five"))

        XCTAssertEqual(ContestBannerText.countdown(to: contest.closesAt, now: local(2026, 12, 9, 20)), "2d 3h left")
        XCTAssertEqual(ContestBannerText.countdown(to: contest.closesAt, now: local(2026, 12, 11, 21, 30)), "2h 29m left")
        XCTAssertEqual(ContestBannerText.countdown(to: contest.closesAt, now: local(2026, 12, 11, 23, 50)), "9m left")
        XCTAssertNil(ContestBannerText.countdown(to: contest.closesAt, now: local(2026, 12, 12)))

        let closed = LeaderboardContest(closesAt: contest.closesAt, prizeDays: 1, result: nil, phaseName: "closed")
        let locked = ContestBannerText(contest: closed, viewerId: "u2", now: local(2026, 12, 12, 2), timeZone: la, style: ChristmasKind.board)
        XCTAssertEqual(locked.headline, "LOCKED IN")
        XCTAssertTrue(locked.detail.contains("8:00 AM Sat, Dec 12"))

        let won = LeaderboardContest(closesAt: contest.closesAt, prizeDays: 1,
                                     result: .init(winners: [.init(userId: "u1", name: "Sage")], total: 60), phaseName: "revealed")
        let after = ContestBannerText(contest: won, viewerId: "u2", now: local(2026, 12, 12, 9), timeZone: la, style: ChristmasKind.board)
        XCTAssertEqual(after.headline, "SAGE WON")
        XCTAssertTrue(after.detail.hasPrefix("1 free extension day for their package group"))
        XCTAssertTrue(after.detail.hasSuffix("through December for bragging rights."))
    }

    func testDeepLinkOpensTheChristmasBoardOnMore() {
        let portal = URL(string: "https://portal.example.edu")!
        XCTAssertEqual(DeepLink.resolve(URL(string: "https://portal.example.edu/christmas")!, portal: portal),
                       DeepLinkMatch(tab: .more, route: .seasonal(.christmasLeaderboard)))
        XCTAssertEqual(DeepLink.resolve(URL(string: "https://portal.example.edu/thanksgiving")!, portal: portal),
                       DeepLinkMatch(tab: .more, route: .seasonal(.leaderboard)))
    }
}

@MainActor
final class SeasonGamesTests: XCTestCase {
    func testChristmasPickFollowsTheWebWeights() {
        XCTAssertEqual(ChristmasGame.pick(0), .gifts)
        XCTAssertEqual(ChristmasGame.pick(0.39), .gifts)
        XCTAssertEqual(ChristmasGame.pick(0.5), .gingerbread)
        XCTAssertEqual(ChristmasGame.pick(0.7), .cocoa)
        XCTAssertEqual(ChristmasGame.pick(0.82), .sleigh)
        XCTAssertEqual(ChristmasGame.pick(0.9), .flurry)
        XCTAssertEqual(ChristmasGame.pick(0.99), .star)
    }

    func testChristmasReduceMotionOnlyBringsStillCocoaAtMostTwo() {
        let game = ChristmasGame()
        game.reduceMotion = true
        for _ in 0..<5 { game.visit() }
        XCTAssertEqual(game.sprites.count, 2)
        XCTAssertTrue(game.sprites.allSatisfy { if case .cocoa = $0.kind { true } else { false } })
        game.stop()
    }

    func testGingerbreadIsCaughtOnce() {
        let game = ChristmasGame()
        let id = game.visitors.spawn(.gingerbread(caught: false), duration: 9)
        XCTAssertTrue(game.mark(id))
        XCTAssertFalse(game.mark(id))
        XCTAssertEqual(game.visitors.sprite(id)?.kind, .gingerbread(caught: true))
        game.stop()
    }

    func testHalloweenReduceMotionOnlyBringsPumpkinsAtMostThree() {
        let game = HalloweenGame()
        game.reduceMotion = true
        for _ in 0..<5 { game.visit() }
        XCTAssertEqual(game.sprites.count, 3)
        XCTAssertTrue(game.sprites.allSatisfy { if case .pumpkin = $0.kind { true } else { false } })
        game.stop()
    }

    func testAPumpkinSmashesOnce() {
        let game = HalloweenGame()
        let id = game.visitors.spawn(.pumpkin(leftSide: true, smashed: false), duration: 15)
        XCTAssertTrue(game.smash(id))
        XCTAssertFalse(game.smash(id))
        game.stop()
    }
}
