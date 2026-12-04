import Foundation

/// One news article fetched from Google News RSS.
struct Article: Identifiable, Hashable {
    /// The article link is unique per article, so it doubles as the id
    /// and as the key for the read/unread store.
    var id: String { link.absoluteString }
    let title: String
    let source: String
    let publishedAt: Date
    let link: URL
    let company: String

    var isExclusive: Bool {
        title.contains("[단독]")
    }
}
