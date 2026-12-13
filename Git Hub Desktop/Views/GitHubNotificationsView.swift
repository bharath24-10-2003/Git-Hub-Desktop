import SwiftUI

struct GitHubNotificationsView: View {
    private typealias Repository = GitHubNotification.Repository
    private typealias Action = GitHubRepositoryService.NotificationAction

    private struct Request: Equatable {
        let scope: GitHubNotificationScope
        let repository: Repository?
        let revision: UUID
    }

    @Environment(\.openURL) private var openURL
    @Environment(\.colorSchemeContrast) private var contrast

    @State private var scope = GitHubNotificationScope.inbox
    @State private var repository: Repository?
    @State private var repositoryOptions: [Repository] = []
    @State private var search = ""
    @State private var revision = UUID()
    @State private var account: String?
    @State private var threads: [GitHubNotification] = []
    @State private var selection: String?
    @State private var nextPage: Int?
    @State private var loading = true
    @State private var updating: String?
    @State private var loadError: Error?
    @State private var actionError: Error?

    private let service = GitHubRepositoryService()
    private static let inboxURL = URL(string: "https://github.com/notifications")!

    private var request: Request { Request(scope: scope, repository: repository, revision: revision) }
    private var canReload: Bool { !loading && updating == nil }

    private var visibleThreads: [GitHubNotification] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return threads }
        return threads.filter { thread in
            thread.subject.title.localizedStandardContains(query) || thread.repository.fullName.localizedStandardContains(query) ||
                thread.reasonTitle.localizedStandardContains(query) || thread.subject.titleForType.localizedStandardContains(query)
        }
    }

    var body: some View {
        let visible = visibleThreads
        let selected = visible.first { $0.id == selection }

        VStack(spacing: 0) {
            header
            Divider()

            if visible.isEmpty {
                emptyState
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(visible, selection: $selection) { thread in
                    row(thread, selected: thread.id == selection)
                        .tag(thread.id)
                        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                        .listRowSeparatorTint(Color.primary.opacity(contrast == .increased ? 0.58 : 0.24), edges: .bottom)
                }
                .listStyle(.inset)
                .accessibilityLabel("GitHub Notifications")
                .pullToReload(enabled: canReload, action: reloadVisibleThreads)
                .contextMenu(forSelectionType: String.self) { ids in
                    if let thread = visible.first(where: { ids.contains($0.id) }) {
                        Link(thread.subjectURL == nil ? "Open GitHub Inbox" : "Open Item on GitHub", destination: thread.subjectURL ?? Self.inboxURL)
                        if scope != .done {
                            Divider()
                            notificationActions(thread)
                        }
                    }
                } primaryAction: { ids in
                    if let thread = visible.first(where: { ids.contains($0.id) }) {
                        openURL(thread.subjectURL ?? Self.inboxURL)
                    }
                }
            }

            if !threads.isEmpty || nextPage != nil || actionError != nil {
                Divider()
                footer(selected: selected, visibleCount: visible.count)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .reloadCommand(enabled: canReload, action: refresh)
        .task(id: request) { [request] in await load(request, page: 1, replacing: true) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    headerActions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading
                    headerActions
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    filters.fixedSize()
                    CustomTextField(url: $search, imageName: "magnifyingglass", placeholder: "Filter loaded notifications")
                        .frame(minWidth: 210, maxWidth: 420)
                }
                VStack(alignment: .leading, spacing: 8) {
                    filters
                    CustomTextField(url: $search, imageName: "magnifyingglass", placeholder: "Filter loaded notifications")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notifications")
                .appFont(.largeTitle, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            if let account {
                Label("@\(account)", systemImage: "person.crop.circle")
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var headerActions: some View {
        HStack(spacing: 8) {
            Button("Refresh Notifications", systemImage: "arrow.clockwise", action: refresh)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .help("Refresh Notifications")
                .disabled(!canReload)
            Link(destination: Self.inboxURL) { Label("Open GitHub Inbox", systemImage: "arrow.up.right") }
                .buttonStyle(.bordered)
        }
        .controlSize(.large)
    }

    private var filters: some View {
        HStack(spacing: 8) {
            Picker("Notification Status", selection: $scope) {
                ForEach(GitHubNotificationScope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .workspaceTabPickerStyle()
            .labelsHidden()

            if repository != nil || !repositoryOptions.isEmpty {
                Menu {
                    Button("All Repositories") { repository = nil }
                    Divider()
                    ForEach(repositoryOptions) { option in
                        Button { repository = option } label: {
                            if option.id == repository?.id {
                                Label(option.fullName, systemImage: "checkmark")
                            } else {
                                Text(option.fullName)
                            }
                        }
                    }
                } label: {
                    Label(repository?.fullName ?? "All Repositories", systemImage: "folder")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 235, alignment: .leading)
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .controlSize(.large)
                .accessibilityLabel("Notification Repository")
                .accessibilityValue(repository?.fullName ?? "All Repositories")
            }
        }
        .disabled(updating != nil)
    }

    private func row(_ thread: GitHubNotification, selected: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: thread.subject.icon)
                .foregroundStyle(thread.unread && !selected ? Color.accentColor : Color.secondary)
                .frame(width: 20, height: 20)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(thread.subject.title)
                    .appFont(.headline, weight: thread.unread ? .semibold : .medium)
                    .lineLimit(2)
                Text([thread.repository.fullName, thread.subject.titleForType, thread.reasonTitle].joined(separator: " · "))
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                Text(thread.updatedAt.formatted(date: .abbreviated, time: .omitted))
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                if thread.unread {
                    Circle().fill(selected ? Color.primary : Color.accentColor).frame(width: 7, height: 7)
                        .accessibilityLabel("Unread")
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var emptyState: some View {
        if loading && threads.isEmpty {
            ProgressView("Loading notifications…")
        } else if let loadError, threads.isEmpty {
            ContentUnavailableView {
                Label("Couldn’t Load Notifications", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError.localizedDescription).textSelection(.enabled)
            } actions: {
                Button("Try Again", action: refresh)
                if (loadError as? GitHubRepositoryError)?.needsSettings == true {
                    SettingsLink { Text("Open App Settings") }
                }
            }
        } else if !threads.isEmpty {
            ContentUnavailableView("No Matching Notifications", systemImage: "magnifyingglass")
        } else {
            let title = switch scope {
            case .inbox: "Inbox Is Empty"
            case .unread: "No Unread Notifications"
            case .done: "Nothing Marked Done"
            }
            ContentUnavailableView(title, systemImage: "bell")
        }
    }

    private func footer(selected: GitHubNotification?, visibleCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error = actionError ?? loadError {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                    .appFont(.caption)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }
            HStack(spacing: 8) {
                if let selected {
                    if let url = selected.subjectURL {
                        Link(destination: url) { Label("Open Item", systemImage: "arrow.up.right") }
                            .buttonStyle(.bordered)
                    }
                    if scope != .done { notificationActions(selected) }
                } else {
                    Text("\(visibleCount.formatted()) of \(threads.count.formatted()) loaded")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if loading || updating != nil {
                    ProgressView().controlSize(.small).accessibilityLabel("Updating notifications")
                } else if let nextPage {
                    Button(loadError == nil ? "Load More" : "Retry Load More") {
                        let current = request
                        Task { await load(current, page: nextPage, replacing: false) }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private func notificationActions(_ thread: GitHubNotification) -> some View {
        if thread.unread {
            Button("Mark as Read", systemImage: "envelope.open") {
                Task { await update(thread, action: .markRead) }
            }
            .disabled(loading || updating != nil)
        }
        Button("Mark Done", systemImage: "checkmark") {
            Task { await update(thread, action: .markDone) }
        }
        .disabled(loading || updating != nil)
    }

    private func refresh() { revision = UUID() }

    private func reloadVisibleThreads() async {
        guard canReload else { return }
        await load(request, page: 1, replacing: true, keepingRows: true)
    }

    private func load(_ request: Request, page: Int, replacing: Bool, keepingRows: Bool = false) async {
        guard request == self.request, replacing || !loading && updating == nil else { return }
        loading = true
        loadError = nil
        if replacing && !keepingRows {
            threads = []
            selection = nil
            nextPage = nil
            actionError = nil
        }
        defer { if request == self.request, keepingRows || !Task.isCancelled { loading = false } }

        do {
            let login = try await service.accountLogin()
            guard !Task.isCancelled, request == self.request else { return }
            if let previous = account, previous.caseInsensitiveCompare(login) != .orderedSame {
                account = login
                threads = []
                selection = nil
                repositoryOptions = []
                repository = nil
                refresh()
                return
            }

            let result = try await service.notifications(scope: request.scope, repository: request.repository, page: page)
            guard !Task.isCancelled, request == self.request else { return }
            account = login
            if replacing && keepingRows {
                threads = []
                actionError = nil
            }
            var seen = Set(threads.map(\.id))
            threads += result.threads.filter { seen.insert($0.id).inserted }
            threads.sort { $0.updatedAt > $1.updatedAt }
            if replacing && keepingRows && !threads.contains(where: { $0.id == selection }) { selection = nil }
            nextPage = result.nextPage

            if request.repository == nil {
                var byID: [Int64: Repository] = Dictionary(uniqueKeysWithValues: repositoryOptions.map { ($0.id, $0) })
                for thread in result.threads where thread.repository.route != nil {
                    byID[thread.repository.id] = thread.repository
                }
                repositoryOptions = byID.values.sorted { $0.fullName.localizedStandardCompare($1.fullName) == .orderedAscending }
            }
        } catch {
            guard !Task.isCancelled, request == self.request else { return }
            if (error as? GitHubRepositoryError)?.needsSettings == true {
                account = nil
                threads = []
                selection = nil
                repositoryOptions = []
                nextPage = nil
            }
            loadError = error
        }
    }

    private func update(_ thread: GitHubNotification, action: Action) async {
        guard !loading, updating == nil, scope != .done, let account else { return }
        updating = thread.id
        actionError = nil
        defer { updating = nil }

        do {
            try await service.updateNotification(thread.id, action: action, account: account)
            if action == .markDone || scope == .unread {
                threads.removeAll { $0.id == thread.id }
                if selection == thread.id { selection = nil }
                // Revisit the preceding page because removing an item shifts GitHub’s page boundaries.
                if let page = nextPage { nextPage = max(1, page - 1) }
            } else if let index = threads.firstIndex(where: { $0.id == thread.id }) {
                threads[index].unread = false
            }
        } catch {
            if let problem = error as? GitHubRepositoryError, case .accountChanged = problem {
                self.account = nil
                threads = []
                selection = nil
                repositoryOptions = []
                nextPage = nil
                loadError = problem
                return
            }
            actionError = error
        }
    }
}
