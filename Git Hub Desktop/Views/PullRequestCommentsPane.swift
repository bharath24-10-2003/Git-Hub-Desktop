import SwiftUI

struct PullRequestCommentsPane: View {
    let service: GitHubPullRequestService
    let pr: GitHubPullRequest
    let reloadID: UUID
    @Binding var commentDraft: String
    let canAct: Bool
    let onReview: () -> Void
    let onReply: (GitHubPullRequestActivity) -> Void
    let onThreadChanged: () -> Void
    let onPost: (String) async throws -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var proseSize = 15.0

    @State private var comments: [GitHubPullRequestActivity] = []
    @State private var reviews: [GitHubPullRequestActivity] = []
    @State private var inline: [GitHubPullRequestActivity] = []
    @State private var threads: [String: GitHubPullRequestThread] = [:]
    @State private var updatingThreads: Set<String> = []
    @State private var threadErrors: [String: String] = [:]
    @State private var failures: [String] = []
    @State private var attempt = UUID()
    @State private var loading = true
    @State private var posting = false
    @State private var commentError: String?
    @State private var expandedResolvedThreads: Set<String> = []

    private struct Entry: Identifiable {
        let kind: String
        let item: GitHubPullRequestActivity
        var id: String { "\(kind)-\(item.id)" }
    }

    private struct LoadKey: Hashable {
        let revision: UUID
        let attempt: UUID
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Comments")
                            .font(.title2.weight(.semibold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if pr.canSubmitReview {
                            Button("Submit Review…", systemImage: "checkmark.bubble", action: onReview)
                                .disabled(!canAct)
                        }
                    }

                    if loading { ProgressView("Loading comments…").controlSize(.small) }
                    if !failures.isEmpty {
                        PullRequestNotice(message: failures.joined(separator: "\n")) { attempt = UUID() }
                    }

                    let replies = Dictionary(grouping: inline.filter { $0.inReplyToID != nil }) { $0.inReplyToID }
                    let timeline = newestEntries(replies: replies)
                    if timeline.isEmpty && failures.isEmpty && !loading {
                        Text("No comments or reviews yet.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(timeline) { entry in
                        activityRow(entry, replies: entry.kind == "inline" ? replies[entry.item.id, default: []] : [])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, PullRequestAppearance.detailInset)
                .padding(.vertical, 16)
            }
            .accessibilityLabel("Pull Request Comments")
            .frame(maxHeight: .infinity)

            PullRequestSectionRule()
            composer
                .padding(.horizontal, PullRequestAppearance.detailInset)
                .padding(.vertical, 10)
        }
        .task(id: LoadKey(revision: reloadID, attempt: attempt)) { await load() }
    }

    private func newestEntries(replies: [Int?: [GitHubPullRequestActivity]]) -> [Entry] {
        let roots = Set(inline.filter { $0.inReplyToID == nil }.map(\.id))
        let inlineEntries = inline.filter { item in
            guard let parent = item.inReplyToID else { return true }
            return !roots.contains(parent)
        }
        return (comments.map { Entry(kind: "comment", item: $0) } +
            reviews.map { Entry(kind: "review", item: $0) } +
            inlineEntries.map { Entry(kind: "inline", item: $0) })
            .sorted { (latestDate($0, replies: replies), $0.id) > (latestDate($1, replies: replies), $1.id) }
    }

    private func latestDate(_ entry: Entry, replies: [Int?: [GitHubPullRequestActivity]]) -> Date {
        let posted = entry.item.date ?? .distantPast
        guard entry.kind == "inline" else { return posted }
        return max(posted, replies[entry.item.id, default: []].compactMap(\.date).max() ?? .distantPast)
    }

