import SwiftUI
import MarkdownUI

struct PullRequestDescriptionPane: View {
    let pr: GitHubPullRequest
    @ScaledMetric(relativeTo: .body) private var proseSize = 15.0

    var body: some View {
        ScrollView {
            description
                .padding(.horizontal, PullRequestAppearance.detailInset)
                .padding(.vertical, 16)
        }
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
                        GitHubMarkdown(text: pr.body)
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

}

struct GitHubMarkdown: View {
    let text: String
    var baseURL: URL? = nil
    var imageBaseURL: URL? = nil
    @ScaledMetric(relativeTo: .body) private var proseSize = 15.0

    var body: some View {
        Markdown(renderableMarkdown(text), baseURL: baseURL, imageBaseURL: imageBaseURL)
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
