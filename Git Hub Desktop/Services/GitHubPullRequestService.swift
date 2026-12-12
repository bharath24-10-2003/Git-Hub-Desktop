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

    private var graphQL: GitHubPullRequestGraphQL {
        GitHubPullRequestGraphQL(repository: repository, path: path, cli: cli)
    }

    func list(filter: GitHubPullRequestFilter, after cursor: String?) async throws -> GitHubPullRequestPage {
        try await graphQL.list(filter: filter, after: cursor)
    }

    func details(number: Int) async throws -> GitHubPullRequest {
        try await graphQL.details(number: number)
    }

    func checks(number: Int, head: String) async throws -> [GitHubPullRequestCheck] {
        try await graphQL.checks(number: number, head: head)
    }

    func commits(number: Int) async throws -> [GitHubPullRequestCommit] {
        try await graphQL.commits(number: number)
    }

    func branches() async throws -> [String] {
        struct Branch: Decodable { let name: String }
        let branches: [Branch] = try await pages("branches")
        return Array(Set(branches.map(\.name))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func commitDetails(_ oid: String) async throws -> GitHubPullRequestCommitDetails {
        let pages: [GitHubPullRequestCommitDetails] = try await pagedResponse("commits/\(oid)")
        guard let first = pages.first else {
            throw GitHubPullRequestError.message("GitHub did not return commit details.")
        }
        return GitHubPullRequestCommitDetails(
            commit: first.commit,
            stats: first.stats,
            files: pages.flatMap { $0.files ?? [] }
        )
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
        try await graphQL.reviewThreads(number: number)
    }

    func setThreadResolved(_ thread: GitHubPullRequestThread, resolved: Bool) async throws {
        try await graphQL.setThreadResolved(thread, resolved: resolved)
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

    func edit(number: Int, title: String, body: String, base: String?) async throws {
        var fields = ["-f", "title=\(title)", "-f", "body=\(body)"]
        if let base { fields += ["-f", "base=\(base)"] }
        try await write("pulls/\(number)", method: "PATCH", fields: fields)
    }

    func setOpen(number: Int, open: Bool) async throws {
        try await write("pulls/\(number)", method: "PATCH", fields: ["-f", "state=\(open ? "open" : "closed")"])
    }

    func setDraft(_ pr: GitHubPullRequest, draft: Bool) async throws {
        try await graphQL.setDraft(pr, draft: draft)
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
        try await graphQL.enableAutoMerge(pr, method: method)
    }

    func disableAutoMerge(_ pr: GitHubPullRequest) async throws {
        try await graphQL.disableAutoMerge(pr)
    }

    func setQueued(_ pr: GitHubPullRequest, queued: Bool) async throws {
        try await graphQL.setQueued(pr, queued: queued)
    }

    func create(title: String, body: String, base: String, head: String, draft: Bool) async throws -> Int {
        let result = try await api("pulls", arguments: [
            "--method", "POST", "-f", "title=\(title)", "-f", "body=\(body)", "-f", "base=\(base)",
            "-f", "head=\(head)", "-F", "draft=\(draft)"
        ])
        struct Created: Decodable { let number: Int }
        return try decode(Created.self, from: result).number
    }

    private func api(_ endpoint: String, arguments: [String] = []) async throws -> GitHubCLIResult {
        try await cli.run(["api", "repos/\(repository.nameWithOwner)/\(endpoint)", "--hostname", repository.hostname] + arguments, at: path)
    }

    private func pages<Item: Decodable>(_ endpoint: String) async throws -> [Item] {
        let pages: [[Item]] = try await pagedResponse(endpoint)
        return pages.flatMap { $0 }
    }

    private func pagedResponse<Page: Decodable>(_ endpoint: String) async throws -> [Page] {
        let result = try await api("\(endpoint)?per_page=100", arguments: ["--paginate", "--slurp"])
        return try decode([Page].self, from: result)
    }

    private func write(_ endpoint: String, method: String, fields: [String]) async throws {
        let result = try await api(endpoint, arguments: ["--method", method, "--silent"] + fields)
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
