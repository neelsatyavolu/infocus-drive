import SwiftUI

/// The main button: black in light, Soft White in dark. One per view, labeled with a verb.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.button)
            .foregroundStyle(Brand.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(Brand.primary, in: RoundedRectangle(cornerRadius: Brand.radius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(Rectangle())
    }
}

/// A quiet fill, no outline.
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Brand.foreground
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.button)
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 16)
            .background(configuration.isPressed ? Brand.quietPressed : Brand.quiet,
                        in: RoundedRectangle(cornerRadius: Brand.radius))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(Rectangle())
    }
}

/// Text-only button for quiet actions ("Not now").
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.lexend(15, .medium))
            .foregroundStyle(Brand.muted)
            .frame(maxWidth: .infinity, minHeight: 44)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

/// Quiet destructive: Danger text on a quiet fill. The filled Danger button is only
/// for the final "are you sure?" step, which a confirmation dialog provides.
struct QuietDestructiveButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.button)
            .foregroundStyle(Brand.danger)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(configuration.isPressed ? Brand.dangerTint : Brand.quiet,
                        in: RoundedRectangle(cornerRadius: Brand.radius))
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var brandPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var brandSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var brandQuiet: QuietButtonStyle { QuietButtonStyle() }
}

/// A round filter chip: the main button's color when selected, a quiet fill otherwise.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.lexend(14, .medium, relativeTo: .subheadline))
                .chipSurface(selected: selected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    /// The look of a round chip, for chips whose label is more than a word.
    func chipSurface(selected: Bool) -> some View {
        foregroundStyle(selected ? Brand.onPrimary : Brand.secondary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(selected ? Brand.primary : Brand.quiet, in: Capsule())
            .padding(.vertical, 4) // a 44pt touch target
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.15), value: selected)
    }
}
