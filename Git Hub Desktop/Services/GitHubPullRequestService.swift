import Foundation

extension GitHubCLIService {
    func pullRequestRepository(in path: String) async throws -> GitHubPullRequestRepository {
        let result = try await run(["repo", "view", "--json", "nameWithOwner,url,defaultBranchRef"], at: path)
        return try decode(GitHubPullRequestRepository.self, from: result)
    }
}

struct GitHubPullRequestService {
    let repository: GitHubPullRequestRepository
    let path: String
    private let cli = GitHubCLIService()

    private static let summaryFields = """
    number title state isDraft updatedAt author { login }
    """

    func list(filter: GitHubPullRequestFilter, after cursor: String?) async throws -> GitHubPullRequestPage {
        let query = """
        query($owner: String!, $name: String!, $states: [PullRequestState!]!, $cursor: String) {
          repository(owner: $owner, name: $name) {
            pullRequests(first: 40, after: $cursor, states: $states, orderBy: {field: UPDATED_AT, direction: DESC}) {
              nodes { \(Self.summaryFields) }
              pageInfo { endCursor hasNextPage }
            }
          }
        }
        """
        var fields = filter.states.flatMap { ["-f", "states[]=\($0)"] }
        if let cursor { fields += ["-f", "cursor=\(cursor)"] }
        let result = try await graphQL(query, fields: repositoryFields + fields, jq: ".data.repository.pullRequests")
        return try decode(GitHubPullRequestPage.self, from: result)
    }

    func details(number: Int) async throws -> GitHubPullRequest {
        let query = """
        query($owner: String!, $name: String!, $number: Int!) {
          viewer { login }
          repository(owner: $owner, name: $name) {
            pullRequest(number: $number) {
              \(Self.summaryFields)
              id url body createdAt headRefOid headRefName headRepository { nameWithOwner } baseRefName baseRefOid
              reviewDecision mergeStateStatus viewerCanClose viewerCanReopen viewerCanUpdate
              isInMergeQueue isMergeQueueEnabled viewerCanEnableAutoMerge viewerCanDisableAutoMerge
              autoMergeRequest { mergeMethod }
              additions deletions changedFiles
              labels(first: 30) { totalCount nodes { name } }
              assignees(first: 30) { totalCount nodes { login } }
              milestone { name: title }
              reviewRequests(first: 30) {
                totalCount
                nodes {
                  requestedReviewer {
                    ... on User { login }
                    ... on Bot { login }
                    ... on Team { name: slug }
                    ... on EnterpriseTeam { name: slug }
                    ... on Mannequin { login }
                  }
                }
              }
              repository { viewerPermission mergeCommitAllowed squashMergeAllowed rebaseMergeAllowed }
            }
          }
        }
        """
        let jq = ".data as $data | $data.repository.pullRequest | . + {viewerDidAuthor: (.author.login == $data.viewer.login)}"
        let result = try await graphQL(query, fields: repositoryFields + ["-F", "number=\(number)"], jq: jq)
        return try decode(GitHubPullRequest.self, from: result)
    }

    func checks(number: Int, head: String) async throws -> [GitHubPullRequestCheck] {
        let query = """
        query($owner: String!, $name: String!, $number: Int!, $head: GitObjectID!, $endCursor: String) {
          repository(owner: $owner, name: $name) {
            object(oid: $head) {
              ... on Commit {
                statusCheckRollup {
                  contexts(first: 50, after: $endCursor) {
                    nodes {
                      ... on CheckRun {
                        id name detailsUrl conclusion status isRequired(pullRequestNumber: $number)
                        checkSuite { workflowRun { workflow { name } } }
                      }
                      ... on StatusContext { id context targetUrl state isRequired(pullRequestNumber: $number) }
                    }
                    pageInfo { endCursor hasNextPage }
                  }
                }
              }
            }
          }
        }
        """
        let result = try await graphQL(
            query, fields: repositoryFields + ["-F", "number=\(number)", "-f", "head=\(head)"],
            paginate: true
        )
        struct Page: Decodable {
            let data: Payload
            struct Payload: Decodable {
                let repository: Repository
                struct Repository: Decodable {
                    let object: Commit?
                    struct Commit: Decodable {
                        let statusCheckRollup: Rollup?
                        struct Rollup: Decodable {
                            let contexts: Contexts
                            struct Contexts: Decodable { let nodes: [GitHubPullRequestCheck?] }
                        }
                    }
                }
            }
        }
        let pages = try decode([Page].self, from: result)
        guard pages.first?.data.repository.object != nil else {
            throw GitHubPullRequestError.message("GitHub couldn’t find the reviewed commit. Refresh this pull request and try again.")
        }
        return pages.flatMap { $0.data.repository.object?.statusCheckRollup?.contexts.nodes.compactMap { $0 } ?? [] }
    }

