import SwiftUI

/// Christmas over Home: a string of lights along the top, gentle snow, and the visitors (presents,
/// a gingerbread man, cocoa, Santa's sleigh, a rare shooting star). Only the visitors take taps;
/// everything between them reaches Home underneath. With Reduce Motion the lights stay, the snow
/// stops and only still cocoa comes.
struct ChristmasLayer: View {
    let tally: SeasonTally<ChristmasKind>
    let season: SeasonStore
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var game = ChristmasGame()

    static let wishes = [
        "May your A-roll be in focus.",
        "May every interview subject sign the release form.",
        "May your audio never peak.",
        "May your Final Cut upload on the first try.",
        "May the teleprompter never outrun the anchor.",
        "May your b-roll be plentiful and steady.",
        "May your pitch get approved the first time.",
        "May your package make the show this week.",
        "May the batteries be charged when you need them.",
        "May the SD card have room for one more shot."
    ]

    static let goldenGifts = [
        "A fully charged camera battery. The rarest gift of all.",
        "An SD card that never fills up.",
        "One interview where nobody says \"um\".",
        "A lav mic that never rustles.",
        "Perfect lighting, all day, every day."
    ]

    private var snowing: Bool { !season.snowOff && !reduceMotion }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            TimelineView(.animation(minimumInterval: 1 / 30, paused: game.visitors.isEmpty && !snowing)) { timeline in
                let now = timeline.date
                ZStack(alignment: .topLeading) {
                    if snowing { SnowfallView(now: now) }
                    ForEach(game.sprites) { sprite in
                        spriteView(sprite, now: now, size: size)
                    }
                    SeasonCheersView(cheers: game.visitors.cheers, now: now, size: size)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
            .overlay(alignment: .top) { GarlandArt(width: size.width) }
            .overlay(alignment: .topTrailing) { counter.padding(.top, 18).padding(.trailing, Brand.gutter) }
            .overlay(alignment: .top) { SeasonNoteView(note: game.visitors.note).padding(.top, 66).padding(.horizontal, Brand.gutter) }
        }
        .onAppear {
            game.reduceMotion = reduceMotion
            game.start(busy: Self.debugBusy)
        }
        .onDisappear { game.stop() }
        .onChange(of: reduceMotion) { _, still in game.reduceMotion = still }
    }

