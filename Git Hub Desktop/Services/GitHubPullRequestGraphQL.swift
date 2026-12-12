import Apollo
import ApolloAPI
import Foundation
import GitHubGraphQL

struct GitHubPullRequestGraphQL {
    let repository: GitHubPullRequestRepository
    let path: String
    let cli: GitHubCLIService

    private var coordinates: (owner: String, name: String) {
        let parts = repository.nameWithOwner.split(separator: "/", maxSplits: 1).map(String.init)
        return (parts.first ?? "", parts.last ?? "")
    }

    func list(filter: GitHubPullRequestFilter, after cursor: String?) async throws -> GitHubPullRequestPage {
        let (owner, name) = coordinates
        let query = PullRequestListQuery(
            owner: owner, name: name,
            states: filter.states.map { GraphQLEnum(rawValue: $0) },
            cursor: cursor.map { .some($0) } ?? .none
        )
        let data = try await fetch(query, using: makeClient())
        guard let connection = data.repository?.pullRequests else {
            throw GitHubPullRequestError.message("GitHub couldn’t find this repository.")
        }
        let nodes = try (connection.nodes ?? []).compactMap { $0 }.map {
            GitHubPullRequestSummary(
                number: $0.number, title: $0.title, state: $0.state.rawValue, isDraft: $0.isDraft,
                author: $0.author.map { GitHubPullRequestAuthor(login: $0.login, name: nil) },
                updatedAt: try date($0.updatedAt)
            )
        }
        return GitHubPullRequestPage(
            nodes: nodes,
            pageInfo: .init(endCursor: connection.pageInfo.endCursor, hasNextPage: connection.pageInfo.hasNextPage)
        )
    }

    func details(number: Int) async throws -> GitHubPullRequest {
        let (owner, name) = coordinates
        let query = PullRequestDetailsQuery(owner: owner, name: name, number: try graphQLNumber(number))
        let data = try await fetch(query, using: makeClient())
        guard let pr = data.repository?.pullRequest else {
            throw GitHubPullRequestError.message("GitHub couldn’t find pull request #\(number).")
        }
        return GitHubPullRequest(
            id: pr.id, number: pr.number, title: pr.title, state: pr.state.rawValue, isDraft: pr.isDraft,
            author: pr.author.map { GitHubPullRequestAuthor(login: $0.login, name: nil) },
            updatedAt: try date(pr.updatedAt), body: pr.body, url: try webURL(pr.url), createdAt: try date(pr.createdAt),
            headRefName: pr.headRefName, headRefOid: pr.headRefOid,
            headRepository: pr.headRepository.map { .init(nameWithOwner: $0.nameWithOwner) },
            baseRefName: pr.baseRefName, baseRefOid: pr.baseRefOid,
            reviewDecision: pr.reviewDecision?.rawValue, mergeStateStatus: pr.mergeStateStatus.rawValue,
            isInMergeQueue: pr.isInMergeQueue, isMergeQueueEnabled: pr.isMergeQueueEnabled, viewerCanClose: pr.viewerCanClose,
            viewerCanReopen: pr.viewerCanReopen, viewerCanUpdate: pr.viewerCanUpdate,
            viewerCanEnableAutoMerge: pr.viewerCanEnableAutoMerge, viewerCanDisableAutoMerge: pr.viewerCanDisableAutoMerge,
            viewerDidAuthor: pr.author?.login == data.viewer.login,
            autoMergeRequest: pr.autoMergeRequest.map { .init(mergeMethod: $0.mergeMethod.rawValue) },
            additions: pr.additions, deletions: pr.deletions, changedFiles: pr.changedFiles,
            labels: pr.labels.map { connection in
                .init(nodes: connection.nodes?.map { $0.map { .init(name: $0.name) } }, totalCount: connection.totalCount)
            },
            assignees: .init(
                nodes: pr.assignees.nodes?.map { $0.map { .init(login: $0.login, name: nil) } },
                totalCount: pr.assignees.totalCount
            ),
            milestone: pr.milestone.map { .init(name: $0.name) },
            reviewRequests: pr.reviewRequests.map { connection in
                .init(
                    nodes: connection.nodes?.map { request in
                        request.map { .init(requestedReviewer: reviewer($0.requestedReviewer)) }
                    },
                    totalCount: connection.totalCount
                )
            },
            repository: .init(
                viewerPermission: pr.repository.viewerPermission?.rawValue,
                mergeCommitAllowed: pr.repository.mergeCommitAllowed,
                squashMergeAllowed: pr.repository.squashMergeAllowed,
                rebaseMergeAllowed: pr.repository.rebaseMergeAllowed
            )
        )
    }

