import Foundation
import Observation
import SwiftUI

/// One Halloween visitor on Home.
enum HalloweenVisitor: Equatable {
    /// Sits at the left or right edge; one tap smashes it.
    case pumpkin(leftSide: Bool, smashed: Bool)
    /// Falls from the top, swaying; one tap catches it.
    case candy(variant: Int)
    /// Flies across in a little group; a tap scares it off (doesn't count).
    case bat
    /// Walks along the bottom; a tap gets a meow (doesn't count).
    case cat(meowed: Bool)
    /// Drifts across the middle; a tap gets a boo and it's gone (doesn't count).
    case ghost
}

/// The Halloween visitors' schedule (components/halloween/halloween-goodies.tsx, the visitors that
/// fit a phone): the first one after 3 s, then one every 8–18 s: a pumpkin (at most 3 on screen),
/// candy (2–4), bats, a black cat or a ghost. With Reduce Motion only pumpkins come, and they sit
/// still.
@MainActor @Observable
final class HalloweenGame {
    enum Visitor: CaseIterable { case pumpkin, candy, bats, cat, ghost }

    static let weights: [(Visitor, Double)] = [(.pumpkin, 26), (.candy, 14), (.bats, 12), (.cat, 10), (.ghost, 9)]
    static let firstVisit: TimeInterval = 3
    static let every: ClosedRange<TimeInterval> = 8...18
    static let pumpkinStays: TimeInterval = 15
    static let maxPumpkins = 3

    let visitors = SeasonVisitors<HalloweenVisitor>()
    var reduceMotion = false

    var sprites: [SeasonSprite<HalloweenVisitor>] { visitors.sprites }

    func start(busy: Bool = false) {
        visitors.start(first: busy ? 1.5 : Self.firstVisit, every: busy ? 3...5 : Self.every) { [weak self] in self?.visit() }
    }

    func stop() { visitors.stop() }

    static func pick(_ roll: Double) -> Visitor { SeasonVisitors<HalloweenVisitor>.pick(roll, weights) }

    func visit() {
        var visitor = reduceMotion ? .pumpkin : Self.pick(.random(in: 0..<1))
        if visitor == .pumpkin, visitors.count(where: { if case .pumpkin = $0 { true } else { false } }) >= Self.maxPumpkins {
            if reduceMotion { return }
            visitor = .candy
        }
        switch visitor {
        case .pumpkin:
            visitors.spawn(.pumpkin(leftSide: Bool.random(), smashed: false), duration: Self.pumpkinStays, y: .random(in: 0.3...0.7))
        case .candy:
            for index in 0..<Int.random(in: 2...4) {
                visitors.later(Double(index) * .random(in: 0.3...0.8)) { [weak self] in
                    self?.visitors.spawn(.candy(variant: .random(in: 0..<HalloweenArt.candyColors.count)), duration: .random(in: 9...13),
                                         x: .random(in: 0.06...0.94), sway: .random(in: 16...36))
                }
            }
        case .bats:
            let rtl = Bool.random()
            let height = CGFloat.random(in: 0.12...0.4)
            for index in 0..<Int.random(in: 3...5) {
                visitors.later(Double(index) * .random(in: 0.15...0.4)) { [weak self] in
                    self?.visitors.spawn(.bat, duration: .random(in: 6...8.5), y: height + .random(in: -0.05...0.05),
                                         sway: .random(in: 10...30), rightToLeft: rtl)
                }
            }
        case .cat:
            visitors.spawn(.cat(meowed: false), duration: .random(in: 13...17), rightToLeft: Bool.random())
        case .ghost:
            visitors.spawn(.ghost, duration: .random(in: 10...14), y: .random(in: 0.3...0.6), rightToLeft: Bool.random())
        }
    }

    /// Smashes a pumpkin (first tap only); returns false if it was already smashed.
    func smash(_ id: Int) -> Bool {
        guard let sprite = visitors.sprite(id), case .pumpkin(let left, smashed: false) = sprite.kind else { return false }
        visitors.update(id, removeAfter: 0.5) { $0 = .pumpkin(leftSide: left, smashed: true) }
        return true
    }

    /// The cat meows once.
    func meow(_ id: Int) -> Bool {
        guard let sprite = visitors.sprite(id), case .cat(meowed: false) = sprite.kind else { return false }
        visitors.update(id) { $0 = .cat(meowed: true) }
        return true
    }
}
