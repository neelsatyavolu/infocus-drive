import Foundation
import Observation
import SwiftUI
import UIKit

/// One visitor on screen in a season's Home layer. `Kind` is the season's own visitor type.
struct SeasonSprite<Kind: Equatable>: Identifiable, Equatable {
    let id: Int
    var kind: Kind
    let bornAt: Date
    /// Seconds on screen.
    let duration: TimeInterval
    /// Across the screen (0–1 of the width), for falling things.
    var x: CGFloat = 0
    /// Down the screen (0–1 of the height), for things that sit or fly at a height.
    var y: CGFloat = 0
    /// How far it sways (points), for falling things.
    var sway: CGFloat = 0
    /// Travels right to left.
    var rightToLeft = false

    /// 0 when it appeared, 1 when it leaves.
    func progress(at now: Date) -> Double {
        min(max(now.timeIntervalSince(bornAt) / duration, 0), 1)
    }

    func age(at now: Date) -> TimeInterval { now.timeIntervalSince(bornAt) }
}

/// "+1" where something was caught; drifts up and fades.
struct SeasonCheer: Identifiable, Equatable {
    let id: Int
    let text: String
    let point: CGPoint
    let bornAt: Date
    static let lasts: TimeInterval = 1.2
}

/// What every season's visitors share (the Harvest game's pattern, components/*/…-goodies.tsx):
/// a schedule (first visit, then one every so often), the sprites on screen, the "+1" cheers, a
/// short note at the top, and timers that all stop together when Home goes away.
@MainActor @Observable
final class SeasonVisitors<Kind: Equatable> {
    private(set) var sprites: [SeasonSprite<Kind>] = []
    private(set) var cheers: [SeasonCheer] = []
    /// A short line at the top (a wish, a milestone).
    private(set) var note: String?

    private var nextId = 0
    private var schedule: Task<Void, Never>?
    /// Pending removals and staggered spawns, by key, so stopping cancels them all.
    private var timers: [Int: Task<Void, Never>] = [:]
    private var nextTimer = 0

    var isEmpty: Bool { sprites.isEmpty && cheers.isEmpty }

    /// Calls `visit` after `first` seconds, then every `every` seconds, until `stop()`.
    func start(first: TimeInterval, every: ClosedRange<TimeInterval>, visit: @escaping @MainActor () -> Void) {
        guard schedule == nil else { return }
        schedule = Task {
            await harvestSleep(first)
            while !Task.isCancelled {
                visit()
                await harvestSleep(.random(in: every))
            }
        }
    }

    func stop() {
        schedule?.cancel()
        schedule = nil
        timers.values.forEach { $0.cancel() }
        timers = [:]
        sprites = []
        cheers = []
        note = nil
    }

    @discardableResult
    func spawn(_ kind: Kind, duration: TimeInterval, x: CGFloat = 0, y: CGFloat = 0, sway: CGFloat = 0,
               rightToLeft: Bool = false, now: Date = Date()) -> Int {
        nextId += 1
        let id = nextId
        sprites.append(SeasonSprite(id: id, kind: kind, bornAt: now, duration: duration, x: x, y: y, sway: sway,
                                    rightToLeft: rightToLeft))
        later(duration + 0.1) { [weak self] in self?.remove(id) }
        return id
    }

    func remove(_ id: Int) {
        sprites.removeAll { $0.id == id }
    }

    /// Changes a sprite on screen (caught, greeted); `removeAfter` takes it away a little later.
    func update(_ id: Int, removeAfter: TimeInterval? = nil, _ change: (inout Kind) -> Void) {
        guard let index = sprites.firstIndex(where: { $0.id == id }) else { return }
        change(&sprites[index].kind)
        if let removeAfter { later(removeAfter) { [weak self] in self?.remove(id) } }
    }

    func sprite(_ id: Int) -> SeasonSprite<Kind>? { sprites.first { $0.id == id } }

