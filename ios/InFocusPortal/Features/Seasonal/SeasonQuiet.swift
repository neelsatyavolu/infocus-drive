import SwiftUI

/// Holiday decor steps aside while a video is on screen: no snow, lights or visitors over someone
/// watching footage or a cut. A count, not a flag, so a player pushed over another keeps it quiet
/// until both are gone. Not saved: the decor comes back as soon as the last player leaves.
@MainActor @Observable
final class SeasonQuiet {
    static let shared = SeasonQuiet()
    private(set) var players = 0

    var isQuiet: Bool { players > 0 }

    func enter() { players += 1 }
    func leave() { players = max(0, players - 1) }
}

private struct QuietsSeasonDecor: ViewModifier {
    @State private var entered = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !entered else { return }
                entered = true
                SeasonQuiet.shared.enter()
            }
            .onDisappear {
                guard entered else { return }
                entered = false
                SeasonQuiet.shared.leave()
            }
    }
}

extension View {
    /// Hides the holiday layer (snow, lights, visitors) while this video player is on screen.
    func quietsSeasonDecor() -> some View { modifier(QuietsSeasonDecor()) }
}
