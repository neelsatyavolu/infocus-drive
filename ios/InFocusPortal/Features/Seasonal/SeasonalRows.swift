import SwiftUI

/// Settings → Appearance while a season is on: its theme and extras, on this iPhone. Nov 29–30 both
/// Thanksgiving's and Christmas's show, so turning Christmas off brings Thanksgiving back.
struct SeasonalAppearanceRows: View {
    @State private var harvest = HarvestSeasonStore.shared
    @State private var christmas = SeasonStore.christmas
    @State private var halloween = SeasonStore.halloween

    var body: some View {
        if christmas.isSeason {
            Toggle("Christmas theme", isOn: Binding(get: { !christmas.themeOff }, set: { christmas.themeOff = !$0 }))
                .tint(Brand.fill)
            Toggle("Falling snow", isOn: Binding(get: { !christmas.snowOff }, set: { christmas.snowOff = !$0 }))
                .tint(Brand.fill)
                .disabled(christmas.themeOff)
        }
        if harvest.isSeason {
            Toggle("Thanksgiving theme", isOn: Binding(get: { !harvest.themeOff }, set: { harvest.themeOff = !$0 }))
                .tint(Brand.fill)
            Toggle("Giant turkey", isOn: Binding(get: { !harvest.turkeyOff }, set: { harvest.turkeyOff = !$0 }))
                .tint(Brand.fill)
                .disabled(harvest.themeOff)
        }
        if halloween.isSeason {
            Toggle("Halloween theme", isOn: Binding(get: { !halloween.themeOff }, set: { halloween.themeOff = !$0 }))
                .tint(Brand.fill)
        }
    }
}

/// More → Class → Leaderboard: the board of the season that's on (Thanksgiving or Christmas). The
/// section is already hidden for the App Review sample account; this checks again so it never
/// reaches the Portal's leaderboard routes.
struct SeasonalLeaderboardRow: View {
    @Environment(SessionStore.self) private var session
    @State private var harvest = HarvestSeasonStore.shared
    @State private var christmas = SeasonStore.christmas

    var body: some View {
        if session.user?.sampleOnly == false {
            if harvest.isOn {
                NavigationLink(value: Route.seasonal(.leaderboard)) {
                    Label("Leaderboard", systemImage: "trophy")
                }
            } else if christmas.isOn {
                NavigationLink(value: Route.seasonal(.christmasLeaderboard)) {
                    Label("Leaderboard", systemImage: "trophy")
                }
            }
        }
    }
}