    func commits(number: Int) async throws -> [GitHubPullRequestCommit] {
        let query = """
        query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
          repository(owner: $owner, name: $name) {
            pullRequest(number: $number) {
              commits(first: 100, after: $endCursor) {
                nodes { commit { oid headline: messageHeadline url author { name date } } }
                pageInfo { endCursor hasNextPage }
              }
            }
          }
        }
        """
        struct Page: Decodable {
            let data: Payload
            struct Payload: Decodable {
                let repository: Repository
                struct Repository: Decodable {
                    let pullRequest: PullRequest
                    struct PullRequest: Decodable {
                        let commits: Commits
                        struct Commits: Decodable {
                            let nodes: [Node?]
                            struct Node: Decodable { let commit: GitHubPullRequestCommit }
                        }
                    }
                }
            }
        }
        let response = try await graphQL(query, fields: repositoryFields + ["-F", "number=\(number)"], paginate: true)
        return try decode([Page].self, from: response).flatMap { $0.data.repository.pullRequest.commits.nodes.compactMap { $0?.commit } }
    }

    func files(for pr: GitHubPullRequest) async throws -> [GitHubPullRequestFile] {
        try await requireCurrentRevision(pr)
        let files: [GitHubPullRequestFile] = try await pages("pulls/\(pr.number)/files")
        try await requireCurrentRevision(pr)
        return files
    }

    func requireCurrentRevision(_ pr: GitHubPullRequest) async throws {
        let result = try await api("pulls/\(pr.number)", arguments: ["--jq", "[.head.sha, .base.sha, .base.ref]"])
        let revision = try decode([String].self, from: result)
        guard revision == [pr.headRefOid, pr.baseRefOid, pr.baseRefName] else {
            throw GitHubPullRequestError.message("The pull request changed on GitHub. Refresh it before continuing.")
        }
    }

    func comments(number: Int) async throws -> [GitHubPullRequestActivity] {
        try await pages("issues/\(number)/comments")
    }

    func reviews(number: Int) async throws -> [GitHubPullRequestActivity] {
        let items: [GitHubPullRequestActivity] = try await pages("pulls/\(number)/reviews")
        return items.filter { $0.state != "PENDING" }
    }

    func inlineComments(number: Int) async throws -> [GitHubPullRequestActivity] {
        try await pages("pulls/\(number)/comments")
    }

    func reviewThreads(number: Int) async throws -> [GitHubPullRequestThread] {
        let query = """
        query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {
          repository(owner: $owner, name: $name) {
            pullRequest(number: $number) {
              reviewThreads(first: 50, after: $endCursor) {
                nodes {
                  id isResolved isOutdated viewerCanReply viewerCanResolve viewerCanUnresolve
                  comments(first: 1) { nodes { id } }
                }
                pageInfo { endCursor hasNextPage }
              }
            }
          }
        }
        """
        let result = try await graphQL(query, fields: repositoryFields + ["-F", "number=\(number)"], paginate: true)
        struct Page: Decodable {
            let data: Payload
            struct Payload: Decodable {
                let repository: Repository
                struct Repository: Decodable {
                    let pullRequest: PullRequest
                    struct PullRequest: Decodable {
                        let reviewThreads: Threads
                        struct Threads: Decodable { let nodes: [GitHubPullRequestThread?] }
                    }
                }
            }
        }
        return try decode([Page].self, from: result).flatMap { $0.data.repository.pullRequest.reviewThreads.nodes.compactMap { $0 } }
    }