    func checks(number: Int, head: String) async throws -> [GitHubPullRequestCheck] {
        let client = try await makeClient()
        let (owner, name) = coordinates
        let number = try graphQLNumber(number)
        return try await collectPages { cursor in
            let query = PullRequestChecksQuery(owner: owner, name: name, number: number, head: head, cursor: cursor)
            let data = try await fetch(query, using: client)
            guard let commit = data.repository?.object?.asCommit else {
                throw GitHubPullRequestError.message("GitHub couldn’t find the reviewed commit. Refresh this pull request and try again.")
            }
            guard let contexts = commit.statusCheckRollup?.contexts else { return ([], nil) }
            let checks: [GitHubPullRequestCheck] = (contexts.nodes ?? []).compactMap { node in
                if let run = node?.asCheckRun {
                    return GitHubPullRequestCheck(
                        id: run.id, name: run.name, targetURL: run.detailsUrl.flatMap(URL.init(string:)),
                        conclusion: run.conclusion?.rawValue, state: run.status.rawValue, isRequired: run.isRequired,
                        workflowName: run.checkSuite.workflowRun?.workflow.name
                    )
                }
                if let status = node?.asStatusContext {
                    return GitHubPullRequestCheck(
                        id: status.id, name: status.context, targetURL: status.targetUrl.flatMap(URL.init(string:)),
                        conclusion: nil, state: status.state.rawValue, isRequired: status.isRequired, workflowName: nil
                    )
                }
                return nil
            }
            return (checks, nextCursor(contexts.pageInfo.fragments.pullRequestPageInfo))
        }
    }

    func commits(number: Int) async throws -> [GitHubPullRequestCommit] {
        let client = try await makeClient()
        let (owner, name) = coordinates
        let number = try graphQLNumber(number)
        return try await collectPages { cursor in
            let query = PullRequestCommitsQuery(owner: owner, name: name, number: number, cursor: cursor)
            let data = try await fetch(query, using: client)
            guard let connection = data.repository?.pullRequest?.commits else {
                throw GitHubPullRequestError.message("GitHub couldn’t find the pull request’s commits.")
            }
            let commits = try (connection.nodes ?? []).compactMap { $0?.commit }.map { commit in
                GitHubPullRequestCommit(
                    oid: commit.oid, headline: commit.headline, url: try webURL(commit.url),
                    author: try commit.author.map { .init(name: $0.name, date: try $0.date.map(date)) }
                )
            }
            return (commits, nextCursor(connection.pageInfo.fragments.pullRequestPageInfo))
        }
    }

    func reviewThreads(number: Int) async throws -> [GitHubPullRequestThread] {
        let client = try await makeClient()
        let (owner, name) = coordinates
        let number = try graphQLNumber(number)
        return try await collectPages { cursor in
            let query = PullRequestReviewThreadsQuery(owner: owner, name: name, number: number, cursor: cursor)
            let data = try await fetch(query, using: client)
            guard let connection = data.repository?.pullRequest?.reviewThreads else {
                throw GitHubPullRequestError.message("GitHub couldn’t find the pull request’s review threads.")
            }
            let threads = (connection.nodes ?? []).compactMap { $0 }.map { node in
                GitHubPullRequestThread(
                    id: node.id, isResolved: node.isResolved, isOutdated: node.isOutdated, viewerCanReply: node.viewerCanReply,
                    viewerCanResolve: node.viewerCanResolve, viewerCanUnresolve: node.viewerCanUnresolve,
                    rootCommentID: node.comments.nodes?.compactMap { $0 }.first?.id
                )
            }
            return (threads, nextCursor(connection.pageInfo.fragments.pullRequestPageInfo))
        }
    }

    func setThreadResolved(_ thread: GitHubPullRequestThread, resolved: Bool) async throws {
        let client = try await makeClient()
        if resolved {
            try await perform(ResolvePullRequestThreadMutation(input: .init(threadId: thread.id)), using: client)
        } else {
            try await perform(UnresolvePullRequestThreadMutation(input: .init(threadId: thread.id)), using: client)
        }
    }

    func setDraft(_ pr: GitHubPullRequest, draft: Bool) async throws {
        let client = try await makeClient()
        if draft {
            try await perform(ConvertPullRequestToDraftMutation(input: .init(pullRequestId: pr.id)), using: client)
        } else {
            try await perform(MarkPullRequestReadyMutation(input: .init(pullRequestId: pr.id)), using: client)
        }
    }

    func enableAutoMerge(_ pr: GitHubPullRequest, method: GitHubPullRequestMergeMethod?) async throws {
        let client = try await makeClient()
        var input = EnablePullRequestAutoMergeInput(pullRequestId: pr.id)
        input.expectedHeadOid = .some(pr.headRefOid)
        if let method {
            input.mergeMethod = .some(GraphQLEnum(rawValue: method.rawValue.uppercased()))
        }
        try await perform(EnablePullRequestAutoMergeMutation(input: input), using: client)
    }

