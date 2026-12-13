import SwiftUI

struct GitHubRepositoriesView: View {
    let coordinator: AppCoordinator

    private enum Scope: String, CaseIterable {
        case library = "Your Access"
        case search = "Search GitHub"
    }

    private enum Page {
        case create
        case overview(GitHubRepositorySummary, details: GitHubRepositoryService.Details? = nil)
        case settings(GitHubRepositoryService.Details)

        var title: String {
            switch self {
            case .create: "New Repository"
            case .overview(let repository, _): repository.name
            case .settings: "Repository Settings"
            }
        }
    }

    private struct SearchRequest: Equatable {
        let id = UUID()
        let query: String
        let page: Int
    }

    private struct SearchResults {
        let repositories: [GitHubRepositorySummary]
        let totalCount: Int
        let incomplete: Bool
        let nextPage: Int?
    }

    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var scope: Scope = .library
    @State private var selection: Int64?
    @State private var page: Page?
    @State private var creatingRepository = false
    @State private var savingSettings = false
    @State private var repositoryNotice: String?
    @State private var deletedRepositoryIDs: Set<Int64> = []
    @State private var library: GitHubRepositoryService.Library?
    @State private var libraryAttempt = UUID()
    @State private var libraryLoading = true
    @State private var libraryError: GitHubRepositoryError?
    @State private var libraryQuery = ""
    @State private var owner: String?
    @State private var visibility: GitHubRepositoryVisibility?

    @State private var githubQuery = ""
    @State private var searchRequest: SearchRequest?
    @State private var searchResults: SearchResults?
    @State private var searchLoading = false
    @State private var searchError: GitHubRepositoryError?
    @State private var failedSearchPage: Int?

    private let service = GitHubRepositoryService()

    private var rows: [GitHubRepositorySummary] {
        if scope == .search { return searchResults?.repositories ?? [] }
        let query = libraryQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return (library?.repositories ?? []).filter { repository in
            (owner == nil || owner == repository.owner) &&
                (visibility == nil || visibility == repository.displayVisibility) &&
                (query.isEmpty || repository.matches(query))
        }
    }

