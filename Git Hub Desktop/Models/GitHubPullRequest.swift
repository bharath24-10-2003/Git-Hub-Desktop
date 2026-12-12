import Foundation

struct GitHubPullRequestRepository: Decodable {
    let nameWithOwner: String
    let url: URL
    let defaultBranchRef: Ref?

    struct Ref: Decodable { let name: String }

    var hostname: String { url.host ?? "github.com" }
}

enum GitHubPullRequestFilter: String, CaseIterable, Identifiable {
    case open = "Open"
    case closed = "Closed"
    case merged = "Merged"
    case all = "All"

    var id: Self { self }

    var states: [String] {
        self == .all ? ["OPEN", "CLOSED", "MERGED"] : [rawValue.uppercased()]
    }
}

struct GitHubPullRequestSummary: Decodable, Identifiable {
    let number: Int
    let title: String
    let state: String
    let isDraft: Bool
    let author: GitHubPullRequestAuthor?
    let updatedAt: Date

    var id: Int { number }
    var isOpen: Bool { state == "OPEN" }
    var displayState: String { isDraft && isOpen ? "Draft" : state.capitalized }

}

struct GitHubPullRequestPage: Decodable {
    let nodes: [GitHubPullRequestSummary]
    let pageInfo: PageInfo

    struct PageInfo: Decodable {
        let endCursor: String?
        let hasNextPage: Bool
    }

    var nextCursor: String? { pageInfo.hasNextPage ? pageInfo.endCursor : nil }
}

struct GitHubPullRequest: Decodable {
    let id: String
    let number: Int
    let title: String
    let state: String
    let isDraft: Bool
    let author: GitHubPullRequestAuthor?
    let updatedAt: Date
    let body: String
    let url: URL
    let createdAt: Date
    let headRefName: String
    let headRefOid: String
    let headRepository: RepositoryName?
    let baseRefName: String
    let baseRefOid: String
    let reviewDecision: String?
    let mergeStateStatus: String
    let isInMergeQueue: Bool?
    let isMergeQueueEnabled: Bool?
    let viewerCanClose: Bool
    let viewerCanReopen: Bool
    let viewerCanUpdate: Bool
    let viewerCanEnableAutoMerge: Bool?
    let viewerCanDisableAutoMerge: Bool?
    let viewerDidAuthor: Bool
    let autoMergeRequest: AutoMerge?
    let additions: Int
    let deletions: Int
    let changedFiles: Int
    let labels: Connection<NamedItem>?
    let assignees: Connection<GitHubPullRequestAuthor>
    let milestone: NamedItem?
    let reviewRequests: Connection<ReviewRequest>?
    let repository: MergePolicy

    struct Connection<Node: Decodable>: Decodable {
        let nodes: [Node?]?
        let totalCount: Int
        var items: [Node] { nodes?.compactMap { $0 } ?? [] }
    }

    struct RepositoryName: Decodable { let nameWithOwner: String }
    struct AutoMerge: Decodable { let mergeMethod: String }
    struct ReviewRequest: Decodable {
        let requestedReviewer: GitHubPullRequestAuthor?
    }
    struct NamedItem: Decodable { let name: String }

    struct MergePolicy: Decodable {
        let viewerPermission: String?
        let mergeCommitAllowed: Bool
        let squashMergeAllowed: Bool
        let rebaseMergeAllowed: Bool

        var canWrite: Bool { ["WRITE", "MAINTAIN", "ADMIN"].contains(viewerPermission ?? "") }
        var methods: [GitHubPullRequestMergeMethod] {
            GitHubPullRequestMergeMethod.allCases.filter {
                switch $0 {
                case .merge: mergeCommitAllowed
                case .squash: squashMergeAllowed
                case .rebase: rebaseMergeAllowed
                }
            }
        }
    }

    var isOpen: Bool { state == "OPEN" }
    var displayState: String { isOpen && isDraft ? "Draft" : state.capitalized }
    var canSubmitReview: Bool { isOpen }
    var canRequestReview: Bool { isOpen && (viewerCanUpdate || repository.canWrite) }
    var canMerge: Bool {
        isOpen && !isDraft && repository.canWrite && isMergeQueueEnabled == false &&
            isInMergeQueue == false && ["CLEAN", "HAS_HOOKS", "UNSTABLE"].contains(mergeStateStatus)
    }
}