    func disableAutoMerge(_ pr: GitHubPullRequest) async throws {
        let client = try await makeClient()
        try await perform(DisablePullRequestAutoMergeMutation(input: .init(pullRequestId: pr.id)), using: client)
    }

    func setQueued(_ pr: GitHubPullRequest, queued: Bool) async throws {
        let client = try await makeClient()
        if queued {
            var input = EnqueuePullRequestInput(pullRequestId: pr.id)
            input.expectedHeadOid = .some(pr.headRefOid)
            try await perform(EnqueuePullRequestMutation(input: input), using: client)
        } else {
            try await perform(DequeuePullRequestMutation(input: .init(id: pr.id)), using: client)
        }
    }

    private func makeClient() async throws -> ApolloClient {
        let host = repository.hostname.lowercased()
        var endpoint = URLComponents()
        endpoint.scheme = "https"
        endpoint.host = host == "github.com" || host.hasSuffix(".ghe.com") ? "api.\(host)" : host
        endpoint.path = host == "github.com" || host.hasSuffix(".ghe.com") ? "/graphql" : "/api/graphql"
        guard let url = endpoint.url else {
            throw GitHubPullRequestError.message("This repository does not have a valid GitHub API host.")
        }

        let credentials = try await cli.run(["auth", "token", "--hostname", host], at: path)
        let token = credentials.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard credentials.isSuccess, !token.isEmpty else {
            throw GitHubPullRequestError.message("Sign in to \(host) with GitHub CLI to use pull requests.")
        }
        try Task.checkCancellation()

        let store = ApolloStore()
        let transport = RequestChainNetworkTransport(
            urlSession: URLSession.shared,
            interceptorProvider: DefaultInterceptorProvider.shared,
            store: store,
            endpointURL: url,
            additionalHeaders: ["Authorization": "Bearer \(token)"]
        )
        return ApolloClient(
            networkTransport: transport, store: store,
            defaultRequestConfiguration: .init(requestTimeout: 30, writeResultsToCache: false)
        )
    }

    private func fetch<Query: GraphQLQuery>(_ query: Query, using client: ApolloClient) async throws -> Query.Data
    where Query.ResponseFormat == SingleResponseFormat {
        try await responseData(client.fetch(query: query, cachePolicy: .networkOnly))
    }

    private func perform<Mutation: GraphQLMutation>(_ mutation: Mutation, using client: ApolloClient) async throws
    where Mutation.ResponseFormat == SingleResponseFormat {
        _ = try await responseData(client.perform(mutation: mutation))
    }

    private func responseData<Operation: GraphQLOperation>(_ response: GraphQLResponse<Operation>) throws -> Operation.Data {
        if let errors = response.errors, !errors.isEmpty {
            let messages = errors.compactMap(\.message)
            throw GitHubPullRequestError.message(messages.isEmpty ? "GitHub rejected the GraphQL request." : messages.joined(separator: "\n"))
        }
        guard let data = response.data else {
            throw GitHubPullRequestError.message("GitHub returned no data for this request.")
        }
        return data
    }

    private func collectPages<Item>(
        _ load: (GraphQLNullable<String>) async throws -> ([Item], String?)
    ) async throws -> [Item] {
        var items: [Item] = []
        var encountered: Set<String> = []
        var cursor: GraphQLNullable<String> = .none
        while true {
            try Task.checkCancellation()
            let (page, next) = try await load(cursor)
            items += page
            guard let next else { return items }
            guard encountered.insert(next).inserted else {
                throw GitHubPullRequestError.message("GitHub returned a repeated page cursor. Refresh and try again.")
            }
            cursor = .some(next)
        }
    }

    private func nextCursor(_ page: PullRequestPageInfo) -> String? {
        page.hasNextPage ? page.endCursor : nil
    }

    private func graphQLNumber(_ value: Int) throws -> Int32 {
        guard let number = Int32(exactly: value), number > 0 else {
            throw GitHubPullRequestError.message("This pull request number is outside GitHub’s supported range.")
        }
        return number
    }

    private func date(_ value: String) throws -> Date {
        let standard = Date.ISO8601FormatStyle()
        if let result = try? standard.parse(value) { return result }
        return try Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value)
    }

    private func webURL(_ value: String) throws -> URL {
        guard let url = URL(string: value) else {
            throw GitHubPullRequestError.message("GitHub returned an invalid link.")
        }
        return url
    }

    private func reviewer(
        _ person: PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer?
    ) -> GitHubPullRequestAuthor? {
        guard let person else { return nil }
        if let login = person.asUser?.login ?? person.asBot?.login ?? person.asMannequin?.login {
            return GitHubPullRequestAuthor(login: login, name: nil)
        }
        if let name = person.asTeam?.name ?? person.asEnterpriseTeam?.name {
            return GitHubPullRequestAuthor(login: nil, name: name)
        }
        return nil
    }
}
