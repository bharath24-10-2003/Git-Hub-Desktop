import SwiftUI

struct GitHubRepositoryOverview: View {
    let repository: GitHubRepositorySummary
    let coordinator: AppCoordinator

    @Environment(\.colorSchemeContrast) private var contrast

    @State private var details: Resource<GitHubRepositoryService.Details> = .loading
    @State private var readme: Resource<GitHubRepositoryService.Readme?> = .loading
    @State private var release: Resource<GitHubRepositoryService.Release?> = .loading
    @State private var detailsAttempt = UUID()
    @State private var readmeAttempt = UUID()
    @State private var releaseAttempt = UUID()
    @State private var tab: Tab = .overview
    @State private var hasOpenedCode = false

    @State private var localRepository: Repo?
    @State private var checkingLocalRepository = true
    @State private var prefersSSH = false

    private let service = GitHubRepositoryService()

    private enum Tab: String, CaseIterable {
        case overview = "Overview"
        case code = "Code"
    }

    private enum Resource<Value> {
        case loading, loaded(Value), failed(String)

        var value: Value? {
            if case .loaded(let value) = self { return value }
            return nil
        }
    }

    private struct CheckoutLookup: Equatable {
        let paths: [String]
        let fullName: String
    }

    private var summary: GitHubRepositorySummary { details.value?.summary ?? repository }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                header
                Picker("Repository Tab", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .workspaceTabPickerStyle()
                .labelsHidden()
            }
            .padding(20)
            .fixedSize(horizontal: false, vertical: true)

            Divider()

            ZStack {
                overviewTab
                    .opacity(tab == .overview ? 1 : 0)
                    .allowsHitTesting(tab == .overview)
                    .accessibilityHidden(tab != .overview)
                if hasOpenedCode || tab == .code {
                    codeTab
                        .opacity(tab == .code ? 1 : 0)
                        .allowsHitTesting(tab == .code)
                        .accessibilityHidden(tab != .code)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .onChange(of: tab) { if tab == .code { hasOpenedCode = true } }
        .task(id: detailsAttempt) { await load($details) { try await service.details(for: repository) } }
        .task(id: readmeAttempt) { await load($readme) { try await service.readme(for: repository) } }
        .task(id: releaseAttempt) { await load($release) { try await service.latestRelease(for: repository) } }
        .task(id: CheckoutLookup(paths: coordinator.viewModel.store.repos.map(\.path), fullName: summary.fullName)) {
            await resolveCheckout()
        }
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
        }
    }

    @ViewBuilder
    private var codeTab: some View {
        switch details {
        case .loading:
            ProgressView("Loading repository details…")
        case .loaded(let details):
            GitHubRepositoryCodeView(repository: details.summary, defaultBranch: details.defaultBranch, isActive: tab == .code)
        case .failed(let message):
            retryMessage(message) { detailsAttempt = UUID() }
                .padding(20)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    title.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    actions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 12) {
                    title
                    actions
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
                if summary.archived { Label("Archived", systemImage: "archivebox") }
                if summary.fork { Label("Fork", systemImage: "arrow.triangle.branch") }
            }
            .appFont(.callout)
            .foregroundStyle(.secondary)
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Link(destination: summary.webURL) {
                Label("Open on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(.bordered)
            if checkingLocalRepository {
                ProgressView().controlSize(.small).accessibilityLabel("Checking local checkouts")
            } else if let localRepository {
                Button("Open Local Repository", systemImage: "folder") {
                    coordinator.viewModel.selectedRepo = localRepository
                    coordinator.viewModel.activeSection = .changes
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button("Clone Repository", systemImage: "arrow.down.to.line") {
                    coordinator.presentClone(initialURL: cloneURL)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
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

    private func load<Value>(_ resource: Binding<Resource<Value>>, fetch: () async throws -> Value) async {
        resource.wrappedValue = .loading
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
