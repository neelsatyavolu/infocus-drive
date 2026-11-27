import SwiftUI

/// Halloween over Home: a cobweb in the corner and the visitors (pumpkins to smash, candy to catch,
/// bats, a black cat, a ghost). Only the visitors take taps; everything between them reaches Home
/// underneath. With Reduce Motion the cobweb stays and only still pumpkins come.
struct HalloweenLayer: View {
    let play: HalloweenPlay
    let season: SeasonStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var game = HalloweenGame()

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            TimelineView(.animation(minimumInterval: 1 / 30, paused: game.visitors.isEmpty)) { timeline in
                let now = timeline.date
                ZStack(alignment: .topLeading) {
                    ForEach(game.sprites) { sprite in
                        spriteView(sprite, now: now, size: size)
                    }
                    SeasonCheersView(cheers: game.visitors.cheers, now: now, size: size)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
            .overlay(alignment: .topLeading) { CobwebArt() }
            .overlay(alignment: .topTrailing) { counter.padding(.top, 8).padding(.trailing, Brand.gutter) }
            .overlay(alignment: .top) { SeasonNoteView(note: game.visitors.note).padding(.top, 56).padding(.horizontal, Brand.gutter) }
        }
        .onAppear {
            game.reduceMotion = reduceMotion
            game.start(busy: ChristmasLayer.debugBusy)
        }
        .onDisappear { game.stop() }
        .onChange(of: reduceMotion) { _, still in game.reduceMotion = still }
        .task { await play.loadTotals() }
    }

    // MARK: Sprites

    @ViewBuilder
    private func spriteView(_ sprite: SeasonSprite<HalloweenVisitor>, now: Date, size: CGSize) -> some View {
        let t = sprite.progress(at: now)
        let age = sprite.age(at: now)
        switch sprite.kind {
        case .pumpkin(let leftSide, let smashed):
            let fade = min(1, (sprite.duration - age) / 0.5)
            let grow = reduceMotion ? 1 : min(1, age / 0.3)
            let point = CGPoint(x: leftSide ? 36 : size.width - 36, y: sprite.y * size.height)
            Catchable(point: point, size: CGSize(width: 56, height: 52), label: smashed ? "Smashed pumpkin" : "Pumpkin, tap to smash",
                      hit: { hit(sprite, at: point) }) {
                PumpkinArt(smashed: smashed).frame(width: 50, height: 44)
                    .scaleEffect(smashed ? 1 : grow)
                    .opacity(smashed ? 0.8 : max(0, fade))
            }
        case .candy(let variant):
            let point = CGPoint(x: sprite.x * size.width + sin(t * .pi * 4) * sprite.sway, y: -30 + t * (size.height + 60))
            Catchable(point: point, label: "Falling candy", hit: { hit(sprite, at: point) }) {
                CandyArt(variant: variant).frame(width: 34, height: 17).rotationEffect(.degrees(t * 540))
            }
        case .bat:
            let span = size.width + 120
            let x = sprite.rightToLeft ? size.width + 60 - t * span : -60 + t * span
            let point = CGPoint(x: x, y: sprite.y * size.height + sin(t * .pi * 5) * sprite.sway)
            Catchable(point: point, size: CGSize(width: 48, height: 44), label: "Bat", hit: { hit(sprite, at: point) }) {
                BatArt(flap: sin(age * 18)).frame(width: 40, height: 20)
            }
        case .cat(let meowed):
            let span = size.width + 120
            let x = sprite.rightToLeft ? size.width + 60 - t * span : -60 + t * span
            let point = CGPoint(x: x, y: size.height - HarvestLayer.tabBarClearance - 26)
            Catchable(point: point, size: CGSize(width: 64, height: 48), label: meowed ? "Black cat" : "Black cat, tap to pet",
                      hit: { hit(sprite, at: point) }) {
                CatArt(step: sin(age * 9)).frame(width: 58, height: 36).scaleEffect(x: sprite.rightToLeft ? -1 : 1, y: 1)
            }
        case .ghost:
            let span = size.width + 100
            let x = sprite.rightToLeft ? size.width + 50 - t * span : -50 + t * span
            let point = CGPoint(x: x, y: sprite.y * size.height + sin(age * 1.6) * 18)
            let shown = min(1, min(t, 1 - t) * 6)
            Catchable(point: point, size: CGSize(width: 48, height: 56), label: "Ghost", hit: { hit(sprite, at: point) }) {
                GhostArt().frame(width: 38, height: 45).opacity(0.85 * shown)
            }
        }
    }

    // MARK: Catching

    private func hit(_ sprite: SeasonSprite<HalloweenVisitor>, at point: CGPoint) {
        guard let current = game.visitors.sprite(sprite.id) else { return }
        switch current.kind {
        case .pumpkin(_, smashed: false):
            guard play.tally.tap(.pumpkins, bornAt: sprite.bornAt), game.smash(sprite.id) else { return }
            SeasonHaptics.heavy()
            season.bump(HalloweenKind.pumpkins.rawValue)
            play.caught(.pumpkins)
            game.visitors.cheer("+1 · \(smashed) smashed", at: point)
            if smashed % 10 == 0 { game.visitors.show("\(smashed) pumpkins smashed. The Great Pumpkin is watching.") }
        case .candy:
            guard play.tally.tap(.candy, bornAt: sprite.bornAt) else { return }
            game.visitors.remove(sprite.id)
            SeasonHaptics.catchOne()
            season.bump(HalloweenKind.candy.rawValue)
            play.caught(.candy)
            game.visitors.cheer("+1 · \(candy) candy", at: point)
            if candy % 25 == 0 { game.visitors.show("\(candy) pieces of candy. Save some for the anchors.") }
        case .bat:
            game.visitors.remove(sprite.id)
            SeasonHaptics.soft()
            game.visitors.cheer("Eek!", at: point)
        case .cat(meowed: false):
            guard game.meow(sprite.id) else { return }
            SeasonHaptics.soft()
            game.visitors.cheer("Meow.", at: point)
        case .ghost:
            game.visitors.remove(sprite.id)
            SeasonHaptics.soft()
            game.visitors.cheer("Boo!", at: point)
        case .pumpkin, .cat:
            return
        }
    }

    private var smashed: Int { play.total(.pumpkins, local: season.count(HalloweenKind.pumpkins.rawValue)) }
    private var candy: Int { play.total(.candy, local: season.count(HalloweenKind.candy.rawValue)) }

    // MARK: Counter

    private var counter: some View {
        SeasonCounter(
            items: [.init(systemImage: "hammer.fill", count: smashed), .init(systemImage: "circle.hexagongrid.fill", count: candy)],
            accessibilityText: "\(smashed) pumpkins smashed and \(candy) pieces of candy caught this Halloween.",
            open: nil
        )
    }
}