    @ViewBuilder
    private func activityRow(_ entry: Entry, replies: [GitHubPullRequestActivity]) -> some View {
        let isLineThread = entry.kind == "inline" && entry.item.inReplyToID == nil
        let thread = isLineThread ? entry.item.nodeID.flatMap { threads[$0] } : nil
        let canMention = entry.kind != "inline" && entry.item.user?.login != nil

        if let thread, thread.isResolved {
            resolvedThread(entry, thread: thread, replies: replies)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                commentCard(entry.item, verb: activityTitle(entry), showsActions: isLineThread || canMention) {
                    if isLineThread {
                        threadControls(entry.item, thread: thread)
                    } else if canMention {
                        Button("Reply with Mention…") { onReply(entry.item) }.disabled(!canAct)
                    }
                }
                threadReplies(replies)
            }
        }
    }

    private func resolvedThread(
        _ entry: Entry, thread: GitHubPullRequestThread, replies: [GitHubPullRequestActivity]
    ) -> some View {
        let expanded = expandedResolvedThreads.contains(thread.id)
        return PullRequestPanel {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    if expanded {
                        expandedResolvedThreads.remove(thread.id)
                    } else {
                        expandedResolvedThreads.insert(thread.id)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle")
                            .foregroundStyle(contrast == .increased ? Color.primary : PullRequestTone.positive.color(in: scheme))
                            .accessibilityHidden(true)
                        Text("Resolved").fontWeight(.semibold)
                        Text(entry.item.user?.displayName ?? "Unknown user")
                            .foregroundStyle(.secondary)
                        if !replies.isEmpty {
                            Text(replies.count == 1 ? "1 reply" : "\(replies.count) replies")
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 15)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")

                if expanded {
                    VStack(alignment: .leading, spacing: 10) {
                        commentCard(entry.item, verb: activityTitle(entry), showsActions: true) {
                            threadControls(entry.item, thread: thread)
                        }
                        threadReplies(replies)
                    }
                    .padding([.horizontal, .bottom], 12)
                }
            }
            .background(PullRequestTone.positive.color(in: scheme).opacity(0.10))
        }
    }

    @ViewBuilder
    private func threadReplies(_ replies: [GitHubPullRequestActivity]) -> some View {
        if !replies.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(replies.sorted { ($0.date ?? .distantPast, $0.id) < ($1.date ?? .distantPast, $1.id) }) { reply in
                    commentCard(reply, verb: "replied") { EmptyView() }
                }
            }
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.primary.opacity(contrast == .increased ? 0.58 : 0.24))
                    .frame(width: 2)
                    .accessibilityHidden(true)
            }
            .padding(.leading, 12)
        }
    }

    @ViewBuilder
    private func threadControls(_ item: GitHubPullRequestActivity, thread: GitHubPullRequestThread?) -> some View {
        if let thread, thread.isResolved || thread.isOutdated {
            HStack {
                if thread.isResolved { Label("Resolved", systemImage: "checkmark.circle") }
                if thread.isOutdated { Text("Outdated") }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
        }
        let updating = thread.map { updatingThreads.contains($0.id) } ?? false
        HStack {
            if thread?.viewerCanReply != false {
                Button("Reply…", systemImage: "arrowshape.turn.up.left") { onReply(item) }
                    .disabled(!canAct || updating || loading)
            }
            if let thread, thread.isResolved ? thread.viewerCanUnresolve : thread.viewerCanResolve {
                Button(thread.isResolved ? "Reopen Thread" : "Resolve Thread") {
                    Task { await toggleResolution(thread) }
                }
                .disabled(!canAct || updating || loading)
            }
            if updating { ProgressView().controlSize(.small).accessibilityLabel("Updating thread") }
        }
        if let thread, let error = threadErrors[thread.id] {
            PullRequestNotice(message: error)
        }
    }

    private func toggleResolution(_ thread: GitHubPullRequestThread) async {
        guard updatingThreads.insert(thread.id).inserted else { return }
        threadErrors[thread.id] = nil
        defer { updatingThreads.remove(thread.id) }
        do {
            try await service.setThreadResolved(thread, resolved: !thread.isResolved)
            onThreadChanged()
        } catch {
            threadErrors[thread.id] = error.localizedDescription
        }
    }

    private func activityTitle(_ entry: Entry) -> String {
        switch entry.item.state {
        case "APPROVED": return "approved"
        case "CHANGES_REQUESTED": return "requested changes"
        case "DISMISSED": return "review was dismissed"
        default:
            if let path = entry.item.path {
                if let line = entry.item.line { return "commented on \(path):\(line)" }
                if let line = entry.item.originalLine { return "commented on \(path):\(line) (outdated)" }
                return "commented on \(path)"
            }
            return entry.kind == "review" ? "reviewed" : "commented"
        }
    }

    private func commentCard<Actions: View>(
        _ item: GitHubPullRequestActivity,
        verb: String,
        showsActions: Bool = false,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        let requestedChanges = item.state == "CHANGES_REQUESTED"
        let changeTint = PullRequestTone.negative.color(in: scheme)
        return PullRequestPanel {
            VStack(alignment: .leading, spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        activityAttribution(item, verb: verb).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        activityDate(item).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        activityAttribution(item, verb: verb)
                        activityDate(item)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(requestedChanges ? changeTint.opacity(0.18) : Color.primary.opacity(0.08))

                if let body = item.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    PullRequestSectionRule()
                    PullRequestMarkdown(text: body)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                }

                if showsActions {
                    PullRequestSectionRule()
                    VStack(alignment: .leading, spacing: 8) {
                        actions()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(requestedChanges ? changeTint.opacity(0.07) : Color.clear)
        }
    }

    private func activityAttribution(_ item: GitHubPullRequestActivity, verb: String) -> some View {
        let tone: PullRequestTone = switch item.state {
        case "APPROVED": .positive
        case "CHANGES_REQUESTED": .negative
        default: .neutral
        }
        return VStack(alignment: .leading, spacing: 3) {
            Text(item.user?.displayName ?? "Unknown user")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(verb)
                .font(.callout)
                .foregroundStyle(contrast == .increased ? Color.primary : tone.color(in: scheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func activityDate(_ item: GitHubPullRequestActivity) -> some View {
        if let date = item.date {
            Link(date.formatted(date: .abbreviated, time: .shortened), destination: item.htmlURL)
                .font(.subheadline)
                .accessibilityHint("Opens this activity on GitHub")
        } else {
            Link("Open on GitHub", destination: item.htmlURL).font(.subheadline)
        }
    }

    private var composer: some View {
        PullRequestPanel {
            VStack(alignment: .leading, spacing: 0) {
                Text("Add Comment")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.08))

                PullRequestSectionRule()
                TextEditor(text: $commentDraft)
                    .font(.system(size: proseSize))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .frame(height: 74)
                    .background(Color(nsColor: .textBackgroundColor))
                    .accessibilityLabel("Pull Request Comment")
                    .disabled(posting)

                PullRequestSectionRule()
                VStack(alignment: .leading, spacing: 8) {
                    if let commentError {
                        ScrollView {
                            PullRequestNotice(message: commentError)
                        }
                        .frame(maxHeight: 64)
                    }
                    HStack {
                        Button("Post Comment") { Task { await post() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(posting || !canAct || commentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if posting { ProgressView().controlSize(.small).accessibilityLabel("Posting comment") }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
    }

    private func post() async {
        let message = commentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !posting, canAct else { return }
        posting = true
        commentError = nil
        defer { posting = false }
        do {
            try await onPost(message)
            commentDraft = ""
        } catch {
            commentError = error.localizedDescription
        }
    }

    private func load() async {
        loading = true
        failures = []
        async let thread = capture { try await service.comments(number: pr.number) }
        async let decisions = capture { try await service.reviews(number: pr.number) }
        async let lines = capture { try await service.inlineComments(number: pr.number) }
        async let reviewThreads = capture { try await service.reviewThreads(number: pr.number) }
        let result = await (thread, decisions, lines, reviewThreads)
        guard !Task.isCancelled else { return }

        switch result.0 {
        case .success(let value): comments = value
        case .failure(let error): failures.append("Comments: \(error.localizedDescription)")
        }
        switch result.1 {
        case .success(let value): reviews = value
        case .failure(let error): failures.append("Reviews: \(error.localizedDescription)")
        }
        switch result.2 {
        case .success(let value): inline = value
        case .failure(let error): failures.append("Line comments: \(error.localizedDescription)")
        }
        switch result.3 {
        case .success(let value):
            threads = value.reduce(into: [:]) { result, thread in
                if let id = thread.rootCommentID { result[id] = thread }
            }
        case .failure(let error): failures.append("Thread status: \(error.localizedDescription)")
        }
        loading = false
    }

    private func capture<Value>(_ load: () async throws -> Value) async -> Result<Value, Error> {
        do { return .success(try await load()) } catch { return .failure(error) }
    }

}
