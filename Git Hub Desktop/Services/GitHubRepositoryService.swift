import Foundation

nonisolated enum GitHubRepositoryVisibility: String, CaseIterable, Sendable {
    case `public`, `private`, `internal`

    var title: String { rawValue.capitalized }
}

nonisolated struct GitHubRepositorySummary: Decodable, Identifiable, Sendable {
    let id: Int64
    let name: String
    let fullName: String
    let webURL: URL
    let summary: String?
    let language: String?
    let topics: [String]?
    let archived: Bool
    let fork: Bool
    let pushedAt: Date?

    private let visibility: String?
    private let isPrivate: Bool

    var owner: String { String(fullName.prefix { $0 != "/" }) }
    var displayVisibility: GitHubRepositoryVisibility {
        visibility.flatMap(GitHubRepositoryVisibility.init(rawValue:)) ?? (isPrivate ? .private : .public)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, language, topics, archived, fork, visibility
        case fullName = "full_name"
        case webURL = "html_url"
        case summary = "description"
        case isPrivate = "private"
        case pushedAt = "pushed_at"
    }

    func matches(_ query: String) -> Bool {
        fullName.localizedStandardContains(query) ||
            summary?.localizedStandardContains(query) == true ||
            language?.localizedStandardContains(query) == true ||
            topics?.contains { $0.localizedStandardContains(query) } == true
    }
}

nonisolated struct GitHubRepositoryService: Sendable {
    private let cli = GitHubCLIService()

    struct Library: Sendable {
        let account: String
        let repositories: [GitHubRepositorySummary]
    }

    struct SearchPage: Decodable, Sendable {
        static let pageSize = 30
        static let resultLimit = 1_000

        let totalCount: Int
        let incomplete: Bool
        let repositories: [GitHubRepositorySummary]

        private enum CodingKeys: String, CodingKey {
            case totalCount = "total_count"
            case incomplete = "incomplete_results"
            case repositories = "items"
        }

        func nextPage(after page: Int) -> Int? {
            guard !repositories.isEmpty, page * Self.pageSize < min(totalCount, Self.resultLimit) else { return nil }
            return page + 1
        }
    }

    func library() async throws -> Library {
        struct Account: Decodable, Sendable { let login: String }
        async let account: Account = get("user")
        async let pages: [[GitHubRepositorySummary]] = get(
            "user/repos?per_page=100&sort=pushed&direction=desc", arguments: ["--paginate", "--slurp"]
        )
        let (profile, repositoryPages) = try await (account, pages)
        var seen = Set<Int64>()
        let repositories = repositoryPages.lazy.flatMap { $0 }.filter { seen.insert($0.id).inserted }
        return Library(account: profile.login, repositories: Array(repositories))
    }

    func search(_ query: String, page: Int) async throws -> SearchPage {
        try await get("search/repositories", arguments: [
            "-f", "q=\(query)", "-F", "page=\(page)", "-F", "per_page=\(SearchPage.pageSize)"
        ])
    }

    private func get<Value: Decodable>(_ resource: String, arguments: [String] = []) async throws -> Value {
        let result = try await cli.run(["api", "--hostname", "github.com", "--method", "GET", resource] + arguments)
        try Task.checkCancellation()
        guard result.isSuccess else {
            if result.exitCode == 127 { throw GitHubRepositoryError.cliUnavailable }
            let message = result.output.split(separator: "\n").last.map(String.init) ?? ""
            if result.output.localizedStandardContains("gh auth login") || message.contains("HTTP 401") {
                throw GitHubRepositoryError.signInRequired
            }
            throw GitHubRepositoryError.requestFailed(message)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(Value.self, from: Data(result.standardOutput.utf8))
        } catch {
            throw GitHubRepositoryError.requestFailed("GitHub returned repository data the app couldn’t read.")
        }
    }
}

nonisolated enum GitHubRepositoryError: LocalizedError {
    case cliUnavailable, signInRequired, requestFailed(String)

    var needsSettings: Bool {
        switch self {
        case .cliUnavailable, .signInRequired: true
        case .requestFailed: false
        }
    }

    var errorDescription: String? {
        switch self {
        case .cliUnavailable: "Install GitHub CLI to browse repositories."
        case .signInRequired: "Sign in to GitHub CLI in Settings, then try again."
        case .requestFailed(let message): message.isEmpty ? "GitHub couldn’t complete the request." : message
        }
    }
}
