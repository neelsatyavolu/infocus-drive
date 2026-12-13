import SwiftUI

/// A titled panel (the web kit's `Panel`): a label-style title with optional status tags on the
/// left and one small action on the right, then the body. `accent` draws the square plate with a
/// 4px InFocus Green edge the web uses for "Where it stands".
struct Panel<Content: View>: View {
    let title: String
    var status: [StatusTag] = []
    var accent = false
    var actionTitle: String?
    var action: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Eyebrow(title, color: Brand.muted, size: 11)
                    .accessibilityAddTraits(.isHeader)
                ForEach(Array(status.enumerated()), id: \.offset) { $0.element }
                Spacer(minLength: 0)
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .font(.lexend(14, .medium, relativeTo: .subheadline))
                        .foregroundStyle(Brand.green)
                        .frame(minHeight: 32)
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: shape)
        .overlay(shape.strokeBorder(Brand.line))
        .overlay(alignment: .leading) {
            if accent { Rectangle().fill(Brand.fill).frame(width: 4) }
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: accent ? 0 : Brand.radius)
    }
}

/// Numbered steps down the page (the web kit's `StepList`): a square mono marker per step on a
/// connecting line, the title, and a state tag. Used for the Initial Cut approval path.
struct StepList: View {
    enum State: Hashable { case done, current, blocked, upcoming }

    struct Step: Hashable, Identifiable {
        let number: Int
        let title: String
        var detail: String?
        let state: State
        var tag: String?
        var tone: StatusTag.Tone = .neutral
        var id: Int { number }
    }

    let steps: [Step]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                row(step, last: index == steps.count - 1)
            }
        }
    }

    private func row(_ step: Step, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                marker(step)
                if !last { Rectangle().fill(Brand.line).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .frame(width: 24)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(step.title)
                        .font(.lexend(15, .semibold, relativeTo: .subheadline))
                        .foregroundStyle(step.state == .upcoming ? Brand.secondary : Brand.foreground)
                    Spacer(minLength: 0)
                    if let tag = step.tag { StatusTag(text: tag, tone: step.tone, dot: step.state == .current || step.state == .blocked) }
                }
                .frame(minHeight: 24)
                if let detail = step.detail {
                    Text(detail).font(.small).foregroundStyle(Brand.muted)
                }
            }
            .padding(.bottom, last ? 0 : 16)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText(step))
    }

    private func marker(_ step: Step) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: Brand.tagRadius)
                .fill(step.state == .done ? Brand.fill : Color.clear)
            RoundedRectangle(cornerRadius: Brand.tagRadius)
                .strokeBorder(borderColor(step.state), style: StrokeStyle(lineWidth: 1))
            if step.state == .done {
                Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Brand.onBrand)
            } else {
                Text("\(step.number)").font(.mono(12, .medium)).foregroundStyle(textColor(step.state))
            }
        }
        .frame(width: 24, height: 24)
    }

    private func borderColor(_ state: State) -> Color {
        switch state {
        case .done: Brand.fill
        case .current: Brand.green
        case .blocked: Brand.danger.opacity(0.7)
        case .upcoming: Brand.control.opacity(0.6)
        }
    }

    private func textColor(_ state: State) -> Color {
        switch state {
        case .done: Brand.onBrand
        case .current: Brand.green
        case .blocked: Brand.danger
        case .upcoming: Brand.muted
        }
    }

    private func accessibilityText(_ step: Step) -> String {
        let state = switch step.state {
        case .done: "done"
        case .current: "current"
        case .blocked: "sent back"
        case .upcoming: "upcoming"
        }
        return "Step \(step.number), \(state): \(step.title)\(step.tag.map { ", \($0)" } ?? "")"
    }
}

extension StepList.Step {
    /// One Initial Cut approval step; a current step with a Danger tag (sent back) is blocked.
    init(number: Int, title: String, current: Bool, done: Bool, tag: String?, tone: StatusTag.Tone) {
        let state: StepList.State = done ? .done : current ? (tone == .danger ? .blocked : .current) : .upcoming
        self.init(number: number, title: title, state: state, tag: tag, tone: tone)
    }
}

/// Actions that stay in reach at the bottom of a long screen (the web kit's `StickyActionBar`):
/// the page background, a 1px line on top, above the home indicator. A short status line can sit
/// over the buttons. Put at most one primary button in it, last.
struct StickyActionBar<Actions: View>: ViewModifier {
    var visible = true
    var status: String?
    @ViewBuilder var actions: Actions

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if visible {
                VStack(alignment: .leading, spacing: 8) {
                    if let status {
                        Text(status).font(.small).foregroundStyle(Brand.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    actions
                }
                .padding(.horizontal, Brand.gutter)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.background.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Rectangle().fill(Brand.line).frame(height: 1) }
            }
        }
    }
}

extension View {
    func stickyActionBar<Actions: View>(visible: Bool = true, status: String? = nil,
                                        @ViewBuilder _ actions: () -> Actions) -> some View {
        modifier(StickyActionBar(visible: visible, status: status, actions: actions))
    }
}
