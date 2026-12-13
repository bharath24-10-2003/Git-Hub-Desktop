import AppKit
import SwiftUI

struct PullRequestNavigation {
    enum Section: String, CaseIterable, Identifiable {
        case description = "Description"
        case comments = "Comments"
        case commits = "Commits"
        case files = "Files"
        case checks = "Checks"

        var id: Self { self }
    }

    var section: Section = .description
    var file: String?
}

struct PullRequestDetailView: View {
    let service: GitHubPullRequestService
    let number: Int
    let refreshID: UUID
    let remoteBranches: [String]
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Binding var navigation: PullRequestNavigation
    @Binding var commentDraft: String
    let onListChange: () async -> Void

    @State private var pullRequest: GitHubPullRequest?
    @State private var reloadID = UUID()
    @State private var requestID = UUID()
    @State private var refreshing = true
    @State private var error: String?
    @State private var actionError: String?
    @State private var successMessage: String?
    @State private var sending = false
    @State private var sheet: Editor?
    @State private var confirmation: Change?

    private var canReload: Bool { !refreshing && !sending && sheet == nil && confirmation == nil }

    private enum Editor: Identifiable {
        case edit, review, reviewers
        case reply(GitHubPullRequestActivity)
        case inline(path: String, line: Int, side: String)

        var id: String {
            switch self {
            case .edit: "edit"
            case .review: "review"
            case .reviewers: "reviewers"
            case .reply(let comment): "reply-\(comment.id)"
            case .inline(let path, let line, let side): "\(path)-\(line)-\(side)"
            }
        }
    }

    private enum Change: Identifiable {
        case close, reopen, draft, ready, dequeue, enqueue, disableAutoMerge
        case merge(GitHubPullRequestMergeMethod)
        case autoMerge(GitHubPullRequestMergeMethod?)

        var id: String { title }

        var title: String {
            switch self {
            case .close: "Close Pull Request"
            case .reopen: "Reopen Pull Request"
            case .draft: "Convert to Draft"
            case .ready: "Mark Ready for Review"
            case .dequeue: "Leave Merge Queue"
            case .enqueue: "Join Merge Queue"
            case .disableAutoMerge: "Disable Auto-Merge"
            case .merge(let method): method.title
            case .autoMerge(let method):
                if let method { "Enable Auto-Merge (\(method.title))" } else { "Enable Auto-Merge" }
            }
        }

        var needsConfirmation: Bool {
            switch self {
            case .merge, .autoMerge, .enqueue: true
            default: false
            }
        }
    }

