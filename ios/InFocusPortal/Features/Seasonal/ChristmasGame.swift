import Foundation
import Observation
import SwiftUI

/// One Christmas visitor on Home.
enum ChristmasVisitor: Equatable {
    /// Floats down, swaying. A golden one (1 in 60) falls faster.
    case gift(variant: Int, golden: Bool)
    /// Runs along the bottom; caught on the first tap.
    case gingerbread(caught: Bool)
    /// Sits at the left or right edge for a while.
    case cocoa(leftSide: Bool, gone: Bool)
    /// Flies across the top, dropping presents; wave (tap) and he drops five more.
    case sleigh(greeted: Bool)
    /// A flake in a flurry; can't be caught.
    case flake(size: CGFloat, spin: Double)
    /// A shooting star across the top (rare, worth five).
    case star

    var isCatchable: Bool {
        switch self {
        case .gift, .gingerbread(caught: false), .cocoa(_, gone: false), .star: true
        default: false
        }
    }
}

/// The Christmas visitors' schedule (components/christmas/christmas-goodies.tsx): the first one
/// after 6 s, then one every 20–40 s (calm on purpose): presents (1–3), a gingerbread man, cocoa
/// (at most 2 on screen), Santa's sleigh, a flurry or a shooting star. With Reduce Motion only
/// cocoa comes, and it sits still.
@MainActor @Observable
final class ChristmasGame {
    enum Visitor: CaseIterable { case gifts, gingerbread, cocoa, sleigh, flurry, star }

    static let weights: [(Visitor, Double)] = [(.gifts, 40), (.gingerbread, 18), (.cocoa, 20), (.sleigh, 8), (.flurry, 8), (.star, 6)]
    static let firstVisit: TimeInterval = 6
    static let every: ClosedRange<TimeInterval> = 20...40
    static let cocoaStays: TimeInterval = 15
    static let maxCocoa = 2
    static let goldenChance = 1.0 / 60
    /// When a caught gingerbread man or sipped cocoa leaves.
    static let caughtLeaves: TimeInterval = 0.7

    let visitors = SeasonVisitors<ChristmasVisitor>()
    var reduceMotion = false

    var sprites: [SeasonSprite<ChristmasVisitor>] { visitors.sprites }

    func start(busy: Bool = false) {
        visitors.start(first: busy ? 1.5 : Self.firstVisit, every: busy ? 3...5 : Self.every) { [weak self] in self?.visit() }
    }

    func stop() { visitors.stop() }

    static func pick(_ roll: Double) -> Visitor { SeasonVisitors<ChristmasVisitor>.pick(roll, weights) }

    func visit() {
        var visitor = reduceMotion ? .cocoa : Self.pick(.random(in: 0..<1))
        if visitor == .cocoa, visitors.count(where: { if case .cocoa = $0 { true } else { false } }) >= Self.maxCocoa {
            if reduceMotion { return }
            visitor = .gifts
        }
        switch visitor {
        case .gifts:
            dropGifts(Int.random(in: 1...3))
        case .gingerbread:
            visitors.spawn(.gingerbread(caught: false), duration: .random(in: 7...10), rightToLeft: Bool.random())
        case .cocoa:
            visitors.spawn(.cocoa(leftSide: Bool.random(), gone: false), duration: Self.cocoaStays, y: .random(in: 0.3...0.7))
        case .sleigh:
            flySleigh()
        case .flurry:
            for index in 0..<10 {
                visitors.later(Double(index) * 0.06) { [weak self] in
                    self?.visitors.spawn(.flake(size: .random(in: 10...22), spin: .random(in: 180...720)),
                                         duration: .random(in: 2.4...4), y: .random(in: 0.04...0.85))
                }
            }
        case .star:
            visitors.spawn(.star, duration: .random(in: 2.6...3.4), y: .random(in: 0.05...0.3), rightToLeft: Bool.random())
        }
    }

    /// `count` presents from the top, staggered; `x` (0–1) pins where they start.
    func dropGifts(_ count: Int, x: (() -> CGFloat)? = nil) {
        for index in 0..<count {
            visitors.later(Double(index) * .random(in: 0.3...0.8)) { [weak self] in
                let golden = Double.random(in: 0..<1) < Self.goldenChance
                self?.visitors.spawn(.gift(variant: .random(in: 0..<ChristmasArt.gifts.count), golden: golden),
                                     duration: golden ? .random(in: 7...9) : .random(in: 10...15),
                                     x: x?() ?? .random(in: 0.06...0.92), sway: .random(in: 16...40))
            }
        }
    }

    /// Santa flies across the top third, dropping a present at 30, 50 and 70 percent of the way.
    func flySleigh() {
        let duration = TimeInterval.random(in: 9...12)
        let rtl = Bool.random()
        visitors.spawn(.sleigh(greeted: false), duration: duration, y: .random(in: 0.1...0.28), rightToLeft: rtl)
        for share in [0.3, 0.5, 0.7] {
            visitors.later(duration * share) { [weak self] in
                self?.dropGifts(1, x: { rtl ? 1 - share : share })
            }
        }
    }

    /// The first tap on a gingerbread man, cocoa or Santa marks it; later taps return false.
    func mark(_ id: Int) -> Bool {
        guard let sprite = visitors.sprite(id) else { return false }
        switch sprite.kind {
        case .gingerbread(caught: false):
            visitors.update(id, removeAfter: Self.caughtLeaves) { $0 = .gingerbread(caught: true) }
        case .cocoa(let left, gone: false):
            visitors.update(id, removeAfter: 0.5) { $0 = .cocoa(leftSide: left, gone: true) }
        case .sleigh(greeted: false):
            visitors.update(id) { $0 = .sleigh(greeted: true) }
        default:
            return false
        }
        return true
    }
}
