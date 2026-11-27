import SwiftUI

/// A season's once-a-year welcome (the web's christmas-welcome.tsx / halloween-welcome.tsx, for a
/// phone): what the theme does and where to turn it off. Thanksgiving keeps `ThanksgivingWelcome`.
struct SeasonWelcome<Art: View>: View {
    let title: String
    let subtitle: String
    let items: [(String, String)]
    let footer: String
    let primary: String
    let close: () -> Void
    var secondary: (title: String, action: () -> Void)?
    @ViewBuilder let art: () -> Art

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) { art() }
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).headline(.h1)
                    Text(subtitle)
                        .font(.bodyText)
                        .foregroundStyle(Brand.secondary)
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(items, id: \.0) { title, detail in
                        (Text(title).font(.lexend(15, .semibold)).foregroundColor(Brand.foreground)
                            + Text(" ") + Text(detail).font(.lexend(15)).foregroundColor(Brand.secondary))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text(footer)
                    .font(.small)
                    .foregroundStyle(Brand.muted)
                VStack(spacing: 10) {
                    Button(primary, action: close).buttonStyle(.brandPrimary)
                    if let secondary {
                        Button(secondary.title, action: secondary.action).buttonStyle(.brandSecondary)
                    }
                }
                .padding(.top, 4)
            }
            .padding(24)
        }
        .brandBackground()
    }
}

/// From Nov 29 the first time each year (components/christmas/christmas-welcome.tsx).
struct ChristmasWelcome: View {
    let openLeaderboard: () -> Void
    let close: () -> Void

    static let whatHappens: [(String, String)] = [
        ("Home is decorated.", "A string of lights along the top and gentle snow."),
        ("Visitors drop by.", "Presents float down, a gingerbread man runs along the bottom and cocoa turns up at the edges. Tap to catch, chase and sip; the Portal keeps count."),
        ("Look up.", "Santa's sleigh flies over now and then. Wave at him (tap) and see what happens. Shooting stars are rarer, and worth five."),
        ("Climb the board.", "Presents, gingerbread men, cocoa and shooting stars count on the class leaderboard (More → Leaderboard). Whoever is #1 when the contest closes wins a free extension day for their package group."),
        ("Work still works.", "Everything under the visitors stays tappable, and they only visit Home.")
    ]

    var body: some View {
        SeasonWelcome(title: "Merry Christmas from InFocus",
                      subtitle: "Through December 31, InFocus Portal is dressed for the holidays.",
                      items: Self.whatHappens,
                      footer: "Too much? Turn the colors or the snow off in Settings → Appearance.",
                      primary: "Deck the halls",
                      close: close,
                      secondary: ("See the leaderboard", openLeaderboard)) {
            GiftArt(variant: 0).frame(width: 44, height: 44).rotationEffect(.degrees(-10))
            GingerbreadArt(stride: 0.4).frame(width: 46, height: 58)
            CocoaArt().frame(width: 48, height: 48)
        }
    }
}

/// From Oct 15 the first time each year (components/halloween/halloween-welcome.tsx).
struct HalloweenWelcome: View {
    let close: () -> Void

    static let whatHappens: [(String, String)] = [
        ("Visitors wander in.", "Pumpkins, candy, bats, a black cat and a ghost turn up on Home. Tap them: smash pumpkins, catch candy."),
        ("The Portal keeps count.", "Your pumpkins and candy are saved to your account, so the Portal on the web shows the same totals."),
        ("Work still works.", "Everything under the visitors stays tappable, and they only visit Home.")
    ]

    var body: some View {
        SeasonWelcome(title: "Happy Halloween from InFocus",
                      subtitle: "Through October 31, InFocus Portal is haunted.",
                      items: Self.whatHappens,
                      footer: "Too much? Turn the colors off in Settings → Appearance.",
                      primary: "Bring it on",
                      close: close) {
            PumpkinArt().frame(width: 52, height: 46)
            GhostArt().frame(width: 40, height: 48)
            CandyArt(variant: 0).frame(width: 44, height: 22).rotationEffect(.degrees(-20))
        }
    }
}
