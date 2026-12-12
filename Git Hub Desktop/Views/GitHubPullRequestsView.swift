import SwiftUI

struct GitHubPullRequestsView: View {
    let repo: Repo
    let currentBranch: String
    let remoteBranches: [String]

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var repository: GitHubPullRequestRepository?
    @State private var items: [GitHubPullRequestSummary] = []
    @State private var selection: Int?
    @State private var filter: GitHubPullRequestFilter = .open
    @State private var search = ""
    @State private var cursor: String?
    @State private var loading = true
    @State private var error: String?
    @State private var retryFirstPage = true
    @State private var requestID = UUID()
    @State private var refreshID = UUID()
    @State private var showingCreation = false
    @State private var creatingPullRequest = false
    @State private var pendingCreatedNumber: Int?
    @State private var navigation: [Int: PullRequestNavigation] = [:]
    @State private var commentDrafts: [Int: String] = [:]

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                if geometry.size.width >= 780 {
                    HSplitView {
                        listPane
                            .frame(minWidth: 230, idealWidth: 295, maxWidth: 380)
                        detailPane(compact: false)
                            .frame(minWidth: 440, maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else if selection != nil {
                    detailPane(compact: true, compactFiles: geometry.size.width < 720)
                } else {
                    listPane
                }
            }
            .navigationDestination(isPresented: $showingCreation) {
                if let service {
                    PullRequestForm(
                        mode: .create,
                        repository: service.repository.nameWithOwner,
                        head: currentBranch.isEmpty ? repo.currentBranch : currentBranch,
                        base: service.repository.defaultBranchRef?.name ?? "",
                        branches: remoteBranches,
                        loadBranches: { try await service.branches() },
                        onDismiss: { showingCreation = false }
                    ) { title, description, base, head, draft in
                        guard !creatingPullRequest else {
                            throw GitHubPullRequestError.message("A pull request is already being created.")
                        }
                        creatingPullRequest = true
                        defer { creatingPullRequest = false }
                        let number = try await service.create(title: title, body: description, base: base, head: head, draft: draft)
                        await didCreatePullRequest(number)
                    }
                }
            }
        }
        .buttonBorderShape(.capsule)
        .focusedSceneValue(\.pullRequestActions, windowActions)
        .task(id: filter) { await load(reset: true) }
    }

    private var windowActions: PullRequestWindowActions {
        PullRequestWindowActions(
            canCreate: repository != nil && !showingCreation && !creatingPullRequest,
            canRefresh: !loading && !showingCreation,
            newPullRequest: { openCreation() },
            refresh: { refreshCurrentView() }
        )
    }

    private func openCreation() {
        guard repository != nil, !creatingPullRequest else { return }
        showingCreation = true
    }

    private func didCreatePullRequest(_ number: Int) async {
        search = ""
        selection = number
        pendingCreatedNumber = number
        if filter == .open {
            await load(reset: true, preservingSelection: true)
        } else {
            filter = .open
        }
    }

    private var service: GitHubPullRequestService? {
        repository.map { GitHubPullRequestService(repository: $0, path: repo.path) }
    }