    /// DEBUG `-InFocusSeasonBusy YES`: visitors every few seconds (screenshots).
    static var debugBusy: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "InFocusSeasonBusy")
        #else
        false
        #endif
    }

    // MARK: Sprites

    @ViewBuilder
    private func spriteView(_ sprite: SeasonSprite<ChristmasVisitor>, now: Date, size: CGSize) -> some View {
        let t = sprite.progress(at: now)
        let age = sprite.age(at: now)
        switch sprite.kind {
        case .gift(let variant, let golden):
            Catchable(point: falling(sprite, t: t, size: size), label: golden ? "Golden present" : "Falling present",
                      hit: { hit(sprite, at: falling(sprite, t: t, size: size), width: size.width) }) {
                GiftArt(variant: variant, golden: golden).frame(width: 30, height: 30)
                    .rotationEffect(.degrees(sin(t * .pi * 3) * 18))
            }
        case .gingerbread(let caught):
            let point = running(sprite, t: t, size: size, age: age)
            Catchable(point: point, size: CGSize(width: 52, height: 60), label: caught ? "Caught gingerbread man" : "Gingerbread man",
                      hit: { hit(sprite, at: point, width: size.width) }) {
                GingerbreadArt(stride: caught ? 0 : sin(age * 14)).frame(width: 34, height: 42)
                    .scaleEffect(x: sprite.rightToLeft ? -1 : 1, y: 1)
                    .scaleEffect(caught ? 1.25 : 1)
                    .opacity(caught ? 0.5 : 1)
            }
        case .cocoa(let leftSide, let gone):
            let fade = min(1, (sprite.duration - age) / 0.5)
            let grow = reduceMotion ? 1 : min(1, age / 0.3)
            let point = CGPoint(x: leftSide ? 36 : size.width - 36, y: sprite.y * size.height)
            Catchable(point: point, size: CGSize(width: 56, height: 56), label: "Cocoa", hit: { hit(sprite, at: point, width: size.width) }) {
                CocoaArt().frame(width: 44, height: 44)
                    .scaleEffect(gone ? 0.7 : grow)
                    .opacity(gone ? 0.3 : max(0, fade))
            }
        case .sleigh(let greeted):
            let span = size.width + 240
            let x = sprite.rightToLeft ? size.width + 120 - t * span : -120 + t * span
            let point = CGPoint(x: x, y: sprite.y * size.height + sin(t * .pi * 2) * 8)
            Catchable(point: point, size: CGSize(width: 140, height: 50), label: greeted ? "Santa waved back" : "Santa's sleigh, tap to wave",
                      hit: { hit(sprite, at: point, width: size.width) }) {
                SleighArt().frame(width: 128, height: 40).scaleEffect(x: sprite.rightToLeft ? -1 : 1, y: 1)
            }
        case .flake(let flakeSize, let spin):
            Image(systemName: "snowflake")
                .font(.system(size: flakeSize))
                .foregroundStyle(ChristmasArt.flake)
                .rotationEffect(.degrees(spin * t))
                .position(x: -20 + t * (size.width + 40), y: sprite.y * size.height + sin(t * .pi * 2) * 30)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .star:
            let span = size.width + 160
            let x = sprite.rightToLeft ? size.width + 80 - t * span : -80 + t * span
            let point = CGPoint(x: x, y: sprite.y * size.height + t * 70)
            Catchable(point: point, size: CGSize(width: 96, height: 44), label: "Shooting star, tap to make a wish",
                      hit: { hit(sprite, at: point, width: size.width) }) {
                ShootingStarArt().frame(width: 78, height: 30)
                    .scaleEffect(x: sprite.rightToLeft ? -1 : 1, y: 1)
                    .rotationEffect(.degrees(sprite.rightToLeft ? -12 : 12))
            }
        }
    }

    private func falling(_ sprite: SeasonSprite<ChristmasVisitor>, t: Double, size: CGSize) -> CGPoint {
        CGPoint(x: sprite.x * size.width + sin(t * .pi * 4) * sprite.sway, y: -30 + t * (size.height + 60))
    }

    private func running(_ sprite: SeasonSprite<ChristmasVisitor>, t: Double, size: CGSize, age: TimeInterval) -> CGPoint {
        let span = size.width + 100
        let x = sprite.rightToLeft ? size.width + 50 - t * span : -50 + t * span
        return CGPoint(x: x, y: size.height - HarvestLayer.tabBarClearance - 32 + abs(sin(age * 7)) * -4)
    }

    // MARK: Catching

    private func hit(_ sprite: SeasonSprite<ChristmasVisitor>, at point: CGPoint, width: CGFloat) {
        guard let current = game.visitors.sprite(sprite.id) else { return }
        switch current.kind {
        case .gift(_, let golden):
            guard tally.tap(.gifts, bornAt: sprite.bornAt) else { return }
            game.visitors.remove(sprite.id)
            let gifts = season.bump(ChristmasKind.gifts.rawValue)
            if golden {
                SeasonHaptics.success()
                game.visitors.cheer("Golden present!", at: point)
                game.visitors.show("A golden present! \(Self.goldenGifts.randomElement() ?? "")")
                return
            }
            SeasonHaptics.catchOne()
            game.visitors.cheer("+1 · \(gifts) presents", at: point)
            if gifts % 25 == 0 { game.visitors.show("\(gifts) presents caught. Santa's running out of room in the sleigh.") }
        case .gingerbread(caught: false):
            guard tally.tap(.gingerbread, bornAt: sprite.bornAt), game.mark(sprite.id) else { return }
            SeasonHaptics.catchOne()
            season.bump(ChristmasKind.gingerbread.rawValue)
            game.visitors.cheer("Caught him! · \(treats) treats", at: point)
        case .cocoa(_, gone: false):
            guard tally.tap(.cocoa, bornAt: sprite.bornAt), game.mark(sprite.id) else { return }
            SeasonHaptics.catchOne()
            season.bump(ChristmasKind.cocoa.rawValue)
            game.visitors.cheer("Ahh · \(treats) treats", at: point)
        case .sleigh:
            SeasonHaptics.soft()
            guard game.mark(sprite.id) else { return }
            game.visitors.cheer("Ho ho ho!", at: point)
            // Five presents from near where he was waved at.
            let share = min(0.92, max(0.06, point.x / max(1, width)))
            game.dropGifts(5) { min(0.92, max(0.06, share + .random(in: -0.12...0.12))) }
        case .star:
            guard tally.tap(.stars, bornAt: sprite.bornAt) else { return }
            game.visitors.remove(sprite.id)
            SeasonHaptics.success()
            season.bump(ChristmasKind.stars.rawValue)
            game.visitors.cheer("Make a wish", at: point)
            game.visitors.show("Wish granted. \(Self.wishes.randomElement() ?? "")")
        case .gingerbread, .cocoa, .flake:
            return
        }
    }

    /// Gingerbread men and cocoa together, as the web counts them.
    private var treats: Int {
        season.count(ChristmasKind.gingerbread.rawValue) + season.count(ChristmasKind.cocoa.rawValue)
    }

    // MARK: Counter

    private var counter: some View {
        let gifts = season.count(ChristmasKind.gifts.rawValue)
        return SeasonCounter(
            items: [.init(systemImage: "gift.fill", count: gifts), .init(systemImage: "mug.fill", count: treats)],
            accessibilityText: "\(gifts) presents and \(treats) treats caught on this iPhone. Open the leaderboard.",
            open: { router.push(.seasonal(.christmasLeaderboard), on: .home) }
        )
    }
}
