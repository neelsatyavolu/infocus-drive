import SwiftUI
import UIKit

extension View {
    /// On a pushed screen, the app's own back
    /// button, because the system one sits on glass.
    func brandBar(pushed: Bool = false) -> some View { modifier(BrandBar(pushed: pushed)) }

    /// A tab's first screen: its title at the leading edge, on the same line as its buttons.
    func brandRootBar(_ title: String) -> some View { modifier(BrandRootBar(title: title)) }

    /// For a screen whose page header already says its title: the bar keeps the name for VoiceOver
    /// and the back menu without printing it twice.
    func quietBarTitle() -> some View {
        toolbar {
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
    }

    /// Takes away the back button and the edge swipe, while leaving would lose work.
    func holdsBack(_ holds: Bool) -> some View { preference(key: HoldsBackKey.self, value: holds) }
}

private struct HoldsBackKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct BrandRootBar: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .quietBarTitle()
            .toolbar {
                BarItem(placement: .topBarLeading) {
                    Text(title)
                        .font(.custom("Lexend", fixedSize: 26).weight(.semibold))
                        .foregroundStyle(Brand.foreground)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.leading, 4)
                        .accessibilityAddTraits(.isHeader)
                }
            }
    }
}

private struct BrandBar: ViewModifier {
    let pushed: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var held = false

    func body(content: Content) -> some View {
        content
            .onPreferenceChange(HoldsBackKey.self) { value in Task { @MainActor in held = value } }
            .navigationBarBackButtonHidden(pushed)
            .background { if pushed { SwipeBack(held: held).frame(width: 0, height: 0) } }
            .toolbar {
                if pushed, !held {
                    BarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Brand.foreground)
                                .frame(width: 32, height: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Back")
                    }
                }
            }
    }
}

/// `ToolbarItem` without the system's glass behind it.
struct BarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    let content: Content

    init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) {
        self.placement = placement
        self.content = content()
    }

    var body: some ToolbarContent {
        if #available(iOS 26, *) {
            ToolbarItem(placement: placement) { styled }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { styled }
        }
    }

    private var styled: some View { HStack(spacing: 16) { content }.labelStyle(.iconOnly).font(.button).tint(Brand.foreground) }
}

/// Keeps the edge swipe working while the system back button is hidden.
private struct SwipeBack: UIViewControllerRepresentable {
    let held: Bool

    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ controller: Probe, context: Context) { controller.held = held }

    final class Probe: UIViewController, UIGestureRecognizerDelegate {
        var held = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            navigationController?.interactivePopGestureRecognizer?.delegate = self
            navigationController?.interactivePopGestureRecognizer?.isEnabled = true
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            !held && (navigationController?.viewControllers.count ?? 0) > 1
        }
    }
}