    private var visibleItems: [GitHubPullRequestSummary] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.title.localizedStandardContains(query) ||
                "#\($0.number)".localizedStandardContains(query) ||
                ($0.author?.login?.localizedStandardContains(query) ?? false)
        }
    }

    private var listPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("Pull Requests")
                        .font(.title.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 4)
                    Button("Refresh Pull Requests", systemImage: "arrow.clockwise", action: refreshCurrentView)
                    .help("Refresh Pull Requests")
                    .disabled(loading)
                    Button("New Pull Request", systemImage: "plus", action: openCreation)
                        .help("New Pull Request")
                        .disabled(repository == nil || creatingPullRequest)
                }
                .labelStyle(.iconOnly)
                .controlSize(.large)

                Picker("Pull Request State", selection: $filter) {
                    ForEach(GitHubPullRequestFilter.allCases) { Text($0.rawValue).tag($0) }
                }
                .pullRequestNavigationPickerStyle()
                .labelsHidden()

                TextField("Filter loaded pull requests", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Filter loaded pull requests by title, number, or author")
                    .onKeyPress(.escape) {
                        guard !search.isEmpty else { return .ignored }
                        search = ""
                        return .handled
                    }
            }
            .padding(12)

            Divider()
            if let error {
                PullRequestNotice(message: error) { Task { await load(reset: retryFirstPage, preservingSelection: true) } }
                    .padding(12)
            }

            if loading && items.isEmpty {
                ProgressView("Loading pull requests…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visibleItems.isEmpty && !loading && error == nil {
                Text(items.isEmpty ? "No \(filter == .all ? "" : filter.rawValue.lowercased() + " ")pull requests." : "No matches in loaded pull requests.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(12)
            } else {
                List(selection: $selection) {
                    ForEach(visibleItems) { item in
                        let status = PullRequestStatus.lifecycle(item.displayState)
                        HStack(alignment: .center, spacing: 9) {
                            Image(systemName: status.icon)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(selection == item.number || contrast == .increased
                                                 ? Color.primary : status.tone.color(in: scheme))
                                .frame(width: 18)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.title)
                                    .font(.title3.weight(.semibold))
                                    .lineLimit(2)

                                HStack(spacing: 6) {
                                    Text("#\(item.number)")
                                        .font(.system(.subheadline, design: .monospaced).weight(.medium))
                                        .fixedSize()
                                    Text("\(status.title)\(item.author?.login.map { " · \($0)" } ?? "")")
                                        .font(.subheadline)
                                        .lineLimit(1)
                                }
                                .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 7)
                        .accessibilityElement(children: .combine)
                        .help("Updated \(item.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .tag(item.number)
                    }
                }
                .listStyle(.inset)
                .accessibilityLabel("Pull Requests")
            }

            if cursor != nil || (loading && !items.isEmpty) {
                HStack {
                    if loading {
                        ProgressView().controlSize(.small).accessibilityLabel("Loading pull requests")
                    } else {
                        Button("Load More Pull Requests") { Task { await load(reset: false) } }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(8)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private func detailPane(compact: Bool, compactFiles: Bool = false) -> some View {
        VStack(spacing: 0) {
            if compact {
                HStack {
                    Button("Pull Requests", systemImage: "chevron.left") { selection = nil }
                        .keyboardShortcut(fileHandlesBack(compactFiles) ? nil : KeyboardShortcut("[", modifiers: .command))
                    Spacer()
                    Button("Refresh Pull Request", systemImage: "arrow.clockwise", action: refreshCurrentView)
                        .labelStyle(.iconOnly)
                        .help("Refresh Pull Request")
                        .disabled(loading)
                }
                .controlSize(.large)
                .padding(10)
                Divider()
            }

            if let selection, let service {
                PullRequestDetailView(
                    service: service,
                    number: selection,
                    refreshID: refreshID,
                    remoteBranches: remoteBranches,
                    navigation: Binding(
                        get: { navigation[selection, default: PullRequestNavigation()] },
                        set: { navigation[selection] = $0 }
                    ),
                    commentDraft: Binding(
                        get: { commentDrafts[selection, default: ""] },
                        set: { commentDrafts[selection] = $0.isEmpty ? nil : $0 }
                    )
                ) {
                    await load(reset: true, preservingSelection: true)
                }
                .id(selection)
            } else {
                ContentUnavailableView("Select a Pull Request", systemImage: "arrow.triangle.branch")
            }
        }
    }

    private func fileHandlesBack(_ compactFiles: Bool) -> Bool {
        guard compactFiles, let selection, let active = navigation[selection] else { return false }
        return active.section == .files && active.file != nil
    }

    private func refreshCurrentView() {
        refreshID = UUID()
        Task { await load(reset: true, preservingSelection: true) }
    }

    private func load(reset: Bool, preservingSelection: Bool = false) async {
        if !reset && loading { return }
        let activeFilter = filter
        let previousCursor = reset ? nil : cursor
        let id = UUID()
        let newlyCreated = pendingCreatedNumber
        requestID = id
        loading = true
        error = nil
        if reset && !preservingSelection {
            items = []
            cursor = nil
            selection = newlyCreated
        }
        defer {
            if id == requestID { loading = false }
        }

        do {
            let target: GitHubPullRequestService
            if let service {
                target = service
            } else {
                let remote = try await GitHubCLIService().pullRequestRepository(in: repo.path)
                guard id == requestID, !Task.isCancelled, activeFilter == filter else { return }
                repository = remote
                target = GitHubPullRequestService(repository: remote, path: repo.path)
            }
            let page = try await target.list(filter: activeFilter, after: previousCursor)
            guard id == requestID, !Task.isCancelled, activeFilter == filter else { return }
            if reset { items = [] }
            var seen = Set(items.map(\.number))
            items += page.nodes.filter { seen.insert($0.number).inserted }
            cursor = page.nextCursor
            if pendingCreatedNumber == newlyCreated { pendingCreatedNumber = nil }
        } catch {
            guard id == requestID, !Task.isCancelled, activeFilter == filter else { return }
            self.error = error.localizedDescription
            retryFirstPage = reset
        }
    }
}

struct PullRequestNotice: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 8) {
                notice
                if let retry { Button("Try Again", action: retry) }
            }
            VStack(alignment: .leading, spacing: 8) {
                notice
                if let retry { Button("Try Again", action: retry) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var notice: some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .foregroundStyle(.primary)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct PullRequestWindowActions {
    let canCreate: Bool
    let canRefresh: Bool
    let newPullRequest: @MainActor () -> Void
    let refresh: @MainActor () -> Void
}

extension FocusedValues {
    @Entry var pullRequestActions: PullRequestWindowActions?
}

struct PullRequestWindowCommands: Commands {
    @FocusedValue(\.pullRequestActions) private var actions

    var body: some Commands {
        CommandMenu("Pull Requests") {
            Button("New Pull Request…") { actions?.newPullRequest() }
                .disabled(actions?.canCreate != true)
            Button("Refresh Pull Requests") { actions?.refresh() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(actions?.canRefresh != true)
        }
    }
}