    var body: some View {
        Group {
            if let pr = pullRequest {
                VStack(spacing: 0) {
                    header(pr)
                    PullRequestSectionRule()
                    content(pr)
                        .pullToReload(enabled: canReload) {
                            guard canReload else { return }
                            await refresh()
                            if !Task.isCancelled { await onListChange() }
                        }
                }
                .sheet(item: $sheet) {
                    editor($0, for: pr)
                        .buttonBorderShape(.capsule)
                }
                .alert(
                    confirmation?.title ?? "Merge Pull Request",
                    isPresented: Binding(
                        get: { confirmation != nil },
                        set: { if !$0 { confirmation = nil } }
                    ),
                    presenting: confirmation
                ) { change in
                    Button("Cancel", role: .cancel) {}
                    Button(change.title) { Task { await perform(change, on: pr) } }
                } message: { change in
                    let target = "\(service.repository.nameWithOwner):\(pr.baseRefName)"
                    switch change {
                    case .enqueue, .autoMerge:
                        Text("GitHub will merge #\(pr.number) into \(target) after the repository’s requirements are met.")
                    default:
                        Text("Merge #\(pr.number) at \(String(pr.headRefOid.prefix(7))) into \(target).")
                    }
                }
            } else if let error {
                ContentUnavailableView {
                    Label("Couldn’t Load Pull Request #\(number)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error).textSelection(.enabled)
                } actions: {
                    Button("Try Again") { Task { await refresh() } }
                }
            } else {
                ProgressView("Loading pull request #\(number)…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .blocksWorkspaceCommands(sending || sheet != nil || confirmation != nil)
        .task(id: refreshID) { await refresh() }
    }

    private var canAct: Bool { !sending && !refreshing && error == nil }

    private func header(_ pr: GitHubPullRequest) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 9) {
                        Text("#\(pr.number)")
                            .font(.system(.callout, design: .monospaced).weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        PullRequestStatusBadge(status: .lifecycle(pr.displayState))
                    }
                    Text(pr.title)
                        .font(.largeTitle.bold())
                        .lineLimit(3, reservesSpace: false)
                        .help(pr.title)
                        .textSelection(.enabled)
                        .accessibilityAddTraits(.isHeader)

                    branchRoute(pr)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                actionMenu(pr)
            }

            if pr.isOpen {
                mergeReadiness(pr)
            }

            Picker("Pull Request Detail", selection: $navigation.section) {
                ForEach(PullRequestNavigation.Section.allCases) { pane in
                    Text(pane == .files ? "Files (\(pr.changedFiles))" : pane.rawValue).tag(pane)
                }
            }
            .workspaceTabPickerStyle()
            .labelsHidden()

            if refreshing || sending {
                ProgressView(sending ? "Updating pull request…" : "Refreshing pull request…")
                    .controlSize(.small)
            }
            if let error {
                PullRequestNotice(message: error) { Task { await refresh() } }
            }
            if let actionError {
                PullRequestNotice(message: actionError)
            }
            if let successMessage {
                Label(successMessage, systemImage: "checkmark.circle")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(contrast == .increased ? Color.primary : PullRequestTone.positive.color(in: scheme))
            }
        }
        .padding(.horizontal, PullRequestAppearance.detailInset)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func mergeReadiness(_ pr: GitHubPullRequest) -> some View {
        let status = mergeStatus(pr)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                readinessLabel(status, review: reviewStatus(pr, beside: status))
                Spacer(minLength: 0)
                mergeControls(pr).fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                readinessLabel(status, review: reviewStatus(pr, beside: status))
                mergeControls(pr)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(status.tone.color(in: scheme).opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }

    private func readinessLabel(_ status: PullRequestStatus, review: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(status.title, systemImage: status.icon)
                .font(.headline)
                .foregroundStyle(contrast == .increased ? Color.primary : status.tone.color(in: scheme))
            if let review {
                Text(review).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func mergeStatus(_ pr: GitHubPullRequest) -> PullRequestStatus {
        if pr.isDraft { return PullRequestStatus(title: "Draft Pull Request", icon: "circle.dashed", tone: .neutral) }
        if pr.isInMergeQueue == true { return PullRequestStatus(title: "In Merge Queue", icon: "list.number", tone: .neutral) }
        if pr.autoMergeRequest != nil { return PullRequestStatus(title: "Auto-Merge Enabled", icon: "clock", tone: .neutral) }
        if pr.mergeStateStatus == "DIRTY" {
            return PullRequestStatus(title: "Merge Conflicts", icon: "exclamationmark.triangle", tone: .negative)
        }
        if pr.mergeStateStatus == "BEHIND" {
            return PullRequestStatus(title: "Base Branch Has New Commits", icon: "arrow.down", tone: .caution)
        }
        if pr.reviewDecision == "CHANGES_REQUESTED" {
            return PullRequestStatus(title: "Changes Requested", icon: "exclamationmark.bubble", tone: .negative)
        }
        if pr.reviewDecision == "REVIEW_REQUIRED" {
            return PullRequestStatus(title: "Review Required", icon: "person.badge.clock", tone: .caution)
        }
        switch pr.mergeStateStatus {
        case "BLOCKED": return PullRequestStatus(title: "Merge Requirements Pending", icon: "lock", tone: .caution)
        case "UNKNOWN": return PullRequestStatus(title: "GitHub Is Checking Mergeability", icon: "clock", tone: .neutral)
        case "UNSTABLE": return PullRequestStatus(title: "Some Checks Need Attention", icon: "exclamationmark.circle", tone: .caution)
        case "HAS_HOOKS": return PullRequestStatus(title: "Merge Hooks Apply", icon: "info.circle", tone: .neutral)
        default:
            if pr.isMergeQueueEnabled == true {
                return PullRequestStatus(title: "Merge Queue Required", icon: "list.number", tone: .caution)
            }
            if pr.mergeStateStatus == "CLEAN" {
                return PullRequestStatus(title: "Ready to Merge", icon: "checkmark.circle", tone: .positive)
            }
            return PullRequestStatus(title: "Merge Status Unavailable", icon: "questionmark.circle", tone: .neutral)
        }
    }

    private func reviewStatus(_ pr: GitHubPullRequest, beside status: PullRequestStatus) -> String? {
        switch pr.reviewDecision {
        case "APPROVED": "Approved"
        case "CHANGES_REQUESTED": status.title == "Changes Requested" ? nil : "Changes requested"
        case "REVIEW_REQUIRED": status.title == "Review Required" ? nil : "Review required"
        default: nil
        }
    }

    private func branchRoute(_ pr: GitHubPullRequest) -> some View {
        let source = Text(sourceBranch(pr)).foregroundStyle(.secondary)
        let target = Text(pr.baseRefName).fontWeight(.semibold)
        return Text("\(source) into \(target)")
            .font(.system(.callout, design: .monospaced))
            .lineLimit(2)
            .truncationMode(.middle)
            .help("\(sourceBranch(pr)) → \(pr.baseRefName)")
            .textSelection(.enabled)
    }

    private func sourceBranch(_ pr: GitHubPullRequest) -> String {
        if let fork = pr.headRepository?.nameWithOwner, fork != service.repository.nameWithOwner {
            return "\(fork):\(pr.headRefName)"
        }
        return pr.headRefName
    }

    private func actionMenu(_ pr: GitHubPullRequest) -> some View {
        Menu {
            Button("Open on GitHub") { openURL(pr.url) }
            Button("Copy Pull Request Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(pr.url.absoluteString, forType: .string)
            }
            if pr.viewerCanUpdate || pr.canRequestReview || pr.viewerCanClose || pr.viewerCanReopen || pr.canSubmitReview {
                Divider()
                Group {
                    if pr.viewerCanUpdate {
                        Button("Edit Pull Request…") { sheet = .edit }
                        if pr.isOpen { actionButton(pr.isDraft ? .ready : .draft, pr: pr) }
                    }
                    if pr.canRequestReview {
                        Button("Manage Reviewers…") { sheet = .reviewers }
                    }
                    if pr.canSubmitReview {
                        Button("Submit Review…") { sheet = .review }
                    }
                    if pr.isOpen && pr.viewerCanClose { actionButton(.close, pr: pr) }
                    if pr.state == "CLOSED" && pr.viewerCanReopen { actionButton(.reopen, pr: pr) }
                }
                .disabled(!canAct)
            }
        } label: {
            Label("Pull Request Actions", systemImage: "ellipsis.circle")
        }
        .labelStyle(.iconOnly)
        .menuStyle(.borderedButton)
        .controlSize(.large)
        .fixedSize()
        .help("Pull Request Actions")
    }

    @ViewBuilder
    private func mergeControls(_ pr: GitHubPullRequest) -> some View {
        if pr.canMerge && !pr.repository.methods.isEmpty ||
            pr.viewerCanEnableAutoMerge == true || pr.viewerCanDisableAutoMerge == true ||
            (pr.repository.canWrite && pr.isMergeQueueEnabled == true && !pr.isDraft) {
            Menu("Merge Options", systemImage: "arrow.triangle.merge") {
                if pr.canMerge {
                    ForEach(pr.repository.methods) { method in actionButton(.merge(method), pr: pr) }
                }
                if pr.isInMergeQueue == true && pr.repository.canWrite {
                    actionButton(.dequeue, pr: pr)
                } else if pr.isMergeQueueEnabled == true && pr.repository.canWrite && ["CLEAN", "HAS_HOOKS", "UNSTABLE"].contains(pr.mergeStateStatus) {
                    actionButton(.enqueue, pr: pr)
                }
                if pr.viewerCanDisableAutoMerge == true && pr.autoMergeRequest != nil {
                    actionButton(.disableAutoMerge, pr: pr)
                } else if pr.viewerCanEnableAutoMerge == true && pr.autoMergeRequest == nil {
                    if pr.isMergeQueueEnabled == true {
                        actionButton(.autoMerge(nil), pr: pr)
                    } else {
                        ForEach(pr.repository.methods) { method in actionButton(.autoMerge(method), pr: pr) }
                    }
                }
            }
            .menuStyle(.borderedButton)
            .disabled(!canAct || !hasMergeAction(pr))
            .help("Merge, schedule auto-merge, or manage the merge queue")
        }
    }

    private func hasMergeAction(_ pr: GitHubPullRequest) -> Bool {
        (pr.canMerge && !pr.repository.methods.isEmpty) ||
            (pr.viewerCanEnableAutoMerge == true && (pr.isMergeQueueEnabled == true || !pr.repository.methods.isEmpty)) ||
            (pr.viewerCanDisableAutoMerge == true && pr.autoMergeRequest != nil) ||
            (pr.repository.canWrite && (pr.isInMergeQueue == true ||
                (pr.isMergeQueueEnabled == true && ["CLEAN", "HAS_HOOKS", "UNSTABLE"].contains(pr.mergeStateStatus))))
    }

    private func actionButton(_ change: Change, pr: GitHubPullRequest) -> some View {
        Button(change.needsConfirmation ? "\(change.title)…" : change.title) {
            if change.needsConfirmation {
                confirmation = change
            } else {
                Task { await perform(change, on: pr) }
            }
        }
    }

    @ViewBuilder
    private func content(_ pr: GitHubPullRequest) -> some View {
        switch navigation.section {
        case .description:
            PullRequestDescriptionPane(pr: pr)
        case .comments:
            PullRequestCommentsPane(
                service: service, pr: pr, reloadID: reloadID, commentDraft: $commentDraft, canAct: canAct,
                onReview: { sheet = .review },
                onReply: { sheet = .reply($0) },
                onThreadChanged: { reloadID = UUID() },
                onPost: { message in
                    try await service.postComment(number: number, body: message)
                    reloadID = UUID()
                }
            )
        case .commits:
            PullRequestCommitsPane(service: service, pr: pr, reloadID: reloadID)
        case .files:
            PullRequestFilesPane(
                service: service, pr: pr, reloadID: reloadID, canComment: canAct && pr.isOpen, selectedFile: $navigation.file
            ) { path, line, side in
                sheet = .inline(path: path, line: line, side: side)
            }
        case .checks:
            PullRequestChecksPane(service: service, pr: pr, reloadID: reloadID)
        }
    }

    @ViewBuilder
    private func editor(_ editor: Editor, for pr: GitHubPullRequest) -> some View {
        switch editor {
        case .edit:
            PullRequestForm(
                mode: .edit,
                title: pr.title,
                description: pr.body,
                head: sourceBranch(pr),
                base: pr.baseRefName,
                canEditBase: pr.isOpen,
                branches: remoteBranches,
                loadBranches: pr.isOpen ? { try await service.branches() } : nil
            ) { title, description, base, _, _ in
                let newBase = pr.isOpen && base != pr.baseRefName ? base : nil
                try await service.edit(number: number, title: title, body: description, base: newBase)
                await refresh()
                await onListChange()
            }
        case .review:
            PullRequestMessageSheet(
                title: "Submit Review",
                target: "Pull request #\(number) · Commit \(pr.headRefOid.prefix(7))",
                reviewEvents: pr.viewerDidAuthor ? [.comment] : GitHubPullRequestReviewEvent.allCases
            ) { event, body in
                try await service.requireCurrentRevision(pr)
                try await service.submitReview(number: number, head: pr.headRefOid, event: event, body: body)
                await refresh()
                successMessage = "Review submitted."
            }
        case .inline(let path, let line, let side):
            PullRequestMessageSheet(title: "Comment on Line", target: "\(path) · \(side == "LEFT" ? "Original" : "New") line \(line)") { _, body in
                try await service.requireCurrentRevision(pr)
                try await service.addInlineComment(number: number, head: pr.headRefOid, file: path, line: line, side: side, body: body)
                reloadID = UUID()
                successMessage = "Line comment posted. View it in Comments."
            }
        case .reply(let comment):
            let login = comment.user?.login
            let inline = comment.path != nil
            PullRequestMessageSheet(
                title: inline ? "Reply to Review Comment" : "Reply with Mention",
                target: login ?? "Review comment",
                initialMessage: inline ? "" : login.map { "@\($0) " } ?? ""
            ) { _, body in
                try await service.postComment(number: number, body: body, replyingTo: inline ? comment.id : nil)
                reloadID = UUID()
            }
        case .reviewers:
            PullRequestReviewersSheet(service: service, pr: pr) { await refresh() }
        }
    }

    private func refresh() async {
        let id = UUID()
        requestID = id
        refreshing = true
        error = nil
        defer {
            if id == requestID { refreshing = false }
        }
        do {
            let updated = try await service.details(number: number)
            guard id == requestID, !Task.isCancelled else { return }
            pullRequest = updated
            reloadID = UUID()
        } catch {
            guard id == requestID, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }

    private func perform(_ change: Change, on pr: GitHubPullRequest) async {
        guard canAct else { return }
        sending = true
        actionError = nil
        successMessage = nil
        defer { sending = false }

        do {
            if change.needsConfirmation { try await service.requireCurrentRevision(pr) }
            switch change {
            case .close: try await service.setOpen(number: number, open: false)
            case .reopen: try await service.setOpen(number: number, open: true)
            case .draft: try await service.setDraft(pr, draft: true)
            case .ready: try await service.setDraft(pr, draft: false)
            case .merge(let method): try await service.merge(pr, method: method)
            case .autoMerge(let method): try await service.enableAutoMerge(pr, method: method)
            case .disableAutoMerge: try await service.disableAutoMerge(pr)
            case .enqueue: try await service.setQueued(pr, queued: true)
            case .dequeue: try await service.setQueued(pr, queued: false)
            }
            await refresh()
            await onListChange()
        } catch {
            actionError = error.localizedDescription
            await refresh()
        }
    }
}