    func count(where match: (Kind) -> Bool) -> Int { sprites.filter { match($0.kind) }.count }

    func cheer(_ text: String, at point: CGPoint, now: Date = Date()) {
        nextId += 1
        let id = nextId
        cheers.append(SeasonCheer(id: id, text: text, point: point, bornAt: now))
        later(SeasonCheer.lasts) { [weak self] in self?.cheers.removeAll { $0.id == id } }
    }

    func show(_ text: String) {
        note = text
        later(3) { [weak self] in
            if self?.note == text { self?.note = nil }
        }
    }

    func later(_ seconds: TimeInterval, _ run: @escaping @MainActor () -> Void) {
        nextTimer += 1
        let key = nextTimer
        timers[key] = Task { [weak self] in
            await harvestSleep(seconds)
            guard !Task.isCancelled else { return }
            self?.timers[key] = nil
            run()
        }
    }

    /// Picks a visitor by the web's weights; `roll` is 0..<1.
    static func pick<V>(_ roll: Double, _ weights: [(V, Double)]) -> V {
        var left = roll * weights.reduce(0) { $0 + $1.1 }
        for (visitor, weight) in weights {
            left -= weight
            if left < 0 { return visitor }
        }
        return weights[0].0
    }
}

/// A visitor that takes taps in a 44pt-or-bigger box around where it's drawn.
struct Catchable<Art: View>: View {
    let point: CGPoint
    var size = CGSize(width: 48, height: 48)
    let label: String
    let hit: () -> Void
    @ViewBuilder let art: () -> Art

    var body: some View {
        art()
            .frame(width: max(44, size.width), height: max(44, size.height))
            .contentShape(Rectangle())
            .onTapGesture(perform: hit)
            .position(point)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { hit() }
    }
}

/// The cheers and the note, drawn the same way in every season.
struct SeasonCheersView: View {
    let cheers: [SeasonCheer]
    let now: Date
    let size: CGSize

    var body: some View {
        ForEach(cheers) { cheer in
            let t = min(1, max(0, now.timeIntervalSince(cheer.bornAt) / SeasonCheer.lasts))
            Text(cheer.text)
                .font(.lexend(14, .semibold))
                .foregroundStyle(Brand.onPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Brand.primary, in: Capsule())
                .fixedSize()
                .position(x: min(max(cheer.point.x, 70), size.width - 70), y: cheer.point.y - 24 - t * 30)
                .opacity(1 - t)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

struct SeasonNoteView: View {
    let note: String?

    var body: some View {
        if let note {
            Text(note)
                .font(.lexend(14, .medium))
                .foregroundStyle(Brand.foreground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Brand.card, in: RoundedRectangle(cornerRadius: Brand.radius))
                .overlay(RoundedRectangle(cornerRadius: Brand.radius).stroke(Brand.green))
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

/// The little tally at the top right of Home: icon and count for each, a button to `open`.
struct SeasonCounter: View {
    struct Item: Hashable {
        let systemImage: String
        let count: Int
    }

    let items: [Item]
    let accessibilityText: String
    let open: (() -> Void)?

    var body: some View {
        if items.contains(where: { $0.count > 0 }) {
            let label = HStack(spacing: 8) {
                ForEach(items, id: \.self) { item in
                    HStack(spacing: 3) {
                        Image(systemName: item.systemImage).foregroundStyle(Brand.green).font(.system(size: 11))
                        Text("\(item.count)")
                    }
                }
            }
            .font(.mono(13, .medium))
            .monospacedDigit()
            .foregroundStyle(Brand.foreground)
            .padding(.horizontal, 10)
            .frame(minHeight: 32)
            .background(Brand.card.opacity(0.92), in: Capsule())
            .overlay(Capsule().stroke(Brand.line))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            if let open {
                Button(action: open) { label }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityText)
            } else {
                label
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilityText)
            }
        }
    }
}

@MainActor
enum SeasonHaptics {
    static func catchOne() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func soft() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
    static func heavy() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}