    func setThreadResolved(_ thread: GitHubPullRequestThread, resolved: Bool) async throws {
        let mutation = resolved ? "resolveReviewThread" : "unresolveReviewThread"
        let input = resolved ? "ResolveReviewThreadInput" : "UnresolveReviewThreadInput"
        try await mutate("mutation($input: \(input)!) { \(mutation)(input: $input) { thread { id } } }",
                         fields: ["-f", "input[threadId]=\(thread.id)"])
    }

    func searchReviewers(_ query: String) async throws -> [GitHubPullRequestAuthor] {
        let result = try await cli.run([
            "api", "search/users", "--hostname", repository.hostname, "--method", "GET",
            "-f", "q=\(query) in:login", "-F", "per_page=8", "--jq", ".items"
        ], at: path)
        return try decode([GitHubPullRequestAuthor].self, from: result)
    }

    func postComment(number: Int, body: String, replyingTo commentID: Int? = nil) async throws {
        let endpoint = commentID.map { "pulls/\(number)/comments/\($0)/replies" } ?? "issues/\(number)/comments"
        try await write(endpoint, method: "POST", fields: ["-f", "body=\(body)"])
    }

    func submitReview(number: Int, head: String, event: GitHubPullRequestReviewEvent, body: String) async throws {
        var fields = ["-f", "commit_id=\(head)", "-f", "event=\(event.rawValue)"]
        if !body.isEmpty { fields += ["-f", "body=\(body)"] }
        try await write("pulls/\(number)/reviews", method: "POST", fields: fields)
    }

    func addInlineComment(number: Int, head: String, file: String, line: Int, side: String, body: String) async throws {
        try await write("pulls/\(number)/comments", method: "POST", fields: [
            "-f", "commit_id=\(head)", "-f", "path=\(file)", "-F", "line=\(line)", "-f", "side=\(side)", "-f", "body=\(body)"
        ])
    }

    func setReviewRequest(number: Int, reviewer: String, isTeam: Bool, requested: Bool) async throws {
        let key = isTeam ? "team_reviewers" : "reviewers"
        try await write("pulls/\(number)/requested_reviewers", method: requested ? "POST" : "DELETE", fields: [
            "-f", "\(key)[]=\(reviewer)"
        ])
    }

    func edit(number: Int, title: String, body: String) async throws {
        try await write("pulls/\(number)", method: "PATCH", fields: ["-f", "title=\(title)", "-f", "body=\(body)"])
    }

    func setOpen(number: Int, open: Bool) async throws {
        try await write("pulls/\(number)", method: "PATCH", fields: ["-f", "state=\(open ? "open" : "closed")"])
    }

    func setDraft(_ pr: GitHubPullRequest, draft: Bool) async throws {
        let mutation = draft ? "convertPullRequestToDraft" : "markPullRequestReadyForReview"
        let input = draft ? "ConvertPullRequestToDraftInput" : "MarkPullRequestReadyForReviewInput"
        try await mutate("mutation($input: \(input)!) { \(mutation)(input: $input) { pullRequest { id } } }",
                         fields: ["-f", "input[pullRequestId]=\(pr.id)"])
    }

    func merge(_ pr: GitHubPullRequest, method: GitHubPullRequestMergeMethod) async throws {
        let result = try await api("pulls/\(pr.number)/merge", arguments: [
            "--method", "PUT", "-f", "sha=\(pr.headRefOid)", "-f", "merge_method=\(method.rawValue)"
        ])
        struct Outcome: Decodable { let merged: Bool; let message: String }
        let outcome = try decode(Outcome.self, from: result)
        guard outcome.merged else { throw GitHubPullRequestError.message(outcome.message) }
    }