struct GitHubPullRequestAuthor: Decodable {
    let login: String?
    let name: String?
    var displayName: String { login ?? name ?? "Unknown user" }
}

enum GitHubPullRequestMergeMethod: String, CaseIterable, Identifiable {
    case merge, squash, rebase
    var id: Self { self }
    var title: String {
        switch self {
        case .merge: "Create Merge Commit"
        case .squash: "Squash and Merge"
        case .rebase: "Rebase and Merge"
        }
    }
}

enum GitHubPullRequestReviewEvent: String, CaseIterable, Identifiable {
    case comment = "COMMENT"
    case approve = "APPROVE"
    case requestChanges = "REQUEST_CHANGES"

    var id: Self { self }
    var title: String {
        switch self {
        case .comment: "Comment"
        case .approve: "Approve"
        case .requestChanges: "Request Changes"
        }
    }
}

struct GitHubPullRequestCommit: Decodable, Identifiable {
    let oid: String
    let headline: String
    let url: URL
    let author: Author?
    var id: String { oid }

    struct Author: Decodable {
        let name: String?
        let date: Date
    }
}

struct GitHubPullRequestActivity: Decodable, Identifiable {
    let id: Int
    let nodeID: String?
    let body: String?
    let user: GitHubPullRequestAuthor?
    let htmlURL: URL
    let createdAt: Date?
    let submittedAt: Date?
    let state: String?
    let path: String?
    let line: Int?
    let originalLine: Int?
    let inReplyToID: Int?

    var date: Date? { submittedAt ?? createdAt }

    enum CodingKeys: String, CodingKey {
        case id, body, user, state, path, line
        case nodeID = "node_id"
        case htmlURL = "html_url"
        case createdAt = "created_at"
        case submittedAt = "submitted_at"
        case originalLine = "original_line"
        case inReplyToID = "in_reply_to_id"
    }
}

struct GitHubPullRequestFile: Decodable, Identifiable {
    let filename: String
    let previousFilename: String?
    let additions: Int
    let deletions: Int
    let status: String
    let patch: String?
    let blobURL: URL?

    var id: String { filename }

    enum CodingKeys: String, CodingKey {
        case filename, additions, deletions, status, patch
        case previousFilename = "previous_filename"
        case blobURL = "blob_url"
    }
}

struct GitHubPullRequestCheck: Decodable, Identifiable {
    let id: String
    let name: String
    let targetURL: URL?
    let conclusion: String?
    let state: String
    let isRequired: Bool
    let workflowName: String?

    var result: String { conclusion ?? state }

    private enum CodingKeys: String, CodingKey {
        case id, name, context, detailsUrl, targetUrl, conclusion, status, state, isRequired, checkSuite
    }

    private struct CheckSuite: Decodable {
        let workflowRun: WorkflowRun?
        struct WorkflowRun: Decodable {
            let workflow: Workflow
            struct Workflow: Decodable { let name: String }
        }
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? values.decode(String.self, forKey: .context)
        targetURL = try values.decodeIfPresent(URL.self, forKey: .detailsUrl) ?? values.decodeIfPresent(URL.self, forKey: .targetUrl)
        conclusion = try values.decodeIfPresent(String.self, forKey: .conclusion)
        state = try values.decodeIfPresent(String.self, forKey: .status) ?? values.decode(String.self, forKey: .state)
        isRequired = try values.decode(Bool.self, forKey: .isRequired)
        workflowName = try values.decodeIfPresent(CheckSuite.self, forKey: .checkSuite)?.workflowRun?.workflow.name
    }
}

struct GitHubPullRequestThread: Decodable, Identifiable {
    let id: String
    let isResolved: Bool
    let isOutdated: Bool
    let viewerCanReply: Bool
    let viewerCanResolve: Bool
    let viewerCanUnresolve: Bool
    let comments: Comments

    struct Comments: Decodable {
        let nodes: [Comment?]?
        struct Comment: Decodable { let id: String }
    }

    var rootCommentID: String? { comments.nodes?.compactMap { $0 }.first?.id }
}
