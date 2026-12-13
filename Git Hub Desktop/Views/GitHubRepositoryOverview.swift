import SwiftUI

struct GitHubRepositoryOverview: View {
    let repository: GitHubRepositorySummary
    let coordinator: AppCoordinator
    let onOpenSettings: (GitHubRepositoryService.Details) -> Void

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var details: Resource<GitHubRepositoryService.Details>
    @State private var readme: Resource<GitHubRepositoryService.Readme?> = .loading
    @State private var release: Resource<GitHubRepositoryService.Release?> = .loading
    @State private var detailsAttempt = UUID()
    @State private var readmeAttempt = UUID()
    @State private var releaseAttempt = UUID()
    @State private var reloadingOverview = false
    @State private var tab: Tab = .overview
    @State private var openedBranchTabs: Set<Tab> = []

    @State private var localRepository: Repo?
    @State private var checkingLocalRepository = true
    @State private var prefersSSH = false

    private let service = GitHubRepositoryService()

    init(
        repository: GitHubRepositorySummary,
        coordinator: AppCoordinator,
        initialDetails: GitHubRepositoryService.Details? = nil,
        onOpenSettings: @escaping (GitHubRepositoryService.Details) -> Void
    ) {
        self.repository = repository
        self.coordinator = coordinator
        self.onOpenSettings = onOpenSettings
        _details = State(initialValue: initialDetails.map(Resource.loaded) ?? .loading)
    }

    private enum Tab: String, CaseIterable {
        case overview = "Overview"
        case code = "Code"
        case history = "History"
        case activity = "Activity"

        var usesBranches: Bool { self == .code || self == .history }
    }

    private enum Resource<Value> {
        case loading, loaded(Value), failed(String)

        var value: Value? {
            if case .loaded(let value) = self { return value }
            return nil
        }

        var isLoading: Bool { if case .loading = self { true } else { false } }
    }

    private struct CheckoutLookup: Equatable {
        let paths: [String]
        let fullName: String
    }

    private var summary: GitHubRepositorySummary { details.value?.summary ?? repository }
    private var showsOverviewHeader: Bool { tab == .overview }
    private var canReloadOverview: Bool {
        tab == .overview && !reloadingOverview && !details.isLoading && !readme.isLoading && !release.isLoading
    }

