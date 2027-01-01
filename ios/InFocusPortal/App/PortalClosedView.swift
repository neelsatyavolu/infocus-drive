import SwiftUI

/// Shown over the whole app while the Portal is closed to this person. Everything it says comes
/// from the Portal (`PortalClosure`). It checks again at the reopening time, when the app becomes
/// active (`AppModel.becameActive`) and from the button.
struct PortalClosedView: View {
    let closure: PortalClosure
    @EnvironmentObject private var model: AppModel
    @State private var checking = false

    var body: some View {
        GeometryReader { page in
            ScrollView {
                notice
                    .frame(maxWidth: .infinity, minHeight: page.size.height) // centered, or from the top at large text sizes
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .brandBackground()
        .task(id: closure.reopensAt) { await checkWhenItReopens() }
    }

    private var notice: some View {
        VStack(spacing: 16) {
            Image(HarvestArt.wordmark)
                .resizable()
                .scaledToFit()
                .frame(height: 36)
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text(closure.title)
                .headline(.h3)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(closure.message)
                .font(.lexend(15))
                .foregroundStyle(Brand.secondary)
                .multilineTextAlignment(.center)
            if let reopens = closure.reopensLabel {
                VStack(spacing: 4) {
                    Text("Reopens").font(.small).foregroundStyle(Brand.secondary)
                    Text(reopens)
                        .font(.lexend(17, .semibold, relativeTo: .headline))
                        .foregroundStyle(Brand.foreground)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .card()
                .accessibilityElement(children: .combine)
            }
            Button(checking ? "Checking…" : "Check again") {
                Task {
                    checking = true
                    await model.checkReopened()
                    checking = false
                }
            }
            .buttonStyle(.brandPrimary)
            .disabled(checking)
            .padding(.top, 8)
            Button("Sign out", action: model.signOut)
                .buttonStyle(.brandSecondary)
        }
        .padding(Brand.gutter)
        .frame(maxWidth: 420)
    }

    private func checkWhenItReopens() async {
        guard let wait = closure.reopensAt?.timeIntervalSinceNow, wait > 0 else { return }
        // A few random seconds, so the whole class doesn't ask at the same moment.
        try? await Task.sleep(for: .seconds(wait + .random(in: 1...15)))
        guard !Task.isCancelled else { return }
        await model.checkReopened()
    }
}
