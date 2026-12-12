import SwiftUI
import MarkdownUI

struct PullRequestConversationPane: View {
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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                description
                PullRequestSectionRule()

                HStack {
                    Text("Activity")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if pr.canSubmitReview {
                        Button("Submit Review…", systemImage: "checkmark.bubble", action: onReview)
                            .disabled(!canAct)
                    }
                }

                if loading { ProgressView("Loading activity…").controlSize(.small) }
                if !failures.isEmpty {
                    PullRequestNotice(message: failures.joined(separator: "\n")) { attempt = UUID() }
                }

                let timeline = entries
                let replies = Dictionary(grouping: inline.filter { $0.inReplyToID != nil }) { $0.inReplyToID }
                if timeline.isEmpty && failures.isEmpty && !loading {
                    Text("No comments or reviews yet.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                ForEach(timeline) { entry in
                    activityRow(entry, replies: entry.kind == "inline" ? replies[entry.item.id, default: []] : [])
                }

                composer
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PullRequestAppearance.detailInset)
            .padding(.vertical, 18)
        }
        .task(id: LoadKey(revision: reloadID, attempt: attempt)) { await load() }
    }

    private var description: some View {
        PullRequestPanel {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Description")
                        .font(.title2.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            descriptionAuthor.fixedSize()
                            descriptionDate.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            descriptionAuthor
                            descriptionDate
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.08))

                PullRequestSectionRule()

                Group {
                    if pr.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("No description provided.")
                            .font(.system(size: proseSize))
                            .foregroundStyle(.secondary)
                    } else {
                        markdown(pr.body)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)

                PullRequestSectionRule()
                metadata
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var descriptionAuthor: some View {
        Text(pr.author?.displayName ?? "Unknown author").font(.headline)
    }

    private var descriptionDate: some View {
        Text(pr.createdAt, format: .dateTime.month(.abbreviated).day().year())
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private var metadata: some View {
        let requested = pr.reviewRequests?.items.compactMap(\.requestedReviewer).map(\.displayName) ?? []
        let labels = pr.labels?.items.map(\.name) ?? []
        let assignees = pr.assignees.items.map(\.displayName)

        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 5) {
            GridRow {
                metadataLabel("Reviewers")
                Text(metadataText(requested, count: pr.reviewRequests?.totalCount ?? 0, empty: "None requested"))
            }

            if !labels.isEmpty {
                GridRow {
                    metadataLabel("Labels")
                    Text(metadataText(labels, count: pr.labels?.totalCount ?? 0, empty: "None"))
                }
            }

            if !assignees.isEmpty {
                GridRow {
                    metadataLabel("Assignees")
                    Text(metadataText(assignees, count: pr.assignees.totalCount, empty: "None"))
                }
            }

            if let milestone = pr.milestone {
                GridRow {
                    metadataLabel("Milestone")
                    Text(milestone.name)
                }
            }
        }
        .font(.callout.weight(.medium))
        .textSelection(.enabled)
    }

    private func metadataLabel(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
    }

    private func metadataText(_ names: [String], count: Int, empty: String) -> String {
        if count == 0 { return empty }
        if names.isEmpty { return "\(count) on GitHub" }
        let more = max(0, count - names.count)
        return names.joined(separator: ", ") + (more > 0 ? " and \(more) more" : "")
    }

    private var entries: [Entry] {
        let roots = Set(inline.filter { $0.inReplyToID == nil }.map(\.id))
        let inlineEntries = inline.filter { item in
            guard let parent = item.inReplyToID else { return true }
            return !roots.contains(parent)
        }
        return (comments.map { Entry(kind: "comment", item: $0) } +
            reviews.map { Entry(kind: "review", item: $0) } +
            inlineEntries.map { Entry(kind: "inline", item: $0) })
            .sorted { ($0.item.date ?? .distantPast, $0.id) < ($1.item.date ?? .distantPast, $1.id) }
    }

    private func activityRow(_ entry: Entry, replies: [GitHubPullRequestActivity]) -> some View {
        let isLineThread = entry.kind == "inline" && entry.item.inReplyToID == nil
        let canMention = entry.kind != "inline" && entry.item.user?.login != nil
        return VStack(alignment: .leading, spacing: 10) {
            commentCard(entry.item, verb: activityTitle(entry), showsActions: isLineThread || canMention) {
                if isLineThread {
                    let thread = entry.item.nodeID.flatMap { threads[$0] }
                    threadControls(entry.item, thread: thread)
                } else if canMention {
                    Button("Reply with Mention…") { onReply(entry.item) }.disabled(!canAct)
                }
            }

            if !replies.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(replies) { reply in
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
        PullRequestPanel {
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
                .background(Color.primary.opacity(0.08))

                if let body = item.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    PullRequestSectionRule()
                    markdown(body)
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
                    .frame(minHeight: 96, idealHeight: 112)
                    .background(Color(nsColor: .textBackgroundColor))
                    .accessibilityLabel("Pull Request Comment")
                    .disabled(posting)

                PullRequestSectionRule()
                VStack(alignment: .leading, spacing: 8) {
                    if let commentError { PullRequestNotice(message: commentError) }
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

    private func markdown(_ text: String) -> some View {
        Markdown(renderableMarkdown(text))
            .markdownTheme(.docC)
            .markdownBlockStyle(\.heading1) { heading in
                heading.label
                    .markdownTextStyle {
                        FontSize(.em(1.35))
                        FontWeight(.semibold)
                    }
                    .markdownMargin(top: .em(0.9), bottom: .em(0.15))
            }
            .markdownBlockStyle(\.heading2) { heading in
                heading.label
                    .markdownTextStyle {
                        FontSize(.em(1.22))
                        FontWeight(.semibold)
                    }
                    .markdownMargin(top: .em(0.85), bottom: .em(0.12))
            }
            .markdownBlockStyle(\.heading3) { heading in
                heading.label
                    .markdownTextStyle {
                        FontSize(.em(1.12))
                        FontWeight(.semibold)
                    }
                    .markdownMargin(top: .em(0.8), bottom: .em(0.1))
            }
            .markdownTextStyle(\.text) {
                FontSize(proseSize)
                ForegroundColor(.primary)
            }
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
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

    private func renderableMarkdown(_ body: String) -> String {
        let withoutComments = body.replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)

        let withImages = replacingHTMLMatches(in: withoutComments, pattern: #"<img\b[^>]*>"#) { match, source in
            guard let range = Range(match.range, in: source) else { return "" }
            let tag = String(source[range])
            let alt = htmlAttribute("alt", in: tag) ?? "image"
            guard let imageSource = htmlAttribute("src", in: tag) else { return alt }
            return "![\(alt)](\(imageSource))"
        }
        let withoutSources = withImages.replacingOccurrences(of: #"<source\b[^>]*>"#, with: "", options: .regularExpression)
        var markdown = replacingHTMLMatches(in: withoutSources, pattern: #"<a\b[^>]*href=[\"']([^\"']+)[\"'][^>]*>([\s\S]*?)</a>"#) { match, source in
            guard let urlRange = Range(match.range(at: 1), in: source),
                  let contentRange = Range(match.range(at: 2), in: source) else { return "" }
            let url = String(source[urlRange])
            let content = String(source[contentRange])
            return "[\(content)](\(url))"
        }
        markdown = markdown
            .replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"</p\s*>"#, with: "\n\n", options: .regularExpression)
            .replacingOccurrences(of: #"<p\b[^>]*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"</?sup\b[^>]*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"</?picture\b[^>]*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"<\s*(strong|b)\b[^>]*>"#, with: "**", options: .regularExpression)
            .replacingOccurrences(of: #"</\s*(strong|b)\s*>"#, with: "**", options: .regularExpression)
            .replacingOccurrences(of: #"<\s*(em|i)\b[^>]*>"#, with: "*", options: .regularExpression)
            .replacingOccurrences(of: #"</\s*(em|i)\s*>"#, with: "*", options: .regularExpression)
            .replacingOccurrences(of: #"<\s*li\b[^>]*>"#, with: "\n- ", options: .regularExpression)
            .replacingOccurrences(of: #"</\s*li\s*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"</?\s*(ul|ol)\b[^>]*>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"</?[A-Za-z][^>]*>"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        return markdown
    }

    private func htmlAttribute(_ name: String, in tag: String) -> String? {
        let pattern = #"\b\#(name)\s*=\s*[\"']([^\"']*)[\"']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
              let range = Range(match.range(at: 1), in: tag) else { return nil }
        return String(tag[range])
    }

    private func replacingHTMLMatches(
        in source: String,
        pattern: String,
        transform: (NSTextCheckingResult, String) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return source }
        let matches = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
        var result = source
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: transform(match, source))
        }
        return result
    }
}
