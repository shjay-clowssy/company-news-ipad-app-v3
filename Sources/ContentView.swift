import SwiftUI
import WebKit

struct ContentView: View {
    @EnvironmentObject private var store: WatchlistStore
    @StateObject private var viewModel = NewsViewModel()

    var body: some View {
        TabView {
            FeedView(viewModel: viewModel)
                .tabItem {
                    Label("전체 뉴스", systemImage: "newspaper")
                }

            ManageCompaniesView(viewModel: viewModel)
                .tabItem {
                    Label("기업 관리", systemImage: "building.2")
                }
        }
        .task {
            await viewModel.refresh(companies: store.companies)
        }
    }
}

// MARK: - Feed

struct FeedView: View {
    @EnvironmentObject private var store: WatchlistStore
    @ObservedObject var viewModel: NewsViewModel

    @State private var selectedCompany: String?
    @State private var selectedArticle: Article?

    private var filtered: [Article] {
        viewModel.articles.filter { article in
            if let selectedCompany, article.company != selectedCompany { return false }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                companyChips
                content
            }
            .navigationTitle("관심 기업 뉴스")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await viewModel.refresh(companies: store.companies) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let lastUpdated = viewModel.lastUpdated {
                    Text("마지막 업데이트: \(lastUpdated.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(.bar)
                }
            }
            .alert("알림", isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { if !$0 { viewModel.errorMessage = nil } }
            )) {
                Button("확인", role: .cancel) { viewModel.errorMessage = nil }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .fullScreenCover(item: $selectedArticle) { article in
                ArticleReaderView(url: article.link)
            }
        }
    }

    private var companyChips: some View {
        FlowLayout(spacing: 8) {
            chip(title: "전체", isSelected: selectedCompany == nil) {
                selectedCompany = nil
            }
            ForEach(store.companies.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { company in
                chip(title: company, isSelected: selectedCompany == company) {
                    selectedCompany = (selectedCompany == company) ? nil : company
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    private func chip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? Color.accentColor : Color.secondary.opacity(0.15),
                            in: Capsule())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading && viewModel.articles.isEmpty {
            ProgressView("뉴스를 불러오는 중…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if filtered.isEmpty {
            ContentUnavailableView(
                "표시할 기사가 없습니다",
                systemImage: "newspaper.slash",
                description: Text("새로고침하면 최신 기사를 다시 가져옵니다.")
            )
        } else {
            List {
                ForEach(filtered) { article in
                    articleRow(article)
                }
            }
            .listStyle(.plain)
            .refreshable {
                await viewModel.refresh(companies: store.companies)
            }
        }
    }

    private func articleRow(_ article: Article) -> some View {
        Button {
            store.markRead(article)
            selectedArticle = article
        } label: {
            ArticleRow(article: article, isRead: store.isRead(article))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Article row

struct ArticleRow: View {
    let article: Article
    let isRead: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(article.company)
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Spacer()
                if isRead {
                    Text("읽음")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Text(article.title)
                .font(.body.weight(isRead ? .regular : .semibold))
                .foregroundStyle(isRead ? .secondary : .primary)
                .multilineTextAlignment(.leading)
            HStack(spacing: 8) {
                if !article.source.isEmpty {
                    Text(article.source)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(article.publishedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

// MARK: - Manage companies

struct ManageCompaniesView: View {
    @EnvironmentObject private var store: WatchlistStore
    @ObservedObject var viewModel: NewsViewModel
    @State private var newCompany = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("기업 이름 입력", text: $newCompany)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("추가") {
                            let name = newCompany.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !name.isEmpty else { return }
                            store.addCompany(name)
                            newCompany = ""
                            Task { await viewModel.fetchOne(company: name) }
                        }
                        .disabled(newCompany.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                } header: {
                    Text("기업 추가")
                } footer: {
                    Text("추가하면 그 기업의 최신 기사를 바로 가져옵니다.")
                }

                Section {
                    ForEach(store.companies, id: \.self) { company in
                        Text(company)
                    }
                    .onDelete { offsets in
                        let removed = offsets.map { store.companies[$0] }
                        store.removeCompany(at: offsets)
                        for name in removed {
                            viewModel.removeArticles(for: name)
                        }
                    }
                } header: {
                    Text("관심 기업 \(store.companies.count)개")
                } footer: {
                    Text("왼쪽으로 밀면 삭제할 수 있습니다. 목록은 자동으로 저장됩니다.")
                }
            }
            .navigationTitle("기업 관리")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
    }
}

// MARK: - Article web view (mobile user agent so PC-version news sites serve their mobile layout)

struct ArticleReaderView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ArticleWebView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("닫기") { dismiss() }
                    }
                }
        }
    }
}

struct ArticleWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        // Force the mobile Safari user agent: news sites that would otherwise
        // serve a narrow desktop (PC) page then serve their full-width mobile page.
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}

// MARK: - Wrapping layout (chips flow onto the next line instead of scrolling sideways)

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
