import SwiftUI

struct GitHubResource<Value, Content: View>: View {
    let revision: UUID
    let loadingLabel: String
    let load: () async throws -> Value
    @ViewBuilder let content: (Value) -> Content

    @State private var value: Value?
    @State private var error: String?
    @State private var attempt = 0

    private struct Request: Hashable {
        let revision: UUID
        let attempt: Int
    }

    var body: some View {
        Group {
            if let error {
                ContentUnavailableView {
                    Label("Couldn’t Load \(loadingLabel)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error).textSelection(.enabled)
                } actions: {
                    Button("Try Again") { attempt += 1 }
                }
            } else if let value {
                content(value)
            } else {
                ProgressView("Loading \(loadingLabel.lowercased())…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: Request(revision: revision, attempt: attempt)) {
            error = nil
            value = nil
            do {
                let result = try await load()
                guard !Task.isCancelled else { return }
                value = result
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
    }
}

struct PullRequestCommitsPane: View {
    let service: GitHubPullRequestService
    let pr: GitHubPullRequest
    let reloadID: UUID

    @State private var selectedCommit: GitHubPullRequestCommit?

    var body: some View {
        if let selectedCommit {
            commitDetail(selectedCommit)
                .id(selectedCommit.oid)
        } else {
            GitHubResource(revision: reloadID, loadingLabel: "Commits", load: { try await service.commits(number: pr.number) }) { commits in
                if commits.isEmpty {
                    ContentUnavailableView("No Commits", systemImage: "point.3.connected.trianglepath.dotted")
                } else {
                    List(commits) { commit in
                        Button {
                            selectedCommit = commit
                        } label: {
                            HStack {
                                commitTitle(commit)
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(.secondary)
                                    .accessibilityHidden(true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 5)
                    }
                    .listStyle(.inset)
                    .accessibilityLabel("Pull Request Commits")
                }
            }
        }
    }

    private func commitTitle(_ commit: GitHubPullRequestCommit) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(commit.headline)
                .font(.title3.weight(.semibold))
                .lineLimit(2)
            HStack(spacing: 9) {
                Text(commit.oid.prefix(7))
                    .font(.system(.subheadline, design: .monospaced).weight(.medium))
                    .fixedSize()
                if let author = commit.author {
                    let attribution = [author.name, author.date?.formatted(date: .abbreviated, time: .omitted)]
                        .compactMap { $0 }
                        .joined(separator: " · ")
                    Text(attribution)
                        .font(.subheadline)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(.secondary)
        }
    }

    private func commitDetail(_ commit: GitHubPullRequestCommit) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Button("Commits", systemImage: "chevron.left") { selectedCommit = nil }
                    Spacer()
                    Link("Open on GitHub", destination: commit.url).font(.callout)
                }
                commitTitle(commit).accessibilityAddTraits(.isHeader)
            }
            .padding(12)
            PullRequestSectionRule()

            GitHubResource(revision: reloadID, loadingLabel: "Commit", load: { try await service.commitDetails(commit.oid) }) { details in
                GitHubCommitContents(details: details)
            }
        }
    }
}

struct GitHubCommitContents: View {
    let details: GitHubCommitDetails
    @State private var showsMessage = false

    private var messageBody: String {
        details.commit.message.split(separator: "\n", maxSplits: 1).dropFirst().first
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !messageBody.isEmpty {
                DisclosureGroup("Commit Message", isExpanded: $showsMessage) {
                    ScrollView {
                        Text(details.commit.message)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 140)
                    .padding(.top, 4)
                }
                .padding(12)
                PullRequestSectionRule()
            }

            GitHubCommitFiles(details: details)
        }
    }
}

struct GitHubCommitFiles: View {
    let details: GitHubCommitDetails
    @State private var file: String?

    var body: some View {
        if let files = details.files, !files.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if files.count >= GitHubCommitDetails.fileLimit {
                    Label("GitHub returns up to \(GitHubCommitDetails.fileLimit.formatted()) changed files per commit.", systemImage: "info.circle")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(10)
                }
                PullRequestFileBrowser(
                    files: files, total: files.count,
                    additions: details.stats?.additions ?? files.reduce(0) { $0 + $1.additions },
                    deletions: details.stats?.deletions ?? files.reduce(0) { $0 + $1.deletions },
                    selectedFile: $file
                )
            }
        } else {
            ContentUnavailableView("No Changed Files", systemImage: "doc")
        }
    }
}

struct PullRequestChecksPane: View {
    let service: GitHubPullRequestService
    let pr: GitHubPullRequest
    let reloadID: UUID

