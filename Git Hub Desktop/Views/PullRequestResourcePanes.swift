import SwiftUI

private struct PullRequestResource<Value, Content: View>: View {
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

    var body: some View {
        PullRequestResource(revision: reloadID, loadingLabel: "Commits", load: { try await service.commits(number: pr.number) }) { commits in
            if commits.isEmpty {
                ContentUnavailableView("No Commits", systemImage: "point.3.connected.trianglepath.dotted")
            } else {
                List(commits) { commit in
                    VStack(alignment: .leading, spacing: 6) {
                        Link(commit.headline, destination: commit.url)
                            .font(.title3.weight(.semibold))
                            .lineLimit(2)

                        HStack(spacing: 9) {
                            Text(commit.oid.prefix(7))
                                .font(.system(.subheadline, design: .monospaced).weight(.medium))
                                .textSelection(.enabled)
                                .fixedSize()
                            if let author = commit.author {
                                Text("\(author.name ?? "Unknown author") · \(author.date.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.subheadline)
                                    .lineLimit(1)
                            }
                        }
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 5)
                }
                .listStyle(.inset)
                .accessibilityLabel("Pull Request Commits")
            }
        }
    }
}

struct PullRequestChecksPane: View {
    let service: GitHubPullRequestService
    let pr: GitHubPullRequest
    let reloadID: UUID

    var body: some View {
        PullRequestResource(revision: reloadID, loadingLabel: "Checks", load: {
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
                    Divider()
                    List(checks.sorted { ($0.isRequired ? 0 : 1, $0.name, $0.id) < ($1.isRequired ? 0 : 1, $1.name, $1.id) }) { check in
                        checkRow(check)
                    }
                    .listStyle(.inset)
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
    @State private var search = ""

    var body: some View {
        PullRequestResource(revision: reloadID, loadingLabel: "Files", load: { try await service.files(for: pr) }) { files in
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
                        fileWorkspace(files)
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

    private func fileWorkspace(_ files: [GitHubPullRequestFile]) -> some View {
        GeometryReader { geometry in
            let file = files.first { $0.filename == selectedFile }
            if geometry.size.width >= 720 {
                HSplitView {
                    fileList(files).frame(minWidth: 190, idealWidth: 235, maxWidth: 310)
                    if let file {
                        fileDetail(file, compact: false).frame(minWidth: 340)
                    } else {
                        ContentUnavailableView("Select a Changed File", systemImage: "doc")
                            .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            } else if let file {
                fileDetail(file, compact: true)
            } else {
                fileList(files)
            }
        }
    }

    private func fileList(_ files: [GitHubPullRequestFile]) -> some View {
        let visible = search.isEmpty ? files : files.filter {
            $0.filename.localizedStandardContains(search) || ($0.previousFilename?.localizedStandardContains(search) ?? false)
        }
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(pr.changedFiles) files")
                    .font(.headline)
                Spacer()
                PullRequestChangeCounts(additions: pr.additions, deletions: pr.deletions)
            }
            .padding([.top, .horizontal], 10)
            TextField("Filter changed files", text: $search)
                .textFieldStyle(.roundedBorder)
                .padding(10)

            if visible.isEmpty {
                ContentUnavailableView("No Matching Files", systemImage: "magnifyingglass")
            } else {
                List(visible, selection: $selectedFile) { file in
                    let path = file.filename as NSString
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
                    .padding(.vertical, 3)
                    .help(file.filename)
                    .accessibilityElement(children: .combine)
                    .tag(file.filename)
                }
                .listStyle(.inset)
                .accessibilityLabel("Changed Files")
            }
        }
    }

    private func fileDetail(_ file: GitHubPullRequestFile, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                if compact {
                    Button("Changed Files", systemImage: "chevron.left") { selectedFile = nil }
                        .keyboardShortcut("[", modifiers: .command)
                }
                Text(file.filename)
                    .font(.system(.title3, design: .monospaced).weight(.semibold))
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(file.filename)
                    .textSelection(.enabled)
                    .accessibilityAddTraits(.isHeader)
                if let previous = file.previousFilename {
                    Text("Previously \(previous)").font(.subheadline).foregroundStyle(.secondary)
                }
                if let blob = file.blobURL {
                    Link("Open File on GitHub", destination: blob).font(.subheadline)
                }
            }
            .padding(10)
            Divider()
            PullRequestPatchView(file: file, canComment: canComment) { line, side in
                addComment(file.filename, line, side)
            }
            .id(file.filename)
        }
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
