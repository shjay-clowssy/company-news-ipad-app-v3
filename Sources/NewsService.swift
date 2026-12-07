import Foundation

/// Fetches one company's news from the Google News RSS search feed
/// and parses it with Foundation's XMLParser. No third-party code.
enum NewsService {
    static func fetchArticles(for company: String) async throws -> [Article] {
        // The plain company-name feed is ranked by relevance, not by date,
        // and is capped at 100 items — fresh articles can be pushed out of it.
        // So also fetch a "last 7 days" feed, which does surface them, and merge.
        // The recent feed loosens matching, so keep only items whose title
        // actually contains the company name.
        let main = try await fetchFeed(query: company, company: company)
        var recent: [Article] = []
        if let recentFeed = try? await fetchFeed(query: company + " when:7d", company: company) {
            recent = recentFeed.filter { $0.title.contains(company) }
        }
        var seen = Set<String>()
        return (main + recent).filter { seen.insert($0.id).inserted }
    }

    private static func fetchFeed(query: String, company: String) async throws -> [Article] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "news.google.com"
        components.path = "/rss/search"
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "hl", value: "ko"),
            URLQueryItem(name: "gl", value: "KR"),
            URLQueryItem(name: "ceid", value: "KR:ko")
        ]
        guard let url = components.url else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPad; CPU OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
                         forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }

        let parser = RSSParser(company: company)
        return parser.parse(data: data)
    }
}

/// Minimal RSS 2.0 parser for Google News feeds.
/// Items carry: title, link, pubDate and a <source> element with the outlet name.
final class RSSParser: NSObject, XMLParserDelegate {
    private let company: String
    private var articles: [Article] = []

    private var currentElement = ""
    private var currentText = ""
    private var itemTitle = ""
    private var itemLink = ""
    private var itemPubDate = ""
    private var itemSource = ""
    private var insideItem = false

    init(company: String) {
        self.company = company
        super.init()
    }

    func parse(data: Data) -> [Article] {
        articles = []
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
        return articles
    }

    // MARK: - XMLParserDelegate

    func parser(_ parser: XMLParser,
                didStartElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName
        currentText = ""
        if elementName == "item" {
            insideItem = true
            itemTitle = ""
            itemLink = ""
            itemPubDate = ""
            itemSource = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideItem else { return }
        currentText += string
    }

    func parser(_ parser: XMLParser,
                didEndElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?) {
        guard insideItem else { return }
        let text = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch elementName {
        case "title":
            itemTitle = text
        case "link":
            itemLink = text
        case "pubDate":
            itemPubDate = text
        case "source":
            itemSource = text
        case "item":
            finishItem()
            insideItem = false
        default:
            break
        }
        currentText = ""
    }

    // MARK: - Helpers

    private func finishItem() {
        guard let url = URL(string: itemLink), !itemTitle.isEmpty else { return }
        var title = itemTitle
        // Google News titles often end with " - <outlet>"; drop that suffix
        // when the outlet is also shown separately.
        if !itemSource.isEmpty {
            let suffix = " - \(itemSource)"
            if title.hasSuffix(suffix) {
                title = String(title.dropLast(suffix.count))
            }
        }
        let date = Self.parseDate(itemPubDate) ?? Date.distantPast
        articles.append(Article(title: title,
                                source: itemSource,
                                publishedAt: date,
                                link: url,
                                company: company))
    }

    private static func parseDate(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = formatter.date(from: raw) {
            return date
        }
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return formatter.date(from: raw)
    }
}