    private var ownerOptions: [String] {
        guard let library else { return [] }
        return Set(library.repositories.map(\.owner))
            .subtracting([library.account])
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var activeError: GitHubRepositoryError? { scope == .library ? libraryError : searchError }
    private var isLoading: Bool { scope == .library ? libraryLoading : searchLoading }
    private var canReload: Bool { page == nil && !isLoading && (scope == .library || searchRequest != nil) }
    private var hasCreationPage: Bool { if case .create = page { true } else { false } }

    var body: some View {
        RepositoryPageStack(
            selection: $page, title: \.title, allowsBackNavigation: !creatingRepository && !savingSettings,
            onBack: settingsBackAction
        ) {
            browser
        } detail: { page in
            switch page {
            case .create:
                GitHubRepositoryCreateView(
                    service: service, isCreating: $creatingRepository,
                    onCancel: { self.page = nil }, onCreated: didCreateRepository
                )
            case .overview(let repository, let details):
                GitHubRepositoryOverview(repository: repository, coordinator: coordinator, initialDetails: details) {
                    self.page = .settings($0)
                }
                .id(repository.id)
            case .settings(let details):
                GitHubRepositorySettingsView(
                    details: details, service: service, isSaving: $savingSettings, onUpdate: didUpdateSettings,
                    onComplete: didCompleteManagement
                )
                .id(details.summary.id)
            }
        }
        .blocksWorkspaceCommands(hasCreationPage || savingSettings)
        .onChange(of: coordinator.creationRequest, initial: true) {
            guard coordinator.creationRequest == .repository else { return }
            coordinator.clearCreationRequest(.repository)
            if !savingSettings { page = .create }
        }
        .onChange(of: githubQuery) {
            guard githubQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            searchRequest = nil
            searchResults = nil
            searchLoading = false
            searchError = nil
            failedSearchPage = nil
            if scope == .search { selection = nil }
        }
        .task(id: libraryAttempt) { await loadLibrary() }
        .task(id: searchRequest) {
            if let searchRequest { await loadSearch(searchRequest) }
        }
    }

    private var settingsBackAction: (() -> Void)? {
        guard case .settings(let details) = page else { return nil }
        return { page = .overview(details.summary, details: details) }
    }

    private func didUpdateSettings(_ details: GitHubRepositoryService.Details) {
        let summary = details.summary
        if case .settings(let previous) = page,
           previous.summary.displayVisibility != summary.displayVisibility || previous.summary.fullName != summary.fullName {
            refreshRepositoryLists()
        }
        if let library {
            self.library = GitHubRepositoryService.Library(
                account: library.account, repositories: library.repositories.map { $0.id == summary.id ? summary : $0 }
            )
        }
        if let searchResults {
            self.searchResults = SearchResults(
                repositories: searchResults.repositories.map { $0.id == summary.id ? summary : $0 },
                totalCount: searchResults.totalCount, incomplete: searchResults.incomplete, nextPage: searchResults.nextPage
            )
        }
        page = .settings(details)
    }

    private func didCompleteManagement(_ outcome: RepositoryManagementOutcome) {
        switch outcome {
        case .transferRequested(let repository, let newOwner):
            repositoryNotice = "Transfer requested for \(repository.fullName) to @\(newOwner). GitHub may require the new owner to accept it."
        case .deleted(let repository):
            deletedRepositoryIDs.insert(repository.id)
            if let library {
                self.library = GitHubRepositoryService.Library(account: library.account,
                    repositories: library.repositories.filter { $0.id != repository.id })
            }
            if let searchResults, searchResults.repositories.contains(where: { $0.id == repository.id }) {
                self.searchResults = SearchResults(repositories: searchResults.repositories.filter { $0.id != repository.id },
                    totalCount: max(0, searchResults.totalCount - 1), incomplete: searchResults.incomplete, nextPage: searchResults.nextPage)
            }
            repositoryNotice = "Deleted \(repository.fullName) on GitHub."
        }
        selection = nil
        page = nil
        refreshRepositoryLists()
    }

    private func refreshRepositoryLists() {
        libraryAttempt = UUID()
        if let request = searchRequest { startSearch(request.query, page: 1) }
    }

    private var browser: some View {
        let displayedRows = rows
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                header(selected: displayedRows.first { $0.id == selection })
                controls
                if let repositoryNotice {
                    HStack(spacing: 8) {
                        Label(repositoryNotice, systemImage: "checkmark.circle")
                            .appFont(.callout)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Button("Dismiss Message", systemImage: "xmark") { self.repositoryNotice = nil }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                    .padding(8)
                    .background(.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .fixedSize(horizontal: false, vertical: true)

            Divider()

            if displayedRows.isEmpty {
                emptyState
                    .fixedSize(horizontal: false, vertical: false)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 24)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            } else {
                List(displayedRows, selection: $selection) { repository in
                    row(repository)
                        .tag(repository.id)
                        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                        .alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] }
                        .listRowSeparator(repository.id == displayedRows.last?.id ? .hidden : .visible, edges: .bottom)
                        .listRowSeparatorTint(Color.primary.opacity(contrast == .increased ? 0.58 : 0.24), edges: .bottom)
                }
                .listStyle(.inset)
                .accessibilityLabel("GitHub Repositories")
                .pullToReload(enabled: canReload, action: reloadVisibleRepositories)
                .contextMenu(forSelectionType: Int64.self) { ids in
                    if let repository = displayedRows.first(where: { ids.contains($0.id) }) {
                        Button("View Repository", systemImage: "folder") { page = .overview(repository) }
                        Button("Open on GitHub", systemImage: "arrow.up.right") { openURL(repository.webURL) }
                    }
                } primaryAction: { ids in
                    if let repository = displayedRows.first(where: { ids.contains($0.id) }) {
                        selection = repository.id
                        page = .overview(repository)
                    }
                }

                Divider()
                footer(count: displayedRows.count)
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .reloadCommand(enabled: canReload, action: retry)
    }

    private func header(selected: GitHubRepositorySummary?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                heading.fixedSize()
                Spacer(minLength: 8)
                headerActions(selected: selected).fixedSize()
            }
            VStack(alignment: .leading, spacing: 10) {
                heading
                headerActions(selected: selected)
            }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Repositories")
                .appFont(.largeTitle, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            if let library {
                Label("@\(library.account)", systemImage: "person.crop.circle")
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func headerActions(selected: GitHubRepositorySummary?) -> some View {
        HStack(spacing: 8) {
            if let selected {
                Button("View Repository", systemImage: "folder") { page = .overview(selected) }
                    .buttonStyle(.bordered)
            }

            Button("Refresh Repositories", systemImage: "arrow.clockwise", action: retry)
                .labelStyle(.iconOnly)
                .help("Refresh Repositories")
                .disabled(!canReload)

            Button("New Repository", systemImage: "plus") { page = .create }
                .buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Repository Scope", selection: Binding(get: { scope }, set: { newScope in
                scope = newScope
                selection = nil
            })) {
                ForEach(Scope.allCases, id: \.self) { scope in Text(scope.rawValue).tag(scope) }
            }
            .workspaceTabPickerStyle()
            .labelsHidden()
            .frame(maxWidth: 320, alignment: .leading)

            if scope == .library {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        searchField("Filter accessible repositories", text: $libraryQuery)
                            .frame(minWidth: 220)
                        filters.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        searchField("Filter accessible repositories", text: $libraryQuery)
                        filters
                    }
                }
            } else {
                HStack(spacing: 10) {
                    searchField("Search by name or GitHub query", text: $githubQuery)
                    Button("Search", action: submitSearch)
                        .buttonStyle(.borderedProminent)
                        .disabled(githubQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .controlSize(.large)
    }

    private func searchField(_ label: String, text: Binding<String>) -> some View {
        CustomTextField(url: text, imageName: "magnifyingglass", placeholder: label)
            .onSubmit { if scope == .search { submitSearch() } }
            .onKeyPress(.escape) {
                guard !text.wrappedValue.isEmpty else { return .ignored }
                text.wrappedValue = ""
                return .handled
            }
    }

    private var filters: some View {
        HStack(spacing: 8) {
            Picker("Owner", selection: $owner) {
                Text("All owners").tag(nil as String?)
                if let account = library?.account {
                    Text("Owned by me").tag(Optional(account))
                }
                ForEach(ownerOptions, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .accessibilityLabel("Repository owner")

            Picker("Visibility", selection: $visibility) {
                Text("Any visibility").tag(nil as GitHubRepositoryVisibility?)
                ForEach(GitHubRepositoryVisibility.allCases, id: \.self) { choice in
                    Text(choice.title).tag(Optional(choice))
                }
            }
            .accessibilityLabel("Repository visibility")
        }
        .pickerStyle(.menu)
        .labelsHidden()
    }

    private func row(_ repository: GitHubRepositorySummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(repository.name)
                    .appFont(.headline, weight: .semibold)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                Label(repository.displayVisibility.title, systemImage: repository.displayVisibility == .public ? "globe" : "lock")
                    .appFont(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }

            Text(repositoryMetadata(repository))
                .appFont(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let summary = repository.summary, !summary.isEmpty {
                Text(summary)
                    .appFont(.callout)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .help(repository.fullName)
    }

    private func repositoryMetadata(_ repository: GitHubRepositorySummary) -> String {
        [repository.owner, repository.language, repository.archived ? "Archived" : nil, repository.fork ? "Fork" : nil,
         repository.pushedAt.map { "Pushed \($0.formatted(date: .abbreviated, time: .omitted))" }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    @ViewBuilder
    private var emptyState: some View {
        if isLoading {
            ProgressView(scope == .library ? "Loading repositories…" : "Searching GitHub…")
        } else if let error = activeError {
            ContentUnavailableView {
                Label("Couldn’t Load Repositories", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.localizedDescription).textSelection(.enabled)
            } actions: {
                Button("Try Again", action: retry)
                if error.needsSettings { SettingsLink { Text("Open Settings") } }
            }
        } else if scope == .search && searchRequest == nil {
            ContentUnavailableView("Search by name or use a qualifier like org:apple.", systemImage: "magnifyingglass")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        } else if scope == .library && library?.repositories.isEmpty == true {
            ContentUnavailableView("No Accessible Repositories", systemImage: "folder")
        } else if scope == .search && searchResults?.incomplete == true {
            ContentUnavailableView {
                Label("Search Is Incomplete", systemImage: "magnifyingglass")
            } description: {
                Text("GitHub returned a partial result. Try again or narrow your search.")
            } actions: {
                Button("Try Again", action: retry)
            }
        } else if scope == .search {
            ContentUnavailableView {
                Label("No Matching Repositories", systemImage: "magnifyingglass")
            } description: {
                Text("Try a different repository name or remove a search qualifier.")
            }
        } else {
            ContentUnavailableView("No Matching Repositories", systemImage: "magnifyingglass")
        }
    }

    private func footer(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            if let error = activeError {
                Text(error.localizedDescription)
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            HStack {
                Text(resultsSummary(count: count))
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                if isLoading {
                    ProgressView().controlSize(.small).accessibilityLabel("Loading repositories")
                } else if activeError != nil {
                    Button("Try Again", action: retry)
                } else if scope == .search, let page = searchResults?.nextPage, let query = searchRequest?.query {
                    Button("Load More") { startSearch(query, page: page) }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func resultsSummary(count: Int) -> String {
        guard scope == .search, let result = searchResults else {
            return count == 1 ? "1 repository" : "\(count.formatted()) repositories"
        }
        let available = min(result.totalCount, GitHubRepositoryService.SearchPage.resultLimit)
        if result.incomplete { return "\(count.formatted()) loaded · Partial results from GitHub" }
        if available < result.totalCount { return "\(count.formatted()) loaded · GitHub shows the first \(available.formatted()) matches" }
        return "\(count.formatted()) of \(max(count, available).formatted()) results"
    }

    private func retry() {
        if scope == .library {
            libraryAttempt = UUID()
        } else if let request = searchRequest {
            startSearch(request.query, page: failedSearchPage ?? 1)
        }
    }

    private func reloadVisibleRepositories() async {
        guard canReload else { return }
        if scope == .library {
            let attempt = libraryAttempt
            await loadLibrary()
            if Task.isCancelled, attempt == libraryAttempt { libraryLoading = false }
        } else if let request = searchRequest {
            let page = failedSearchPage ?? 1
            searchLoading = true
            searchError = nil
            failedSearchPage = nil
            await loadSearch(request, page: page)
        }
    }

    private func didCreateRepository(_ repository: GitHubRepositorySummary, account: String) {
        let previous = library?.account == account ? library?.repositories ?? [] : []
        library = GitHubRepositoryService.Library(
            account: account, repositories: [repository] + previous.filter { $0.id != repository.id }
        )
        scope = .library
        libraryQuery = ""
        owner = nil
        visibility = nil
        selection = repository.id
        libraryAttempt = UUID()
        page = .overview(repository)
    }

    private func submitSearch() {
        let query = githubQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        startSearch(query, page: 1)
    }

    private func startSearch(_ query: String, page: Int) {
        if page == 1 {
            if searchRequest?.query != query { searchResults = nil }
            selection = nil
        }
        searchError = nil
        failedSearchPage = nil
        searchLoading = true
        searchRequest = SearchRequest(query: query, page: page)
    }

    private func loadLibrary() async {
        libraryLoading = true
        libraryError = nil
        defer { if !Task.isCancelled { libraryLoading = false } }
        do {
            let loaded = try await service.library()
            guard !Task.isCancelled else { return }
            let remaining = loaded.repositories.filter { !deletedRepositoryIDs.contains($0.id) }
            if library?.account != loaded.account || !remaining.contains(where: { $0.owner == owner }) {
                owner = nil
            }
            library = GitHubRepositoryService.Library(account: loaded.account, repositories: remaining)
        } catch {
            guard !Task.isCancelled else { return }
            let problem = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
            if problem.needsSettings { library = nil }
            libraryError = problem
        }
    }

    private func loadSearch(_ request: SearchRequest, page requestedPage: Int? = nil) async {
        let pageNumber = requestedPage ?? request.page
        defer { if searchRequest == request, requestedPage != nil || !Task.isCancelled { searchLoading = false } }
        do {
            let page = try await service.search(request.query, page: pageNumber)
            guard searchRequest == request, !Task.isCancelled else { return }
            let prior = pageNumber == 1 ? [] : searchResults?.repositories ?? []
            var seen = deletedRepositoryIDs.union(prior.map(\.id))
            let combined = prior + page.repositories.filter { seen.insert($0.id).inserted }
            searchResults = SearchResults(
                repositories: combined,
                totalCount: page.totalCount,
                incomplete: page.incomplete || (pageNumber > 1 && searchResults?.incomplete == true),
                nextPage: page.nextPage(after: pageNumber)
            )
            if !combined.contains(where: { $0.id == selection }) { selection = nil }
        } catch {
            guard searchRequest == request, !Task.isCancelled else { return }
            let problem = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
            if problem.needsSettings { searchResults = nil }
            searchError = problem
            failedSearchPage = pageNumber
        }
    }
}
