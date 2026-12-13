import Foundation

nonisolated struct GitHubRepositoryActor: Decodable, Sendable {
    let id: Int64?
    let login: String
}

nonisolated struct GitHubRepositoryActivity: Decodable, Identifiable, Sendable {
    enum Period: String, CaseIterable, Sendable {
        case week, month, quarter, year

        var title: String {
            switch self {
            case .week: "Last 7 days"
            case .month: "Last month"
            case .quarter: "Last 3 months"
            case .year: "Last year"
            }
        }
    }

    let id: Int64
    let ref: String?
    let before: String?
    let after: String?
    private let activityType: String?
    private let pushType: String?
    private let timestamp: Date?
    private let pushedAt: Date?
    private let actor: GitHubRepositoryActor?
    private let pusher: GitHubRepositoryActor?

    var date: Date? { timestamp ?? pushedAt }
    var login: String? { (actor ?? pusher)?.login }
    var refName: String? {
        guard let ref, !ref.isEmpty else { return nil }
        if ref.hasPrefix("refs/heads/") { return String(ref.dropFirst("refs/heads/".count)) }
        if ref.hasPrefix("refs/tags/") { return String(ref.dropFirst("refs/tags/".count)) }
        return ref
    }

    var title: String {
        switch activityType ?? pushType {
        case "push", "normal": "Push"
        case "force_push", "force": "Force push"
        case "branch_creation": "Branch created"
        case "branch_deletion": "Branch deleted"
        case "pr_merge": "Pull request merged"
        case "merge_queue_merge": "Merged by merge queue"
        case let type?: type.replacingOccurrences(of: "_", with: " ").capitalized
        case nil: "Repository update"
        }
    }

    func changeURL(in repository: GitHubRepositorySummary) -> URL? {
        guard let after, Self.isCommit(after) else { return nil }
        if let before, Self.isCommit(before), before != after {
            return repository.webURL.appending(path: "compare/\(before)...\(after)")
        }
        return repository.webURL.appending(path: "commit/\(after)")
    }

    private static func isCommit(_ value: String) -> Bool {
        value.count >= 7 && value.count <= 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        } && value.contains { $0 != "0" }
    }

    private enum CodingKeys: String, CodingKey {
        case id, ref, before, after, timestamp, actor, pusher
        case activityType = "activity_type"
        case pushType = "push_type"
        case pushedAt = "pushed_at"
    }
}

nonisolated struct GitHubRepositoryContributor: Decodable, Sendable {
    struct Week: Decodable, Sendable {
        let commits: Int

        private enum CodingKeys: String, CodingKey { case commits = "c" }
    }

    let author: GitHubRepositoryActor?
    let total: Int
    let weeks: [Week]?
}

nonisolated enum GitHubRepositoryContributors: Sendable {
    case preparing
    case ready([GitHubRepositoryContributor])
}

nonisolated struct GitHubRepositoryTraffic: Decodable, Sendable {
    enum Metric: String, Sendable { case views, clones }

    struct Day: Decodable, Identifiable, Sendable {
        let timestamp: Date
        let count: Int
        let uniques: Int

        var id: Date { timestamp }
    }

    let count: Int
    let uniques: Int
    let days: [Day]

    private enum CodingKeys: String, CodingKey { case count, uniques, views, clones }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        count = try fields.decode(Int.self, forKey: .count)
        uniques = try fields.decode(Int.self, forKey: .uniques)
        if fields.contains(.views) { days = try fields.decode([Day].self, forKey: .views) }
        else { days = try fields.decode([Day].self, forKey: .clones) }
    }
}

nonisolated struct GitHubRepositoryReferral: Decodable, Sendable {
    let referrer: String
    let count: Int
    let uniques: Int
}

nonisolated struct GitHubRepositoryPopularPath: Decodable, Sendable {
    let path: String
    let title: String
    let count: Int
    let uniques: Int
}
