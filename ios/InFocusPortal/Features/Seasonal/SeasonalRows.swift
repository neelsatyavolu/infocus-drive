import SwiftUI

/// Settings → Appearance while a season is on: its theme and extras, on this iPhone. Nov 28–30 both
/// Thanksgiving's and Christmas's show, so turning Christmas off brings Thanksgiving back.
struct SeasonalAppearanceRows: View {
    @State private var harvest = HarvestSeasonStore.shared
    @State private var christmas = SeasonStore.christmas
    @State private var halloween = SeasonStore.halloween
    @State private var extras = HolidayExtras.shared

    var body: some View {
        if christmas.isSeason {
            Toggle(isOn: Binding(get: { !christmas.themeOff }, set: { christmas.themeOff = !$0 })) {
                Text("Christmas")
                Text("Lights, snow and visitors through Dec 31. \(christmasCaught).")
            }
            .tint(Brand.fill)
            Toggle("Falling snow", isOn: Binding(get: { !christmas.snowOff }, set: { christmas.snowOff = !$0 }))
                .tint(Brand.fill)
                .disabled(christmas.themeOff || extras.off)
            Toggle(isOn: Binding(get: { !christmas.visitorsOff }, set: { christmas.visitorsOff = !$0 })) {
                Text("Visitors")
                Text("Presents, gingerbread, cocoa and the sleigh crossing the screen. Lights and snow stay.")
            }
            .tint(Brand.fill)
            .disabled(christmas.themeOff || extras.off)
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
        if christmas.isSeason || harvest.isSeason || halloween.isSeason {
            Toggle(isOn: Binding(get: { !extras.off }, set: { extras.off = !$0 })) {
                Text("Holiday extras")
                Text("Off hides the season's visitors, decorations, welcome and giant turkey but keeps its colors. One switch for every holiday.")
            }
            .tint(Brand.fill)
        }
    }

    private var christmasCaught: String {
        let gifts = christmas.christmasGifts, treats = christmas.christmasTreats
        return "\(gifts) \(gifts == 1 ? "present" : "presents"), \(treats) \(treats == 1 ? "treat" : "treats")"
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