    var body: some View {
        VStack(spacing: 0) {
            repositoryHeader

            Divider()

            ZStack(alignment: .topLeading) {
                overviewTab
                    .opacity(tab == .overview ? 1 : 0)
                    .allowsHitTesting(tab == .overview)
                    .accessibilityHidden(tab != .overview)
                if !openedBranchTabs.isEmpty || tab.usesBranches {
                    branchTabs
                        .opacity(tab.usesBranches ? 1 : 0)
                        .allowsHitTesting(tab.usesBranches)
                        .accessibilityHidden(!tab.usesBranches)
                }
                if tab == .activity { GitHubRepositoryActivityView(repository: summary, service: service) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: showsOverviewHeader)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .onChange(of: tab) { if tab.usesBranches { openedBranchTabs.insert(tab) } }
        .task(id: detailsAttempt) {
            if details.value == nil { await load($details) { try await service.details(for: repository) } }
        }
        .task(id: readmeAttempt) { await load($readme) { try await service.readme(for: repository) } }
        .task(id: releaseAttempt) { await load($release) { try await service.latestRelease(for: repository) } }
        .task(id: CheckoutLookup(paths: coordinator.viewModel.store.repos.map(\.path), fullName: summary.fullName)) {
            await resolveCheckout()
        }
    }

    private var tabPicker: some View {
        Picker("Repository Tab", selection: $tab) {
            ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .workspaceTabPickerStyle()
        .labelsHidden()
    }

    private var repositoryHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            if showsOverviewHeader {
                header
                    .padding([.top, .horizontal], 20)
                    .padding(.bottom, 4)
                    .transition(.opacity)
            }

            HStack(spacing: 12) {
                tabPicker.fixedSize()
                Spacer(minLength: 0)
                if !showsOverviewHeader {
                    ViewThatFits(in: .horizontal) {
                        actions(controlSize: .regular).fixedSize()
                        actions(controlSize: .regular).labelStyle(.iconOnly).fixedSize()
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, showsOverviewHeader ? 20 : 16)
            .padding(.top, 8)
            .padding(.bottom, showsOverviewHeader ? 20 : 8)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var overviewTab: some View {
        GeometryReader { geometry in
            ScrollView {
                if geometry.size.width >= 800 {
                    HStack(alignment: .top, spacing: 20) {
                        readmePanel.frame(maxWidth: .infinity)
                        metadataPanel.frame(width: 248)
                    }
                    .padding(20)
                } else {
                    VStack(alignment: .leading, spacing: 16) {
                        metadataPanel
                        readmePanel
                    }
                    .padding(20)
                }
            }
            .pullToReload(enabled: canReloadOverview, action: reloadOverviewData)
        }
        .reloadCommand(enabled: canReloadOverview, action: reloadOverview)
    }

    private func reloadOverview() {
        Task { await reloadOverviewData() }
    }

    private func reloadOverviewData() async {
        guard canReloadOverview else { return }
        reloadingOverview = true
        defer { reloadingOverview = false }
        async let detailsLoad: Void = load($details, showLoading: false) { try await service.details(for: repository) }
        async let readmeLoad: Void = load($readme, showLoading: false) { try await service.readme(for: repository) }
        async let releaseLoad: Void = load($release, showLoading: false) { try await service.latestRelease(for: repository) }
        _ = await (detailsLoad, readmeLoad, releaseLoad)
    }

    @ViewBuilder
    private var branchTabs: some View {
        switch details {
        case .loading:
            ProgressView("Loading repository details…")
        case .loaded(let details):
            BranchTabs(details: details, tab: tab, opened: openedBranchTabs.union([tab]))
        case .failed(let message):
            retryMessage(message) { detailsAttempt = UUID() }
                .padding(20)
                .reloadCommand(enabled: tab.usesBranches) { detailsAttempt = UUID() }
        }
    }

    private struct BranchTabs: View {
        let tab: Tab
        let opened: Set<Tab>

        @State private var branches: RepositoryBranchSelection
        @State private var branchAttempt = UUID()
        @State private var reloadingBranch = false
        @State private var reloadError: String?
        @State private var reloadID = UUID()

        private var canReload: Bool { tab.usesBranches && !reloadingBranch && (branches.selected != nil || branches.checkedDefaultBranch) }

        init(details: GitHubRepositoryService.Details, tab: Tab, opened: Set<Tab>) {
            self.tab = tab
            self.opened = opened
            _branches = State(initialValue: RepositoryBranchSelection(repository: details.summary, defaultBranch: details.defaultBranch))
        }

        var body: some View {
            VStack(spacing: 0) {
                if tab.usesBranches, let reloadError {
                    ErrorBannerView(message: reloadError) { self.reloadError = nil }
                }
                if let branch = branches.selected {
                    ZStack(alignment: .topLeading) {
                        if opened.contains(.code) {
                            GitHubRepositoryCodeView(branches: branches, branch: branch, isActive: tab == .code, reloadID: reloadID)
                                .opacity(tab == .code ? 1 : 0)
                                .allowsHitTesting(tab == .code)
                                .accessibilityElement(children: .contain)
                                .accessibilityHidden(tab != .code)
                        }
                        if opened.contains(.history) {
                            GitHubRepositoryHistoryView(branches: branches, branch: branch, isActive: tab == .history, reloadID: reloadID)
                                .opacity(tab == .history ? 1 : 0)
                                .allowsHitTesting(tab == .history)
                                .accessibilityElement(children: .contain)
                                .accessibilityHidden(tab != .history)
                        }
                    }
                    .id(branch)
                } else if tab.usesBranches {
                    branchStatus
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .pullToReload(enabled: canReload && branches.selected != nil, action: reloadBranchData)
            .reloadCommand(enabled: canReload, action: reloadBranch)
            .task(id: branchAttempt) { await branches.loadDefaultBranch() }
        }

        private func reloadBranch() {
            Task { await reloadBranchData() }
        }

        private func reloadBranchData() async {
            guard canReload else { return }
            reloadError = nil
            branches.options = nil
            guard let previous = branches.selected else {
                branchAttempt = UUID()
                return
            }

            reloadingBranch = true
            defer { reloadingBranch = false }
            do {
                let updated = try await GitHubRepositoryService().branch(named: previous.name, in: branches.repository)
                guard !Task.isCancelled, branches.selected == previous else { return }
                if let updated {
                    branches.selected = updated
                    reloadID = UUID()
                } else {
                    reloadError = "GitHub couldn’t find \(previous.name). Choose another branch to continue."
                }
            } catch {
                if !Task.isCancelled, branches.selected == previous { reloadError = error.localizedDescription }
            }
        }

        private var branchStatus: some View {
            VStack(spacing: 0) {
                RepositoryBranchToolbar(branches: branches) { Spacer() }
                Divider()
                Group {
                    if let error = branches.defaultBranchError {
                        ContentUnavailableView {
                            Label("Couldn’t Load the Default Branch", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(error).textSelection(.enabled)
                        } actions: {
                            Button("Try Again") { branchAttempt = UUID() }
                        }
                    } else if branches.checkedDefaultBranch {
                        ContentUnavailableView(
                            "No Commits on the Default Branch", systemImage: "arrow.triangle.branch",
                            description: Text("Choose another branch to browse its files and commits.")
                        )
                    } else {
                        ProgressView("Loading default branch…")
                            .controlSize(.small)
                            .padding(16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    title.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    actions().fixedSize()
                }
                VStack(alignment: .leading, spacing: 12) {
                    title
                    actions()
                }
            }
            if let description = summary.summary, !description.isEmpty {
                Text(description)
                    .appFont(.body)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(summary.owner)
                .appFont(.callout)
                .foregroundStyle(.secondary)
            Text(summary.name)
                .appFont(.largeTitle, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .textSelection(.enabled)

            HStack(spacing: 12) {
                Label(summary.displayVisibility.title, systemImage: summary.displayVisibility == .public ? "globe" : "lock")
                if summary.archived {
                    Label("Archived", systemImage: "archivebox").foregroundStyle(.orange)
                }
                if summary.fork { Label("Fork", systemImage: "arrow.triangle.branch") }
            }
            .appFont(.callout)
            .foregroundStyle(.secondary)
        }
    }

    private func actions(controlSize: ControlSize = .large) -> some View {
        HStack(spacing: 8) {
            if showsOverviewHeader, let details = details.value, details.canAdminister {
                Button("Settings", systemImage: "gearshape") { onOpenSettings(details) }
                    .buttonStyle(.bordered)
                    .help("Repository Settings")
                    .accessibilityLabel("Repository Settings")
            }
            Link(destination: summary.webURL) {
                Label("Open on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(.bordered)
            .help("Open on GitHub")
            if checkingLocalRepository {
                ProgressView().controlSize(.small).accessibilityLabel("Checking local checkouts")
            } else if let localRepository {
                Button("Open Local Repository", systemImage: "folder") {
                    coordinator.viewModel.selectedRepo = localRepository
                    coordinator.viewModel.activeSection = .changes
                }
                .buttonStyle(.borderedProminent)
                .help("Open Local Repository")
            } else {
                Button("Clone Repository", systemImage: "arrow.down.to.line") {
                    coordinator.presentClone(initialURL: cloneURL)
                }
                .buttonStyle(.borderedProminent)
                .help("Clone Repository")
            }
        }
        .controlSize(controlSize)
    }

    private var cloneURL: String {
        if prefersSSH { return details.value?.sshCloneURL ?? "git@github.com:\(summary.fullName).git" }
        return details.value?.httpsCloneURL ?? summary.webURL.appendingPathExtension("git").absoluteString
    }

    private var readmePanel: some View {
        overviewPanel("README") {
            switch readme {
            case .loading:
                ProgressView("Loading README…").controlSize(.small)
            case .loaded(nil):
                Text("No README is available.").foregroundStyle(.secondary)
            case .loaded(let file?):
                if file.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("The README is empty.").foregroundStyle(.secondary)
                } else if file.isMarkdown {
                    GitHubMarkdown(text: file.text, baseURL: file.webURL, imageBaseURL: file.imageBaseURL)
                } else {
                    Text(file.text)
                        .appFont(.body, design: .monospaced)
                        .textSelection(.enabled)
                }
            case .failed(let message):
                retryMessage(message) { readmeAttempt = UUID() }
            }
        }
    }

    private var metadataPanel: some View {
        overviewPanel("About") {
            VStack(alignment: .leading, spacing: 13) {
                switch details {
                case .loading:
                    ProgressView("Loading repository details…").controlSize(.small)
                case .failed(let message):
                    retryMessage(message) { detailsAttempt = UUID() }
                case .loaded:
                    if let branch = details.value?.defaultBranch, !branch.isEmpty {
                        metadata("Default Branch") { Text(branch).appFont(.callout, design: .monospaced) }
                    }
                    if let license = details.value?.license {
                        metadata("License") { Text(license.name) }
                    }
                    if let homepage = details.value?.homepage, let url = URL(string: homepage),
                       url.scheme == "https" || url.scheme == "http" {
                        metadata("Website") { Link(url.host() ?? homepage, destination: url) }
                    }
                }
                if let language = summary.language, !language.isEmpty {
                    metadata("Language") { Text(language) }
                }
                if let topics = summary.topics, !topics.isEmpty {
                    metadata("Topics") { Text(topics.joined(separator: " · ")) }
                }

                metadata("Latest Release") {
                    switch release {
                    case .loading:
                        ProgressView().controlSize(.small).accessibilityLabel("Loading latest release")
                    case .loaded(nil):
                        Text("No published release").foregroundStyle(.secondary)
                    case .loaded(let latest?):
                        Link(latest.title, destination: latest.webURL)
                        if let date = latest.publishedAt {
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .appFont(.caption)
                                .foregroundStyle(.secondary)
                        }
                    case .failed(let message):
                        retryMessage(message) { releaseAttempt = UUID() }
                    }
                }
            }
        }
    }

    private func metadata<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(.subheadline, weight: .semibold).foregroundStyle(.secondary)
            content()
        }
        .appFont(.callout)
    }

    private func overviewPanel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .appFont(.title2, weight: .semibold)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.06))
            Divider()
            content()
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.primary.opacity(0.035), in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.58 : 0.22))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func retryMessage(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message).appFont(.callout).foregroundStyle(.secondary)
            Button("Try Again", action: retry)
        }
    }

    private func load<Value>(_ resource: Binding<Resource<Value>>, showLoading: Bool = true, fetch: () async throws -> Value) async {
        if showLoading { resource.wrappedValue = .loading }
        do {
            let result = try await fetch()
            if !Task.isCancelled { resource.wrappedValue = .loaded(result) }
        } catch {
            if !Task.isCancelled { resource.wrappedValue = .failed(error.localizedDescription) }
        }
    }

    private func resolveCheckout() async {
        checkingLocalRepository = true
        async let sshPreference = service.prefersSSH()
        let match = await findLocalRepository(for: summary)
        let ssh = await sshPreference
        guard !Task.isCancelled else { return }
        localRepository = match
        prefersSSH = ssh
        checkingLocalRepository = false
    }

    private func findLocalRepository(for repository: GitHubRepositorySummary) async -> Repo? {
        let git = coordinator.viewModel.service
        let candidates = coordinator.viewModel.store.repos.sorted { $0.lastOpened > $1.lastOpened }
        for candidate in candidates {
            guard !Task.isCancelled else { return nil }
            guard let result = try? await git.run(["remote", "-v"], at: candidate.path), result.isSuccess else { continue }
            let fetchRemotes = result.output.split(whereSeparator: \.isNewline).compactMap { line -> (name: String, url: String)? in
                let fields = line.split(maxSplits: 2, whereSeparator: \.isWhitespace)
                guard fields.count == 3, fields[2] == "(fetch)" else { return nil }
                return (String(fields[0]), String(fields[1]))
            }
            let primary = fetchRemotes.first { $0.name == "origin" } ?? (fetchRemotes.count == 1 ? fetchRemotes.first : nil)
            if let primary, repository.matches(remoteURL: primary.url) { return candidate }
        }
        return nil
    }
}
