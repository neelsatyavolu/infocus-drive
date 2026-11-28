import SwiftUI

extension View {
    /// The Christmas counter at the top right of each tab (MainTabView): presents and treats caught
    /// on every device, shown from the first day even at 0; a tap opens the leaderboard on that tab.
    func seasonCounter(on tab: AppTab) -> some View { modifier(SeasonToolbarCounter(tab: tab)) }
}

private struct SeasonToolbarCounter: ViewModifier {
    let tab: AppTab
    @Environment(SessionStore.self) private var session
    @Environment(Router.self) private var router
    @State private var christmas = SeasonStore.christmas

    private var shows: Bool {
        christmas.isOn && session.user != nil && session.user?.sampleOnly == false
    }

    func body(content: Content) -> some View {
        content.toolbar {
            if shows {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        router.push(.seasonal(.christmasLeaderboard), on: tab)
                    } label: {
                        ChristmasCounterLabel(gifts: christmas.christmasGifts, treats: christmas.christmasTreats)
                    }
                    .accessibilityLabel("\(christmas.christmasGifts) presents and \(christmas.christmasTreats) treats caught. Open the Christmas leaderboard.")
                }
            }
        }
    }
}

/// "🎁 12  ☕ 3" in the top bar.
struct ChristmasCounterLabel: View {
    let gifts: Int
    let treats: Int

    var body: some View {
        HStack(spacing: 8) {
            item("gift.fill", gifts)
            item("mug.fill", treats)
        }
        .font(.mono(13, .medium))
        .monospacedDigit()
        .foregroundStyle(Brand.foreground)
        .fixedSize()
    }

    private func item(_ systemImage: String, _ count: Int) -> some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage).foregroundStyle(Brand.green).font(.system(size: 11))
            Text("\(count)")
        }
    }
}