    var body: some View {
        GitHubResource(revision: reloadID, loadingLabel: "Checks", load: {
            try await service.checks(number: pr.number, head: pr.headRefOid)
        }) { checks in
            if checks.isEmpty {
                ContentUnavailableView(
                    "No Checks Reported", systemImage: "checkmark.seal",
                    description: Text("GitHub has no check results for commit \(pr.headRefOid.prefix(7)).")
                )
            } else {
                VStack(spacing: 0) {
                    HStack {
                        Text("\(checks.count) checks")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("\(checks.filter(\.isRequired).count) required")
                            .font(.subheadline)
                        Spacer(minLength: 0)
                        Text(pr.headRefOid.prefix(7)).font(.system(.subheadline, design: .monospaced))
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, PullRequestAppearance.detailInset)
                    .padding(.vertical, 12)
                    PullRequestSectionRule()
                    let ordered = checks.sorted {
                        ($0.isRequired ? 0 : 1, $0.name, $0.id) < ($1.isRequired ? 0 : 1, $1.name, $1.id)
                    }
                    List(ordered) { check in
                        VStack(spacing: 0) {
                            checkRow(check)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 7)
                            if ordered.last?.id != check.id { PullRequestSectionRule() }
                        }
                        .listRowInsets(EdgeInsets(top: 0, leading: PullRequestAppearance.detailInset, bottom: 0, trailing: PullRequestAppearance.detailInset))
                        .listRowSeparator(.hidden)
                    }
                    .listStyle(.plain)
                    .accessibilityLabel("Pull Request Checks")
                }
            }
        }
    }

    private func checkRow(_ check: GitHubPullRequestCheck) -> some View {
        let title = check.result.replacingOccurrences(of: "_", with: " ").capitalized
        let status: PullRequestStatus = switch check.result {
        case "SUCCESS": PullRequestStatus(title: title, icon: "checkmark.circle", tone: .positive)
        case "FAILURE", "ERROR", "TIMED_OUT", "STARTUP_FAILURE", "ACTION_REQUIRED":
            PullRequestStatus(title: title, icon: "exclamationmark.circle", tone: .negative)
        case "CANCELLED", "SKIPPED", "STALE", "NEUTRAL":
            PullRequestStatus(title: title, icon: "minus.circle", tone: .neutral)
        default:
            PullRequestStatus(title: title, icon: "clock", tone: .caution)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                checkName(check).fixedSize()
                Spacer(minLength: 8)
                PullRequestStatusBadge(status: status).fixedSize()
            }
            VStack(alignment: .leading, spacing: 6) {
                checkName(check)
                PullRequestStatusBadge(status: status)
            }
        }
        .padding(.vertical, 5)
    }

    private func checkName(_ check: GitHubPullRequestCheck) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let url = check.targetURL {
                    Link(check.name, destination: url)
                } else {
                    Text(check.name)
                }
            }
            .font(.title3.weight(.semibold))

            let metadata = [check.workflowName, check.isRequired ? "Required" : nil].compactMap { $0 }
            if !metadata.isEmpty {
                Text(metadata.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct PullRequestFilesPane: View {
    let service: GitHubPullRequestService
    let pr: GitHubPullRequest
    let reloadID: UUID
    let canComment: Bool
    @Binding var selectedFile: String?
    let addComment: (String, Int, String) -> Void

    var body: some View {
        GitHubResource(revision: reloadID, loadingLabel: "Files", load: { try await service.files(for: pr) }) { files in
            Group {
                if files.isEmpty {
                    ContentUnavailableView("No File Changes", systemImage: "doc")
                } else {
                    VStack(spacing: 0) {
                        if files.count < pr.changedFiles {
                            ViewThatFits(in: .horizontal) {
                                HStack {
                                    Text("GitHub returned \(files.count) of \(pr.changedFiles) changed files.").fixedSize()
                                    Link("Open Full File List", destination: pr.url.appending(path: "files")).fixedSize()
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("GitHub returned \(files.count) of \(pr.changedFiles) changed files.")
                                    Link("Open Full File List", destination: pr.url.appending(path: "files"))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                        }

                        PullRequestFileBrowser(
                            files: files, total: pr.changedFiles, additions: pr.additions, deletions: pr.deletions,
                            selectedFile: $selectedFile, addComment: canComment ? addComment : nil
                        )
                    }
                }
            }
            .onChange(of: files.map(\.id), initial: true) {
                if let selectedFile, !files.contains(where: { $0.id == selectedFile }) {
                    self.selectedFile = nil
                }
            }
        }
    }
}

private struct PullRequestFileBrowser: View {
    let files: [GitHubPullRequestFile]
    let total: Int
    let additions: Int
    let deletions: Int
    @Binding var selectedFile: String?
    var addComment: ((String, Int, String) -> Void)?

    @State private var search = ""
    @FocusState private var focus: Focus?

    private enum Focus { case list, preview }

    private var visible: [GitHubPullRequestFile] {
        search.isEmpty ? files : files.filter {
            $0.filename.localizedStandardContains(search) || ($0.previousFilename?.localizedStandardContains(search) ?? false)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let file = files.first { $0.filename == selectedFile }
            if geometry.size.width >= 720 {
                HSplitView {
                    fileList.frame(minWidth: 190, idealWidth: 235, maxWidth: 310, maxHeight: .infinity)
                    if let file {
                        fileDetail(file, compact: false).frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ContentUnavailableView("Select a Changed File", systemImage: "doc")
                            .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            } else if let file {
                fileDetail(file, compact: true)
                    .focusable(interactions: .edit)
                    .focused($focus, equals: .preview)
                    .focusEffectDisabled()
                    .defaultFocus($focus, .preview)
                    .task {
                        await Task.yield()
                        focus = .preview
                    }
                    .onKeyPress(keys: [.upArrow, .downArrow]) { event in
                        moveSelection(by: event.key == .upArrow ? -1 : 1)
                        return .handled
                    }
            } else {
                fileList
            }
        }
    }

    private var fileList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(total) files")
                    .font(.headline)
                Spacer()
                PullRequestChangeCounts(additions: additions, deletions: deletions)
            }
            .padding([.top, .horizontal], 10)
            CustomTextField(url: $search, imageName: "magnifyingglass", placeholder: "Filter changed files")
                .padding(10)

            if visible.isEmpty {
                ContentUnavailableView("No Matching Files", systemImage: "magnifyingglass")
            } else {
                List(visible, selection: $selectedFile) { file in
                    let path = file.filename as NSString
                    HStack(alignment: .top, spacing: 8) {
                        RepositoryFileIcon(path: file.filename, isSelected: selectedFile == file.filename)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(path.lastPathComponent)
                                .font(.system(.body, design: .monospaced).weight(.semibold))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if !path.deletingLastPathComponent.isEmpty {
                                Text(path.deletingLastPathComponent)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            HStack(spacing: 8) {
                                Text(file.status.capitalized)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                PullRequestChangeCounts(
                                    additions: file.additions,
                                    deletions: file.deletions,
                                    selected: selectedFile == file.filename
                                )
                            }
                        }
                    }
                    .padding(.vertical, 3)
                    .help(file.filename)
                    .accessibilityElement(children: .combine)
                    .tag(file.filename)
                }
                .listStyle(.inset)
                .accessibilityLabel("Changed Files")
                .focused($focus, equals: .list)
                .task { focus = .list }
            }
        }
    }

    private func fileDetail(_ file: GitHubPullRequestFile, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                if compact {
                    HStack {
                        Button("Changed Files", systemImage: "chevron.left") { selectedFile = nil }
                            .keyboardShortcut("[", modifiers: .command)
                        Spacer()
                        Button("Previous File", systemImage: "chevron.up") { moveSelection(by: -1) }
                            .disabled(adjacentFile(by: -1) == nil)
                            .labelStyle(.iconOnly)
                        Button("Next File", systemImage: "chevron.down") { moveSelection(by: 1) }
                            .disabled(adjacentFile(by: 1) == nil)
                            .labelStyle(.iconOnly)
                    }
                }
                HStack(alignment: .top, spacing: 8) {
                    RepositoryFileIcon(path: file.filename)
                    Text(file.filename)
                        .font(.system(.title3, design: .monospaced).weight(.semibold))
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .help(file.filename)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)
                }
                if let previous = file.previousFilename {
                    Text("Previously \(previous)").font(.subheadline).foregroundStyle(.secondary)
                }
                if let blob = file.blobURL {
                    Link("Open File on GitHub", destination: blob).font(.subheadline)
                }
            }
            .padding(10)
            Divider()
            PullRequestPatchView(file: file, canComment: addComment != nil) { line, side in
                addComment?(file.filename, line, side)
            }
            .id(file.filename)
        }
    }

    private func adjacentFile(by offset: Int) -> String? {
        guard let selectedFile else { return nil }
        let candidates = visible.contains(where: { $0.id == selectedFile }) ? visible : files
        guard let index = candidates.firstIndex(where: { $0.id == selectedFile }),
              candidates.indices.contains(index + offset) else { return nil }
        return candidates[index + offset].id
    }

    private func moveSelection(by offset: Int) {
        if let next = adjacentFile(by: offset) { selectedFile = next }
    }
}

private struct PullRequestPatchView: View {
    let file: GitHubPullRequestFile
    let canComment: Bool
    let addComment: (Int, String) -> Void

    @State private var diff: FileDiff?

    var body: some View {
        Group {
            if file.patch == nil {
                ContentUnavailableView {
                    Label("Text Diff Unavailable", systemImage: "doc.questionmark")
                } description: {
                    Text("GitHub may omit patches for binary or large files.")
                }
            } else if let diff {
                DiffRendererView(
                    diff: diff,
                    file: ChangedFile(path: file.filename, status: file.status.capitalized, isStaged: false),
                    presentation: .workspace,
                    prefersTextPatch: true,
                    lineAction: inlineAction
                )
            } else {
                ProgressView("Preparing diff…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: file.patch) {
            diff = file.patch.map { FileDiff(pullRequestPatch: $0, status: file.status) }
        }
    }

    private var inlineAction: ((DiffLine) -> (() -> Void)?)? {
        canComment ? { line in commentAction(for: line) } : nil
    }

    private func commentAction(for line: DiffLine) -> (() -> Void)? {
        if let number = line.newLineNumber { return { addComment(number, "RIGHT") } }
        if let number = line.oldLineNumber { return { addComment(number, "LEFT") } }
        return nil
    }
}
