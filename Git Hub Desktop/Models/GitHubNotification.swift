import Foundation

nonisolated enum GitHubNotificationScope: String, CaseIterable, Sendable {
    case inbox = "Inbox"
    case unread = "Unread"
    case done = "Done"
}

nonisolated struct GitHubNotification: Decodable, Identifiable, Sendable {
    struct Repository: Decodable, Identifiable, Hashable, Sendable {
        let id: Int64
        let fullName: String

        var route: String? {
            let parts = fullName.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, parts.allSatisfy({ part in
                part != "." && part != ".." && part.range(of: #"\A[A-Za-z0-9_.-]+\z"#, options: .regularExpression) != nil
            }) else { return nil }
            return "repos/\(fullName)"
        }

        private enum CodingKeys: String, CodingKey {
            case id
            case fullName = "full_name"
        }
    }

    struct Subject: Decodable, Sendable {
        let title: String
        let type: String
        let url: URL?

        var titleForType: String {
            switch type {
            case "PullRequest": "Pull Request"
            case "CheckSuite": "Check Suite"
            case "RepositoryInvitation": "Repository Invitation"
            case "RepositoryVulnerabilityAlert": "Security Alert"
            default: type
            }
        }

        var icon: String {
            switch type {
            case "PullRequest": "arrow.triangle.branch"
            case "Issue": "exclamationmark.circle"
            case "Commit": "point.topleft.down.curvedto.point.bottomright.up"
            case "Discussion": "bubble.left.and.bubble.right"
            case "Release": "tag"
            case "CheckSuite": "checkmark.circle"
            default: "bell"
            }
        }
    }

    let id: String
    let repository: Repository
    let subject: Subject
    let reason: String
    var unread: Bool
    let updatedAt: Date

    var reasonTitle: String {
        switch reason {
        case "assign": "Assigned"
        case "author": "Author"
        case "comment": "Commented"
        case "invitation": "Invitation"
        case "manual": "Subscribed"
        case "mention": "Mentioned"
        case "review_requested": "Review Requested"
        case "subscribed": "Watching"
        case "team_mention": "Team Mentioned"
        case "ci_activity": "Workflow Update"
        default: reason.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    var subjectURL: URL? {
        guard let repositoryRoute = repository.route, let url = subject.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "https", components.host == "api.github.com",
              components.port == nil || components.port == 443,
              components.user == nil, components.password == nil else { return nil }

        let path = components.percentEncodedPath.split(separator: "/")
        guard path.count == 5,
              path.prefix(3).joined(separator: "/").caseInsensitiveCompare(repositoryRoute) == .orderedSame else { return nil }

        let suffix: String
        switch (subject.type, path[3]) {
        case ("Issue", "issues"): suffix = "issues"
        case ("PullRequest", "pulls"): suffix = "pull"
        case ("Discussion", "discussions"): suffix = "discussions"
        case ("Commit", "commits"): suffix = "commit"
        default: return nil
        }

        let pattern = suffix == "commit" ? #"\A[0-9a-fA-F]{7,64}\z"# : #"\A[0-9]+\z"#
        guard path[4].range(of: pattern, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://github.com/\(repository.fullName)/\(suffix)/\(path[4])")
    }

    private enum CodingKeys: String, CodingKey {
        case id, repository, subject, reason, unread
        case updatedAt = "updated_at"
    }
}