    func enableAutoMerge(_ pr: GitHubPullRequest, method: GitHubPullRequestMergeMethod?) async throws {
        var fields = ["-f", "input[pullRequestId]=\(pr.id)", "-f", "input[expectedHeadOid]=\(pr.headRefOid)"]
        if let method { fields += ["-f", "input[mergeMethod]=\(method.rawValue.uppercased())"] }
        try await mutate("mutation($input: EnablePullRequestAutoMergeInput!) { enablePullRequestAutoMerge(input: $input) { pullRequest { id } } }",
                         fields: fields)
    }

    func disableAutoMerge(_ pr: GitHubPullRequest) async throws {
        try await mutate("mutation($input: DisablePullRequestAutoMergeInput!) { disablePullRequestAutoMerge(input: $input) { pullRequest { id } } }",
                         fields: ["-f", "input[pullRequestId]=\(pr.id)"])
    }

    func setQueued(_ pr: GitHubPullRequest, queued: Bool) async throws {
        if queued {
            try await mutate("mutation($input: EnqueuePullRequestInput!) { enqueuePullRequest(input: $input) { mergeQueueEntry { id } } }",
                             fields: ["-f", "input[pullRequestId]=\(pr.id)", "-f", "input[expectedHeadOid]=\(pr.headRefOid)"])
        } else {
            try await mutate("mutation($input: DequeuePullRequestInput!) { dequeuePullRequest(input: $input) { mergeQueueEntry { id } } }",
                             fields: ["-f", "input[id]=\(pr.id)"])
        }
    }

    func create(title: String, body: String, base: String, head: String, draft: Bool) async throws -> Int {
        let result = try await api("pulls", arguments: [
            "--method", "POST", "-f", "title=\(title)", "-f", "body=\(body)", "-f", "base=\(base)",
            "-f", "head=\(head)", "-F", "draft=\(draft)"
        ])
        struct Created: Decodable { let number: Int }
        return try decode(Created.self, from: result).number
    }

    private var repositoryFields: [String] {
        let parts = repository.nameWithOwner.split(separator: "/", maxSplits: 1).map(String.init)
        return ["-f", "owner=\(parts.first ?? "")", "-f", "name=\(parts.last ?? "")"]
    }

    private func api(_ endpoint: String, arguments: [String] = []) async throws -> GitHubCLIResult {
        try await cli.run(["api", "repos/\(repository.nameWithOwner)/\(endpoint)", "--hostname", repository.hostname] + arguments, at: path)
    }

    private func graphQL(
        _ query: String,
        fields: [String],
        jq: String? = nil,
        paginate: Bool = false
    ) async throws -> GitHubCLIResult {
        var args = ["api", "graphql", "--hostname", repository.hostname, "-f", "query=\(query)"] + fields
        if let jq { args += ["--jq", jq] }
        if paginate { args += ["--paginate", "--slurp"] }
        return try await cli.run(args, at: path)
    }

    private func pages<Item: Decodable>(_ endpoint: String) async throws -> [Item] {
        let result = try await api("\(endpoint)?per_page=100", arguments: ["--paginate", "--slurp"])
        return try decode([[Item]].self, from: result).flatMap { $0 }
    }

    private func write(_ endpoint: String, method: String, fields: [String]) async throws {
        let result = try await api(endpoint, arguments: ["--method", method, "--silent"] + fields)
        try result.requireSuccess()
    }

    private func mutate(_ query: String, fields: [String]) async throws {
        let result = try await graphQL(query, fields: fields)
        try result.requireSuccess()
    }
}

enum GitHubPullRequestError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): text
        }
    }
}

private extension GitHubCLIResult {
    func requireSuccess() throws {
        guard isSuccess else {
            throw GitHubPullRequestError.message(output.isEmpty ? "GitHub couldn’t complete the request." : output)
        }
    }
}

private func decode<Value: Decodable>(_ type: Value.Type, from result: GitHubCLIResult) throws -> Value {
    try result.requireSuccess()
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try decoder.decode(type, from: Data(result.standardOutput.utf8))
}
