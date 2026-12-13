import Foundation

/// The tab bar: Home · My package (students) or Groups (producers) · Calendar · Messages · More.
enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case home, work, calendar, messages, more

    var id: String { rawValue }

    /// Every tab, for every account (the App Review sample app included).
    static func visible(for user: PortalUser?) -> [AppTab] {
        allCases
    }

    func title(for user: PortalUser?) -> String {
        switch self {
        case .home: "Home"
        case .work: user?.isProducer == true ? "Groups" : "My package"
        case .calendar: "Calendar"
        case .messages: "Messages"
        case .more: "More"
        }
    }

    func systemImage(for user: PortalUser?) -> String {
        switch self {
        case .home: "house"
        case .work: user?.isProducer == true ? "person.3" : "film.stack"
        case .calendar: "calendar"
        case .messages: "bubble.left.and.bubble.right"
        case .more: "ellipsis.circle"
        }
    }
}
