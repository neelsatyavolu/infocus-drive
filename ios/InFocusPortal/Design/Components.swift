import SwiftUI

/// Card: raised surface, 1px line, 6px radius, no shadow.
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: Brand.radius))
            .overlay(RoundedRectangle(cornerRadius: Brand.radius).strokeBorder(Brand.line))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardBackground(padding: padding)) }

    /// The page background, edge to edge.
    func brandBackground() -> some View { background(Brand.background.ignoresSafeArea()) }
}

/// The page header plate (the web's `PageHeader`, DESIGN.md §10): a square Ink 2 plate with a
/// 4px InFocus Green strip along the bottom. An eyebrow with small status tags beside it, a
/// SemiBold title, at most one quiet line, and an optional trailing slot (a grade, one control).
struct Nameplate<Trailing: View>: View {
    let eyebrow: String
    let title: String
    var subtitle: String?
    /// Status tags shown next to the eyebrow (status is a tag, never a button).
    var status: [StatusTag] = []
    @ViewBuilder var trailing: Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    eyebrowRow
                    Text(title)
                        .headline(.h1, tracking: -0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .font(.small)
                            .foregroundStyle(Brand.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                trailing
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
            Rectangle().fill(Brand.fill).frame(height: 4)
        }
        .background(Brand.card)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var eyebrowRow: some View {
        if status.isEmpty {
            Eyebrow(eyebrow)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Eyebrow(eyebrow)
                    HStack(spacing: 6) { ForEach(Array(status.enumerated()), id: \.offset) { $0.element } }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow(eyebrow)
                    HStack(spacing: 6) { ForEach(Array(status.enumerated()), id: \.offset) { $0.element } }
                }
            }
        }
    }
}

extension Nameplate where Trailing == EmptyView {
    init(eyebrow: String, title: String, subtitle: String? = nil, status: [StatusTag] = []) {
        self.init(eyebrow: eyebrow, title: title, subtitle: subtitle, status: status) { EmptyView() }
    }
}

/// Section title row: eyebrow on the left, optional action on the right.
struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Eyebrow(title, color: Brand.muted)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.lexend(14, .medium, relativeTo: .subheadline))
                    .foregroundStyle(Brand.green)
                    .frame(minHeight: 44)
            }
        }
    }
}

/// Small status tag (DESIGN.md §10 badges). Never color alone: it carries a word.
struct StatusTag: View {
    enum Tone { case neutral, success, warning, danger }

    let text: String
    var tone: Tone = .neutral
    /// A small dot in the tag's color before the word (the web's `dot`), for "current" states.
    var dot = false

    var body: some View {
        HStack(spacing: 5) {
            if dot { Circle().fill(foreground).frame(width: 6, height: 6).accessibilityHidden(true) }
            Text(text.uppercased())
                .font(.lexend(11, .medium, relativeTo: .caption2))
                .tracking(1.2)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 8)
        .frame(minHeight: 20)
        .background(background, in: RoundedRectangle(cornerRadius: Brand.tagRadius))
    }

    private var foreground: Color {
        switch tone {
        case .neutral: Brand.secondary
        case .success: Brand.green
        case .warning: Brand.warning
        case .danger: Brand.danger
        }
    }

    private var background: Color {
        switch tone {
        case .neutral: Brand.raised
        case .success: Brand.greenTint
        case .warning: Brand.warningTint
        case .danger: Brand.dangerTint
        }
    }
}

/// An Ink tag with the one Record Red dot and LIVE in label style.
struct LiveTag: View {
    var label = "Live"

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Brand.recordRed).frame(width: 7, height: 7)
            Text(label.uppercased())
                .font(.lexend(11, .medium, relativeTo: .caption))
                .tracking(1.6)
                .foregroundStyle(Brand.onBrand)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Brand.ink, in: RoundedRectangle(cornerRadius: Brand.tagRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
