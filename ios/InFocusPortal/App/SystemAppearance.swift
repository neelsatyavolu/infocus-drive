import UIKit

/// Lexend in the system bars and controls.
@MainActor
enum SystemAppearance {
    static func apply() {
        // Opaque and the page's color: no glass, no line.
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = Brand.uiBackground
        bar.shadowColor = .clear
        bar.titleTextAttributes = [.font: lexend(17, .semibold), .foregroundColor: Brand.uiText]
        bar.largeTitleTextAttributes = [.font: lexend(28, .semibold), .foregroundColor: Brand.uiText]
        UINavigationBar.appearance().standardAppearance = bar
        UINavigationBar.appearance().compactAppearance = bar
        UINavigationBar.appearance().scrollEdgeAppearance = bar

        UISegmentedControl.appearance().setTitleTextAttributes([.font: lexend(12, .medium)], for: .normal)
    }

    /// The bundled variable Lexend at a weight.
    static func lexend(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let descriptor = UIFontDescriptor(fontAttributes: [.family: "Lexend"])
            .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        let font = UIFont(descriptor: descriptor, size: size)
        return font.familyName == "Lexend" ? font : .systemFont(ofSize: size, weight: weight)
    }
}
