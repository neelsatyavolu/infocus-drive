import Foundation

/// Thanksgiving's tally (`POST api/thanksgiving`), the shared `SeasonTally` over the harvest kinds.
typealias HarvestTally = SeasonTally<HarvestKind>
/// One catch for the Thanksgiving leaderboard.
typealias HarvestCatch = SeasonCatch<HarvestKind>
/// `POST api/thanksgiving`'s body.
typealias HarvestBatch = SeasonBatch<HarvestKind>

extension SeasonTally where Kind == HarvestKind {
    /// Counts a giant turkey that walked in on its own (no tap, so no reaction time).
    func giantTurkey() {
        arrived(.giantTurkeys)
    }
}
