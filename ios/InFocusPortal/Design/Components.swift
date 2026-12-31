import SwiftUI

/// Card: its own plane, 14pt radius, no outline or shadow.
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: Brand.cardRadius))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardBackground(padding: padding)) }

    /// The page background, edge to edge.
    func brandBackground() -> some View { background(Brand.background.ignoresSafeArea()) }
}

/// The page header (the web's `PageHeader`): a title right on the page, with a quiet line of context
/// and status above it, at most one line below, and an optional trailing slot (a grade, one control).
struct Nameplate<Trailing: View>: View {
    let eyebrow: String
    let title: String
    var subtitle: String?
    /// Status tags shown next to the eyebrow (status is a tag, never a button).
    var status: [StatusTag] = []
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                eyebrowRow
                Text(title)
                    .headline(.h1, tracking: -0.5)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle)
                        .font(.lexend(14, relativeTo: .subheadline))
                        .foregroundStyle(Brand.muted)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var eyebrowRow: some View {
        if status.isEmpty {
            if !eyebrow.isEmpty { Eyebrow(eyebrow) }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    if !eyebrow.isEmpty { Eyebrow(eyebrow) }
                    HStack(spacing: 6) { ForEach(Array(status.enumerated()), id: \.offset) { $0.element } }
                }
                VStack(alignment: .leading, spacing: 6) {
                    if !eyebrow.isEmpty { Eyebrow(eyebrow) }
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

/// Section title row: the title on the left, optional action on the right.
struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(title)
                .headline(.section, tracking: -0.2)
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

/// A state: a dot in the state's color, then a word in primary text. Never color alone.
struct StatusTag: View {
    enum Tone { case neutral, success, warning, danger }

    let text: String
    var tone: Tone = .neutral
    /// Kept for callers that mark the current step; every tag has its dot now.
    var dot = true

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 1.5 }
                .accessibilityHidden(true)
            Text(text)
                .font(.lexend(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Brand.foreground)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 20)
    }

    private var color: Color {
        switch tone {
        case .neutral: Brand.muted
        case .success: Brand.green
        case .warning: Brand.warning
        case .danger: Brand.danger
        }
    }
}

/// The one Record Red dot, then "Live".
struct LiveTag: View {
    var label = "Live"

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Brand.recordRed).frame(width: 7, height: 7)
            Text(label)
                .font(.lexend(13, .medium, relativeTo: .footnote))
                .foregroundStyle(Brand.foreground)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
