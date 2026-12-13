import SwiftUI

struct GitHubRepositoryHistoryView: View {
    typealias Commit = GitHubRepositoryService.CommitSummary

    let branches: RepositoryBranchSelection
    let branch: GitHubRepositoryService.Branch
    let isActive: Bool
    let reloadID: UUID

    @State private var commits: [Commit] = []
    @State private var nextPage: Int? = 1
    @State private var request: PageRequest? = PageRequest(page: 1)
    @State private var loadError: String?
    @State private var selection: String?
    @State private var selectedCommit: Commit?
    @State private var showsCommitMessage = false
    @State private var detailRevision = UUID()
    @FocusState private var listFocused: Bool

    private let service = GitHubRepositoryService()
    private var repository: GitHubRepositorySummary { branches.repository }

    private struct PageRequest: Equatable {
        let page: Int
        let id = UUID()
    }

    private var showsList: Bool { isActive && selectedCommit == nil }

    var body: some View {
        VStack(spacing: 0) {
            if isActive {
                toolbar
                Divider()
            }
            ZStack(alignment: .topLeading) {
                history
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .opacity(selectedCommit == nil ? 1 : 0)
                    .allowsHitTesting(selectedCommit == nil)
                    .accessibilityHidden(selectedCommit != nil)

                if let selectedCommit {
                    commitDetail(selectedCommit).id(selectedCommit.sha)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: reloadID) {
            loadError = nil
            request = PageRequest(page: 1)
            detailRevision = UUID()
        }
        .task(id: request) { [request] in
            if let request { await load(request) }
        }
    }

    private var toolbar: some View {
        RepositoryBranchToolbar(branches: branches) {
            if selectedCommit != nil {
                Button("Back to History", systemImage: "chevron.left") { selectedCommit = nil }
                    .buttonStyle(.bordered)
            }
            Spacer()
            if let selectedCommit {
                githubLink("Open Commit on GitHub", to: selectedCommit.webURL)
            } else {
                githubLink("Open History on GitHub", to: repository.webURL.appending(components: "commits", branch.commit.sha))
            }
        }
    }

    private func githubLink(_ title: String, to url: URL) -> some View {
        Link(destination: url) {
            Label(title, systemImage: "arrow.up.right").labelStyle(.iconOnly)
        }
        .buttonStyle(.bordered)
        .help(title)
    }

    @ViewBuilder
    private var history: some View {
        if !commits.isEmpty {
            List(selection: $selection) {
                ForEach(commits) { commit in
                    Button { open(commit) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(commit.title).appFont(.body, weight: .semibold).lineLimit(2)
                                attribution(commit)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .imageScale(.small)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 5)
                    .tag(commit.sha)
                }

                if nextPage != nil { pagingFooter }
            }
            .listStyle(.inset)
            .accessibilityLabel("Repository Commits")
            .accessibilityHidden(!showsList)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height > 0 && geometry.visibleRect.maxY >= geometry.contentSize.height - 120
            } action: { _, nearEnd in
                if nearEnd, showsList, loadError == nil { requestNextPage() }
            }
            .focused($listFocused)
            .task(id: showsList) { if showsList { listFocused = true } }
            .onKeyPress(.return) {
                guard let selection, let commit = commits.first(where: { $0.sha == selection }) else { return .ignored }
                open(commit)
                return .handled
            }
        } else if let loadError {
            ContentUnavailableView {
                Label("Couldn’t Load Commit History", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError).textSelection(.enabled)
            } actions: {
                Button("Try Again", action: requestNextPage).buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if request != nil {
            ProgressView("Loading commits…")
                .controlSize(.small)
                .padding(16)
        } else {
            ContentUnavailableView("No Commits", systemImage: "point.3.connected.trianglepath.dotted")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var pagingFooter: some View {
        Group {
            if let loadError {
                VStack(alignment: .leading, spacing: 6) {
                    Text(loadError).appFont(.callout).foregroundStyle(.secondary)
                    Button("Retry Loading Older Commits", action: requestNextPage).buttonStyle(.bordered)
                }
            } else if request != nil {
                ProgressView("Loading older commits…").controlSize(.small)
            } else {
                Button("Load Older Commits", action: requestNextPage)
                    .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .selectionDisabled()
        .listRowSeparator(.hidden)
    }

    private func attribution(_ commit: Commit) -> some View {
        HStack(spacing: 8) {
            Text(commit.shortSHA).appFont(.callout, design: .monospaced)
            let metadata = [commit.authorName, commit.date?.formatted(date: .abbreviated, time: .shortened)]
                .compactMap { $0 }
                .joined(separator: " · ")
            if !metadata.isEmpty { Text(metadata).appFont(.callout).lineLimit(1) }
        }
        .foregroundStyle(.secondary)
    }

    private func commitDetail(_ commit: Commit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(commit.title)
                        .appFont(.headline)
                        .lineLimit(2)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                    attribution(commit).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if !commit.commit.message.isEmpty { messageButton(for: commit) }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 16)
            .fixedSize(horizontal: false, vertical: true)
            PullRequestSectionRule()

            GitHubResource(revision: detailRevision, loadingLabel: "Commit", load: {
                try await service.commitDetails(commit.sha, in: repository)
            }) { details in
                GitHubCommitFiles(details: details)
            }
        }
    }

    private func messageButton(for commit: Commit) -> some View {
        Button("Commit Message", systemImage: "text.alignleft") { showsCommitMessage.toggle() }
            .buttonStyle(.bordered)
            .fixedSize()
            .popover(isPresented: $showsCommitMessage, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Commit Message").appFont(.headline).accessibilityAddTraits(.isHeader)
                    ScrollView {
                        Text(verbatim: commit.commit.message)
                            .appFont(.callout, design: .monospaced)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.trailing, 8)
                }
                .frame(width: 460, height: 260)
                .padding(14)
            }
    }

    private func open(_ commit: Commit) {
        showsCommitMessage = false
        selection = commit.sha
        selectedCommit = commit
    }

    private func requestNextPage() {
        guard request == nil, let nextPage else { return }
        loadError = nil
        request = PageRequest(page: nextPage)
    }

    private func load(_ pageRequest: PageRequest) async {
        do {
            let page = try await service.commits(at: branch.commit.sha, in: repository, page: pageRequest.page)
            guard !Task.isCancelled, request == pageRequest else { return }
            if pageRequest.page == 1 { commits = [] }
            var seen = Set(commits.map(\.sha))
            commits.append(contentsOf: page.commits.filter { seen.insert($0.sha).inserted })
            nextPage = page.nextPage
        } catch {
            guard !Task.isCancelled, request == pageRequest else { return }
            loadError = error.localizedDescription
        }
        request = nil
    }
}
