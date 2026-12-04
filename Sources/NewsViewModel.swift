import Foundation

/// Holds every fetched article and drives refreshes.
@MainActor
final class NewsViewModel: ObservableObject {
    @Published private(set) var articles: [Article] = []
    @Published private(set) var isLoading = false
    @Published private(set) var lastUpdated: Date?
    @Published var errorMessage: String?

    /// Links seen in earlier refreshes, used to spot brand-new [단독] items.
    private var knownIDs: Set<String> = []
    /// Ids of [단독] articles that first appeared in the latest refresh.
    @Published private(set) var freshExclusiveIDs: Set<String> = []

    /// Fetch all companies in parallel, merge, de-duplicate, sort newest first.
    func refresh(companies: [String]) async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        var fetched: [Article] = []
        var failedCount = 0
        await withTaskGroup(of: [Article]?.self) { group in
            for company in companies {
                group.addTask {
                    do {
                        return try await NewsService.fetchArticles(for: company)
                    } catch {
                        return nil
                    }
                }
            }
            for await result in group {
                if let result {
                    fetched.append(contentsOf: result)
                } else {
                    failedCount += 1
                }
            }
        }

        var seen = Set<String>()
        let merged = fetched
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.publishedAt > $1.publishedAt }

        if !knownIDs.isEmpty {
            freshExclusiveIDs = Set(merged.filter { $0.isExclusive && !knownIDs.contains($0.id) }.map(\.id))
        }
        knownIDs.formUnion(merged.map(\.id))
        articles = merged
        lastUpdated = Date()
        if failedCount > 0 && merged.isEmpty {
            errorMessage = "뉴스를 가져오지 못했습니다. 네트워크 연결을 확인하고 다시 시도해 주세요."
        }
    }

    /// Fetch just one company (used right after it is added) and merge in.
    func fetchOne(company: String) async {
        do {
            let newOnes = try await NewsService.fetchArticles(for: company)
            var seen = Set(articles.map(\.id))
            let merged = articles + newOnes.filter { seen.insert($0.id).inserted }
            articles = merged.sorted { $0.publishedAt > $1.publishedAt }
            knownIDs.formUnion(newOnes.map(\.id))
            lastUpdated = Date()
        } catch {
            errorMessage = "'\(company)' 뉴스를 가져오지 못했습니다."
        }
    }

    func removeArticles(for company: String) {
        articles.removeAll { $0.company == company }
    }
}
