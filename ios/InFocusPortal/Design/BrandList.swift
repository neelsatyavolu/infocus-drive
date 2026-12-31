import SwiftUI

/// A `List` with the app's planes: card-colored rows on the page, close under the bar.
/// A row that sets its own background keeps it.
struct BrandList<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        List { Group { content }.listRowBackground(Brand.card) }
            .contentMargins(.top, 8, for: .scrollContent)
    }
}

/// A `Form` with the same planes.
struct BrandForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Brand.card) }
            .contentMargins(.top, 8, for: .scrollContent)
    }
}
