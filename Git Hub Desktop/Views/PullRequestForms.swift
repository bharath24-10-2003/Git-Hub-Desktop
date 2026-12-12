import SwiftUI

struct PullRequestForm: View {
    enum Mode { case create, edit }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    let mode: Mode
    let repository: String?
    let canEditBase: Bool
    let branches: [String]
    let loadBranches: (() async throws -> [String])?
    let onDismiss: (() -> Void)?
    let save: (String, String, String, String, Bool) async throws -> Void

    @State private var title: String
    @State private var description: String
    @State private var head: String
    @State private var base: String
    @State private var draft = false
    @State private var saving = false
    @State private var error: String?
    @State private var publishedBranches: [String]?
    @State private var branchLoadFailed = false
    @FocusState private var titleFocused: Bool

    init(
        mode: Mode, repository: String? = nil, title: String = "", description: String = "",
        head: String = "", base: String = "", canEditBase: Bool = true, branches: [String] = [],
        loadBranches: (() async throws -> [String])? = nil, onDismiss: (() -> Void)? = nil,
        save: @escaping (String, String, String, String, Bool) async throws -> Void
    ) {
        self.mode = mode
        self.repository = repository
        self.canEditBase = canEditBase
        self.branches = Array(Set(branches.compactMap { branch in
            let pieces = branch.split(separator: "/", maxSplits: 1)
            guard let name = pieces.last, name != "HEAD" else { return nil }
            return String(name)
        })).sorted()
        self.loadBranches = loadBranches
        self.onDismiss = onDismiss
        self.save = save
        _title = State(initialValue: title)
        _description = State(initialValue: description)
        _head = State(initialValue: head)
        _base = State(initialValue: base)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            PullRequestSectionRule()

            if let error {
                PullRequestNotice(message: error)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(PullRequestTone.negative.color(in: scheme).opacity(0.10))
                PullRequestSectionRule()
            }

            if mode == .create {
                GeometryReader { geometry in
                    if geometry.size.width >= 820 && geometry.size.height >= 360 {
                        wideEditor(settingsWidth: min(420, max(310, geometry.size.width * 0.27)))
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 20) {
                                titleField
                                branchSettings
                                descriptionEditor
                                draftSettings
                            }
                            .padding(20)
                        }
                    }
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        titleField
                        if canEditBase { branchSettings }
                        descriptionEditor
                    }
                    .padding(20)
                }
            }
        }
        .frame(
            minWidth: mode == .edit ? 420 : nil,
            idealWidth: mode == .edit ? 620 : nil,
            minHeight: mode == .edit ? 390 : nil,
            idealHeight: mode == .edit ? 510 : nil
        )
        .background(Color(nsColor: .windowBackgroundColor))
        .task {
            titleFocused = true
            guard let loadBranches else { return }
            do {
                let names = try await loadBranches()
                guard !Task.isCancelled else { return }
                publishedBranches = names
            } catch {
                guard !Task.isCancelled else { return }
                branchLoadFailed = true
            }
        }
        .interactiveDismissDisabled(saving)
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 18) {
                heading.fixedSize()
                Spacer(minLength: 8)
                actions.fixedSize()
            }
            VStack(alignment: .leading, spacing: 12) {
                heading
                actions
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04))
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(mode == .create ? "New Pull Request" : "Edit Pull Request")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            if let repository {
                Text(repository)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if saving {
                ProgressView().controlSize(.small).accessibilityLabel("Saving pull request")
            }
            Button("Cancel", role: .cancel, action: close)
                .keyboardShortcut(.cancelAction)
                .disabled(saving)
            Button(mode == .create ? (draft ? "Create Draft Pull Request" : "Create Pull Request") : "Save Changes") {
                Task { await submit() }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!valid || saving)
        }
        .controlSize(.large)
    }

    private func wideEditor(settingsWidth: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 20) {
                titleField
                descriptionEditor
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Rectangle()
                .fill(Color.primary.opacity(contrast == .increased ? 0.58 : 0.24))
                .frame(width: 1)
                .accessibilityHidden(true)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    branchSettings
                    draftSettings
                }
                .padding(20)
            }
            .frame(width: settingsWidth)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.primary.opacity(0.045))
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Title")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            TextField("Pull Request Title", text: $title, prompt: Text("Summarize the change"))
                .textFieldStyle(.plain)
                .font(.title2.weight(.medium))
                .padding(12)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                .overlay {
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(titleFocused ? Color.accentColor : Color.primary.opacity(contrast == .increased ? 0.58 : 0.24),
                                      lineWidth: titleFocused ? 2 : 1)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                .focused($titleFocused)
                .disabled(saving)
        }
    }

    private var descriptionEditor: some View {
        PullRequestPanel {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Description")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("Markdown")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Color.primary.opacity(0.06))

                PullRequestSectionRule()

                TextEditor(text: $description)
                    .font(.system(size: 15))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(minHeight: 190, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
                    .accessibilityLabel("Pull Request Description")
                    .disabled(saving)
            }
        }
    }

    private var branchSettings: some View {
        PullRequestPanel {
            VStack(alignment: .leading, spacing: 14) {
                if mode == .create {
                    Label("Branches", systemImage: "arrow.triangle.branch")
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)

                    PullRequestBranchField(
                        title: "Compare Branch",
                        prompt: "branch or owner:branch",
                        branches: publishedBranches ?? branches,
                        branch: $head
                    )
                }
                PullRequestBranchField(
                    title: "Base Branch",
                    prompt: "Destination branch",
                    branches: publishedBranches ?? branches,
                    branch: $base
                )
                if branchLoadFailed {
                    Text("GitHub’s branch list is unavailable. You can search local branches or enter a branch name.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if branchesMatch {
                    Label("Choose different base and compare branches.", systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(contrast == .increased ? Color.primary : PullRequestTone.caution.color(in: scheme))
                        .fixedSize(horizontal: false, vertical: true)
                } else if mode == .create {
                    PullRequestSectionRule()
                    Text("Publish the compare branch to GitHub before opening the pull request.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .disabled(saving)
        }
    }

    private var draftSettings: some View {
        PullRequestPanel {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Create as Draft", isOn: $draft)
                    .toggleStyle(.checkbox)
                    .font(.headline)
                    .disabled(saving)
                Text("Drafts can be marked ready for review later.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
        }
    }

    private var valid: Bool {
        !title.trimmed.isEmpty &&
            (mode == .edit || !head.trimmed.isEmpty) &&
            (!canEditBase || (!base.trimmed.isEmpty && !branchesMatch))
    }

    private var branchesMatch: Bool { !head.trimmed.isEmpty && head.trimmed == base.trimmed }

    private func close() {
        if let onDismiss {
            onDismiss()
        } else {
            dismiss()
        }
    }

    private func submit() async {
        guard valid, !saving else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            try await save(title.trimmed, description, base.trimmed, head.trimmed, draft)
            close()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct PullRequestBranchField: View {
    let title: String
    let prompt: String
    let branches: [String]
    @Binding var branch: String

    @State private var showsBranches = false
    @State private var search = ""

    private var matches: [String] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? branches : branches.filter { $0.localizedStandardContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.callout.weight(.semibold))
            HStack(spacing: 6) {
                TextField(title, text: $branch, prompt: Text(prompt))
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .help(branch)
                Button("Search \(title)", systemImage: "magnifyingglass") {
                    search = ""
                    showsBranches.toggle()
                }
                .labelStyle(.iconOnly)
                .help("Search \(title)")
                .popover(isPresented: $showsBranches, arrowEdge: .bottom) {
                    branchPicker
                }
            }
        }
    }

    private var branchPicker: some View {
        VStack(spacing: 0) {
            CustomTextField(url: $search, imageName: "magnifyingglass", placeholder: "Search branches", autofocus: true)
                .accessibilityLabel("Search \(title)")
                .padding(10)
                .onSubmit {
                    if let first = matches.first { choose(first) }
                }

            if matches.isEmpty {
                ContentUnavailableView("No Matching Branches", systemImage: "magnifyingglass")
            } else {
                List(matches, id: \.self) { name in
                    Button {
                        choose(name)
                    } label: {
                        HStack {
                            Text(name).font(.system(.body, design: .monospaced))
                            Spacer(minLength: 4)
                            if name == branch {
                                Image(systemName: "checkmark").accessibilityHidden(true)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.inset)
                .accessibilityLabel(title)
            }
        }
        .frame(width: 365, height: 300)
    }

    private func choose(_ name: String) {
        branch = name
        showsBranches = false
    }
}

struct PullRequestMessageSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let target: String
    var reviewEvents: [GitHubPullRequestReviewEvent] = []
    let submit: (GitHubPullRequestReviewEvent, String) async throws -> Void
    private let initialMessage: String

    @State private var event: GitHubPullRequestReviewEvent = .comment
    @State private var message: String
    @State private var sending = false
    @State private var error: String?

    init(
        title: String, target: String, reviewEvents: [GitHubPullRequestReviewEvent] = [],
        initialMessage: String = "",
        submit: @escaping (GitHubPullRequestReviewEvent, String) async throws -> Void
    ) {
        self.title = title
        self.target = target
        self.reviewEvents = reviewEvents
        self.submit = submit
        self.initialMessage = initialMessage
        _message = State(initialValue: initialMessage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(target).foregroundStyle(.secondary)
            if !reviewEvents.isEmpty {
                Picker("Review Outcome", selection: $event) {
                    ForEach(reviewEvents) { Text($0.title).tag($0) }
                }
                .disabled(sending)
            }
            TextEditor(text: $message)
                .font(.body)
                .frame(minHeight: 140)
                .border(Color(nsColor: .separatorColor))
                .accessibilityLabel(reviewEvents.isEmpty ? "Comment" : "Review Summary")
                .disabled(sending)

            if let error { PullRequestNotice(message: error) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.disabled(sending)
                Button(reviewEvents.isEmpty ? "Post Comment" : "Submit Review") {
                    Task {
                        guard !sending else { return }
                        sending = true
                        defer { sending = false }
                        do {
                            try await submit(event, message.trimmed)
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(sending || (event != .approve && (message.trimmed.isEmpty || message.trimmed == initialMessage.trimmed)))
                if sending { ProgressView().controlSize(.small).accessibilityLabel("Sending") }
            }
        }
        .padding(20)
        .frame(minWidth: 380, idealWidth: 540)
        .interactiveDismissDisabled(sending)
    }
}

extension String {
    fileprivate var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct PullRequestReviewersSheet: View {
    @Environment(\.dismiss) private var dismiss
    let service: GitHubPullRequestService
    let pr: GitHubPullRequest
    let onChanged: () async -> Void

    @State private var reviewer = ""
    @State private var isTeam = false
    @State private var saving = false
    @State private var error: String?
    @State private var requested: [GitHubPullRequestAuthor] = []
    @State private var remaining = 0
    @State private var suggestions: [GitHubPullRequestAuthor] = []
    @State private var suggestionError = false
    @State private var usingSuggestion = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Reviewers").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text("Request or remove reviews for #\(pr.number).").foregroundStyle(.secondary)

            Picker("Reviewer Type", selection: $isTeam) {
                Text("Person").tag(false)
                Text("Team").tag(true)
            }
            .pickerStyle(.segmented)
            .disabled(saving)
            HStack {
                CustomTextField(
                    url: $reviewer,
                    imageName: isTeam ? "person.2" : "magnifyingglass",
                    placeholder: isTeam ? "Team slug" : "GitHub username"
                )
                    .disabled(saving)
                Button("Request Review") { Task { await update(reviewerKey, team: isTeam, request: true) } }
                    .buttonStyle(.borderedProminent)
                    .disabled(saving || !validReviewer)
            }

            if let error { PullRequestNotice(message: error) }
            if !isTeam && !suggestions.isEmpty && !usingSuggestion {
                Menu("Suggested GitHub Users") {
                    ForEach(suggestions, id: \.displayName) { match in
                        Button(match.displayName) {
                            reviewer = match.displayName
                            usingSuggestion = true
                        }
                    }
                }
            }
            if suggestionError {
                Text("User search is unavailable. Enter the exact GitHub username.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            List {
                if requested.isEmpty { Text("No review requests to show.").foregroundStyle(.secondary) }
                ForEach(requested, id: \.reviewerKey) { person in
                    HStack {
                        Label(person.displayName, systemImage: person.login == nil ? "person.2" : "person")
                        Spacer()
                        Button("Remove Request") {
                            Task { await update(person.displayName, team: person.login == nil, request: false) }
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Remove review request for \(person.displayName)")
                        .disabled(saving)
                    }
                }
                if remaining > 0 {
                    Link("\(remaining) more on GitHub", destination: pr.url)
                }
            }
            .listStyle(.inset)
            .frame(minHeight: 150, idealHeight: 210)

            HStack {
                if saving { ProgressView().controlSize(.small).accessibilityLabel("Updating reviewers") }
                Spacer()
                Button("Done", role: .cancel) { dismiss() }.disabled(saving)
            }
        }
        .padding(20)
        .frame(minWidth: 380, idealWidth: 490)
        .onAppear {
            requested = pr.reviewRequests?.items.compactMap(\.requestedReviewer) ?? []
            remaining = max(0, (pr.reviewRequests?.totalCount ?? 0) - requested.count)
        }
        .task(id: SearchKey(query: reviewer, isTeam: isTeam)) { await findSuggestions() }
        .interactiveDismissDisabled(saving)
    }

    private struct SearchKey: Hashable {
        let query: String
        let isTeam: Bool
    }

    private func findSuggestions() async {
        suggestions = []
        suggestionError = false
        if usingSuggestion {
            usingSuggestion = false
            return
        }
        guard !isTeam, reviewerKey.count >= 2, validReviewer else { return }
        let query = reviewerKey
        do {
            try await Task.sleep(for: .milliseconds(300))
            let results = try await service.searchReviewers(query)
            guard !Task.isCancelled, reviewerKey == query, !isTeam else { return }
            suggestions = results
        } catch {
            guard !Task.isCancelled else { return }
            suggestionError = true
        }
    }

    private var reviewerKey: String {
        let input = reviewer.trimmed
        if isTeam {
            return input.split(separator: "/").last.map(String.init) ?? input
        }
        return input.hasPrefix("@") ? String(input.dropFirst()) : input
    }

    private var validReviewer: Bool {
        !reviewerKey.isEmpty && reviewerKey.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
    }

    private func update(_ value: String, team: Bool, request: Bool) async {
        guard !saving else { return }
        saving = true
        error = nil
        defer { saving = false }

        do {
            try await service.setReviewRequest(number: pr.number, reviewer: value, isTeam: team, requested: request)
            let newReviewer = GitHubPullRequestAuthor(login: team ? nil : value, name: team ? value : nil)
            requested.removeAll { $0.displayName.lowercased() == value.lowercased() && ($0.login == nil) == team }
            if request { requested.append(newReviewer) }
            reviewer = ""
            await onChanged()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private extension GitHubPullRequestAuthor {
    var reviewerKey: String { login.map { "user/\($0.lowercased())" } ?? "team/\(displayName.lowercased())" }
}
