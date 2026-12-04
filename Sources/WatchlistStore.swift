import Foundation

/// Stores the company watchlist and the set of read article ids.
/// Both live in UserDefaults so they survive app restarts.
final class WatchlistStore: ObservableObject {
    @Published var companies: [String] {
        didSet {
            UserDefaults.standard.set(companies, forKey: Self.companiesKey)
        }
    }

    @Published private(set) var readIDs: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(readIDs), forKey: Self.readIDsKey)
        }
    }

    private static let companiesKey = "watchlist.companies"
    private static let readIDsKey = "watchlist.readIDs"

    static let defaultCompanies: [String] = [
        "유진테크놀로지",
        "러셀로보틱스",
        "미스터블루",
        "에어레인",
        "디에스리퀴드",
        "메가존클라우드",
        "피앤피",
        "아이디어허브",
        "이연제약",
        "피지티",
        "압타바이오"
    ]

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: Self.companiesKey) {
            companies = saved
        } else {
            companies = Self.defaultCompanies
        }
        let savedRead = UserDefaults.standard.stringArray(forKey: Self.readIDsKey) ?? []
        readIDs = Set(savedRead)
    }

    func addCompany(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !companies.contains(trimmed) else { return }
        companies.append(trimmed)
    }

    func removeCompany(at offsets: IndexSet) {
        companies.remove(atOffsets: offsets)
    }

    func removeCompany(_ name: String) {
        companies.removeAll { $0 == name }
    }

    func isRead(_ article: Article) -> Bool {
        readIDs.contains(article.id)
    }

    func markRead(_ article: Article) {
        readIDs.insert(article.id)
    }
}
