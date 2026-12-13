import UIKit

/// Lexend in the system bars and lists (the bars themselves stay system glass).
@MainActor
enum SystemAppearance {
    static func apply() {
        let bar = UINavigationBar.appearance()
        bar.titleTextAttributes = [.font: lexend(17, .semibold), .foregroundColor: Brand.uiText]
        bar.largeTitleTextAttributes = [.font: lexend(32, .semibold), .foregroundColor: Brand.uiText]

        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        // Like the Portal's phone tab bar: muted items, the selected one in green.
        let muted = UIColor.dynamic(dark: UIColor(hex: 0xA3ABA6), light: UIColor(hex: 0x535A55))
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = muted
            item.normal.titleTextAttributes = [.font: lexend(11, .medium), .foregroundColor: muted]
            item.selected.iconColor = Brand.uiGreen
            item.selected.titleTextAttributes = [.font: lexend(11, .medium), .foregroundColor: Brand.uiGreen]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        UISegmentedControl.appearance().setTitleTextAttributes([.font: lexend(13, .medium)], for: .normal)
    }

    /// The bundled variable Lexend at a weight.
    static func lexend(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let descriptor = UIFontDescriptor(fontAttributes: [.family: "Lexend"])
            .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        let font = UIFont(descriptor: descriptor, size: size)
        return font.familyName == "Lexend" ? font : .systemFont(ofSize: size, weight: weight)
    }
}
