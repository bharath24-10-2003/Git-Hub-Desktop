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
    private(set) var topics: [String]?
    let archived: Bool
    let fork: Bool
    let pushedAt: Date?

    private let visibility: String?
    private let isPrivate: Bool

    var owner: String { String(fullName.prefix { $0 != "/" }) }
    var displayVisibility: GitHubRepositoryVisibility {
        visibility.flatMap(GitHubRepositoryVisibility.init(rawValue:)) ?? (isPrivate ? .private : .public)
    }

    fileprivate mutating func setTopics(_ names: [String]) { topics = names }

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

    func matches(remoteURL: String) -> Bool {
        let remote = remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = remote.hasPrefix("git@github.com:")
            ? "ssh://git@github.com/\(remote.dropFirst("git@github.com:".count))"
            : remote
        guard let url = URL(string: address),
              let host = url.host?.lowercased(), host == "github.com" || host == "ssh.github.com" else { return false }
        var path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path.lowercased().hasSuffix(".git") { path.removeLast(4) }
        return path.caseInsensitiveCompare(fullName) == .orderedSame
    }
}

nonisolated struct GitHubRepositoryService: Sendable {
    private let cli = GitHubCLIService()

    private struct ValidationResponse: Decodable {
        struct Issue: Decodable { let message: String? }
        let errors: [Issue]?
    }

    struct Library: Sendable {
        let account: String
        let repositories: [GitHubRepositorySummary]
    }

    enum OwnerKind: String, Sendable {
        case personal = "User"
        case organization = "Organization"
    }

    struct Details: Decodable, Sendable {
        struct License: Decodable, Sendable { let name: String }
        private struct Permissions: Decodable { let admin: Bool? }
        private struct Owner: Decodable { let type: String? }

        private(set) var summary: GitHubRepositorySummary
        let defaultBranch: String?
        let httpsCloneURL: String?
        let sshCloneURL: String?
        let homepage: String?
        let license: License?
        let canAdminister: Bool
        let ownerKind: OwnerKind?

        var canEditGeneralSettings: Bool { canAdminister && !summary.archived }

        fileprivate mutating func setTopics(_ names: [String]) { summary.setTopics(names) }

        private enum CodingKeys: String, CodingKey {
            case defaultBranch = "default_branch"
            case httpsCloneURL = "clone_url"
            case sshCloneURL = "ssh_url"
            case homepage, license, permissions, owner
        }

        init(from decoder: any Decoder) throws {
            summary = try GitHubRepositorySummary(from: decoder)
            let values = try decoder.container(keyedBy: CodingKeys.self)
            defaultBranch = try values.decodeIfPresent(String.self, forKey: .defaultBranch)
            httpsCloneURL = try values.decodeIfPresent(String.self, forKey: .httpsCloneURL)
            sshCloneURL = try values.decodeIfPresent(String.self, forKey: .sshCloneURL)
            homepage = try values.decodeIfPresent(String.self, forKey: .homepage)
            license = try values.decodeIfPresent(License.self, forKey: .license)
            canAdminister = try values.decodeIfPresent(Permissions.self, forKey: .permissions)?.admin == true
            ownerKind = try values.decodeIfPresent(Owner.self, forKey: .owner)?.type.flatMap(OwnerKind.init(rawValue:))
        }
    }

    struct Readme: Sendable {
        let text: String
        let name: String
        let webURL: URL
        let downloadURL: URL?

        var isMarkdown: Bool {
            ["md", "markdown", "mdown", "mkd", "mkdn"].contains((name as NSString).pathExtension.lowercased())
        }

        var imageBaseURL: URL? {
            guard let downloadURL, var components = URLComponents(url: downloadURL, resolvingAgainstBaseURL: false) else { return nil }
            components.query = nil
            components.fragment = nil
            return components.url?.deletingLastPathComponent()
        }
    }

    struct Release: Decodable, Sendable {
        let name: String?
        let tag: String
        let webURL: URL
        let publishedAt: Date?

        var title: String { name.flatMap { $0.isEmpty ? nil : $0 } ?? tag }

        private enum CodingKeys: String, CodingKey {
            case name
            case tag = "tag_name"
            case webURL = "html_url"
            case publishedAt = "published_at"
        }
    }

    struct Branch: Decodable, Identifiable, Hashable, Sendable {
        struct Commit: Decodable, Hashable, Sendable { let sha: String }

        let name: String
        let commit: Commit

        var id: String { name }
    }

    struct CommitSummary: Decodable, Identifiable, Sendable {
        struct Metadata: Decodable, Sendable {
            struct Person: Decodable, Sendable {
                let name: String?
                let date: Date?
            }

            let message: String
            let author: Person?
            let committer: Person?
        }

        struct Account: Decodable, Sendable { let login: String }

        let sha: String
        let webURL: URL
        let commit: Metadata
        let author: Account?

        var id: String { sha }
        var shortSHA: String { String(sha.prefix(7)) }
        var title: String {
            let headline = commit.message.split(maxSplits: 1, whereSeparator: \.isNewline).first
            return headline.map { String($0) } ?? "Untitled commit"
        }
        var authorName: String? { commit.author?.name ?? author?.login }
        var date: Date? { commit.committer?.date ?? commit.author?.date }

        private enum CodingKeys: String, CodingKey {
            case sha, commit, author
            case webURL = "html_url"
        }
    }

    struct CommitPage: Sendable {
        static let pageSize = 40

        let commits: [CommitSummary]
        let nextPage: Int?
    }

    struct Directory: Decodable, Sendable {
        struct Entry: Decodable, Hashable, Identifiable, Sendable {
            let path: String
            let mode: String
            let sha: String
            let size: Int?

            var id: String { path }
            var isFolder: Bool { mode == "040000" }
            var isSymlink: Bool { mode == "120000" }
            var isSubmodule: Bool { mode == "160000" }
        }

        let entries: [Entry]
        let truncated: Bool

        private enum CodingKeys: String, CodingKey {
            case entries = "tree"
            case truncated
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            truncated = try values.decode(Bool.self, forKey: .truncated)
            entries = try values.decode([Entry].self, forKey: .entries).sorted { lhs, rhs in
                if lhs.isFolder != rhs.isFolder { return lhs.isFolder }
                return lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
            }
        }
    }

    enum FilePreview: Sendable {
        case text(String)
        case unavailable(String)

        static let byteLimit = 256 * 1024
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
        async let account = accountLogin()
        async let pages: [[GitHubRepositorySummary]] = get(
            "user/repos?per_page=100&sort=pushed&direction=desc", arguments: ["--paginate", "--slurp"]
        )
        let (profile, repositoryPages) = try await (account, pages)
        var seen = Set<Int64>()
        let repositories = repositoryPages.lazy.flatMap { $0 }.filter { seen.insert($0.id).inserted }
        return Library(account: profile, repositories: Array(repositories))
    }

    func accountLogin() async throws -> String {
        struct Account: Decodable { let login: String }
        let account: Account = try await get("user")
        return account.login
    }

    func organizations() async throws -> [String] {
        struct Organization: Decodable { let login: String }
        let pages: [[Organization]] = try await get("user/orgs?per_page=100", arguments: ["--paginate", "--slurp"])
        return Set(pages.joined().map(\.login)).sorted(using: .localizedStandard)
    }

    func create(
        account: String, organization: String?, name: String, description: String, isPrivate: Bool, addReadme: Bool
    ) async throws -> GitHubRepositorySummary {
        let activeAccount = try await accountLogin()
        guard activeAccount.caseInsensitiveCompare(account) == .orderedSame else {
            throw GitHubRepositoryError.requestFailed("The active GitHub account changed. Reload the owner options before creating a repository.")
        }

        let resource = organization.map { "orgs/\($0)/repos" } ?? "user/repos"
        do {
            return try await request(resource, method: "POST", arguments: [
                "-f", "name=\(name)", "-f", "description=\(description)",
                "-F", "private=\(isPrivate)", "-F", "auto_init=\(addReadme)"
            ])
        } catch GitHubRepositoryError.notFound where organization != nil {
            throw GitHubRepositoryError.requestFailed("GitHub couldn’t find this organization or grant access to it for the active account.")
        }
    }

    func search(_ query: String, page: Int) async throws -> SearchPage {
        try await get("search/repositories", arguments: [
            "-f", "q=\(query)", "-F", "page=\(page)", "-F", "per_page=\(SearchPage.pageSize)"
        ])
    }

    func details(for repository: GitHubRepositorySummary) async throws -> Details {
        try await get("repos/\(repository.fullName)")
    }

    func collaborators(for repository: GitHubRepositorySummary, directOnly: Bool = false) async throws -> [Collaborator] {
        let affiliation = directOnly ? "direct" : "all"
        let pages: [[Collaborator]] = try await get(
            "repos/\(repository.fullName)/collaborators?affiliation=\(affiliation)&per_page=100", arguments: ["--paginate", "--slurp"]
        )
        var seen = Set<Int64>()
        return pages.joined().filter { seen.insert($0.id).inserted }
            .sorted { $0.login.localizedStandardCompare($1.login) == .orderedAscending }
    }

    func pendingInvitations(for repository: GitHubRepositorySummary) async throws -> [Invitation] {
        let pages: [[Invitation]] = try await get(
            "repos/\(repository.fullName)/invitations?per_page=100", arguments: ["--paginate", "--slurp"]
        )
        var seen = Set<Int64>()
        return pages.joined().filter { $0.expired != true && seen.insert($0.id).inserted }
            .sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
    }

    func updateCollaboratorRole(
        _ collaborator: Collaborator, to role: CollaboratorRole, in repository: GitHubRepositorySummary, account: String
    ) async throws {
        let current = try await confirmedAccessRepository(repository, account: account)
        guard current.ownerKind == .organization else {
            throw GitHubRepositoryError.requestFailed("GitHub supports changing collaborator roles on organization repositories.")
        }
        let resource = try await confirmedCollaboratorEndpoint(collaborator, in: current)
        try Task.checkCancellation()
        let result = try await runRequest(resource, method: "PUT", arguments: ["-f", "permission=\(role.apiPermission)"])
        guard result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            // GitHub can create an invitation if access was removed after the confirmation check.
            if let invitation: Invitation = try? decode(result), invitation.invitee?.id == collaborator.id {
                let invitationEndpoint = "repos/\(current.summary.fullName)/invitations/\(invitation.id)"
                do {
                    _ = try await runRequest(invitationEndpoint, method: "DELETE", arguments: ["--silent"])
                } catch {
                    throw GitHubRepositoryError.requestFailed("GitHub created an invitation because access changed. Check the Invitations list before retrying.")
                }
                throw GitHubRepositoryError.settingsChanged
            }
            throw GitHubRepositoryError.requestFailed("GitHub returned an unexpected response. Refresh Access before retrying.")
        }
    }

    func removeCollaborator(_ collaborator: Collaborator, from repository: GitHubRepositorySummary, account: String) async throws {
        let current = try await confirmedAccessRepository(repository, account: account)
        let resource = try await confirmedCollaboratorEndpoint(collaborator, in: current)
        try Task.checkCancellation()
        _ = try await runRequest(resource, method: "DELETE", arguments: ["--silent"])
    }

    func cancelInvitation(_ invitation: Invitation, in repository: GitHubRepositorySummary, account: String) async throws {
        let current = try await confirmedAccessRepository(repository, account: account)
        let pending = try await pendingInvitations(for: current.summary)
        guard pending.contains(where: { $0.id == invitation.id }) else {
            throw GitHubRepositoryError.settingsChanged
        }
        try Task.checkCancellation()
        _ = try await runRequest("repos/\(current.summary.fullName)/invitations/\(invitation.id)", method: "DELETE", arguments: ["--silent"])
    }

    private func confirmedAccessRepository(_ repository: GitHubRepositorySummary, account: String) async throws -> Details {
        let current = try await confirmedRepository(repository, account: account)
        guard !current.summary.archived else { throw GitHubRepositoryError.settingsChanged }
        return current
    }

    private func confirmedCollaboratorEndpoint(_ collaborator: Collaborator, in current: Details) async throws -> String {
        guard let ownerKind = current.ownerKind, collaborator.canManage(in: current.summary) else {
            throw GitHubRepositoryError.settingsChanged
        }
        let direct = try await collaborators(for: current.summary, directOnly: ownerKind == .organization)
        guard let latest = direct.first(where: { $0.id == collaborator.id }),
              latest.login.caseInsensitiveCompare(collaborator.login) == .orderedSame,
              latest.roleTitle == collaborator.roleTitle else {
            throw GitHubRepositoryError.settingsChanged
        }
        return "repos/\(current.summary.fullName)/collaborators/\(latest.login)"
    }

    func rulesets(for repository: GitHubRepositorySummary) async throws -> [Ruleset] {
        let pages: [[Ruleset]] = try await get(
            "repos/\(repository.fullName)/rulesets?includes_parents=true&per_page=100",
            arguments: ["--paginate", "--slurp"]
        )
        var seen = Set<Int64>()
        return pages.joined().filter { seen.insert($0.id).inserted }.sorted {
            let lhsInherited = $0.isInherited(by: repository)
            let rhsInherited = $1.isInherited(by: repository)
            if lhsInherited != rhsInherited { return !lhsInherited }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func ruleset(_ id: Int64, in repository: GitHubRepositorySummary) async throws -> Ruleset {
        try await get("repos/\(repository.fullName)/rulesets/\(id)?includes_parents=true")
    }

    func createRuleset(_ draft: GitHubRulesetDraft, in repository: GitHubRepositorySummary, account: String) async throws -> Ruleset {
        let payload = try draft.request()
        let current = try await confirmedRepository(repository, account: account)
        guard !current.summary.archived else { throw GitHubRepositoryError.settingsChanged }
        return try await writeRuleset(payload, method: "POST", resource: "repos/\(current.summary.fullName)/rulesets")
    }

    func editableRuleset(_ id: Int64, in repository: GitHubRepositorySummary) async throws -> Ruleset {
        let ruleset: Ruleset = try await get("repos/\(repository.fullName)/rulesets/\(id)?includes_parents=false")
        guard ruleset.id == id, !ruleset.isInherited(by: repository), ruleset.isEditableTarget else {
            throw GitHubRepositoryError.requestFailed("Open this ruleset on GitHub to edit it.")
        }
        return ruleset
    }

    func updateRuleset(_ draft: GitHubRulesetDraft, from original: Ruleset,
                       in repository: GitHubRepositorySummary, account: String) async throws -> Ruleset {
        guard !original.isInherited(by: repository) else { throw GitHubRepositoryError.notFound }
        let payload = try draft.updateRequest(from: original)
        let confirmed = try await confirmedRepository(repository, account: account)
        guard !confirmed.summary.archived else { throw GitHubRepositoryError.settingsChanged }
        let current = try await editableRuleset(original.id, in: confirmed.summary)
        guard current.configurationMatches(original) else { throw GitHubRepositoryError.rulesetChanged }
        guard !payload.isEmpty else { return current }
        let resource = "repos/\(confirmed.summary.fullName)/rulesets/\(original.id)"
        let updated = try await writeRuleset(payload, method: "PUT", resource: resource)
        guard updated.id == original.id else { throw GitHubRepositoryError.notFound }
        return updated
    }

    private func writeRuleset(_ payload: some Encodable, method: String, resource: String) async throws -> Ruleset {
        try await requestJSON(payload, method: method, resource: resource)
    }

    private func requestJSON<Value: Decodable>(_ payload: some Encodable, method: String, resource: String) async throws -> Value {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "payload.json")
        try encoder.encode(payload).write(to: file, options: .atomic)
        try Task.checkCancellation()

        return try await request(resource, method: method, arguments: [
            "--input", file.path, "-H", "Accept: application/vnd.github+json", "-H", "X-GitHub-Api-Version: 2026-03-10"
        ])
    }

    func activeRules(for branch: String, in repository: GitHubRepositorySummary) async throws -> [Rule] {
        guard let ref = Self.encodedBranchName(branch) else { throw GitHubRepositoryError.notFound }
        let pages: [[Rule]] = try await get(
            "repos/\(repository.fullName)/rules/branches/\(ref)?per_page=100",
            arguments: ["--paginate", "--slurp"]
        )
        return Array(pages.joined())
    }

    func searchInvitees(login: String) async throws -> [Invitee] {
        struct Results: Decodable { let items: [Invitee] }

        guard login.count >= 2, Invitee.isValidLogin(login) else { return [] }
        let results: Results = try await get("search/users", arguments: [
            "-f", "q=\(login) in:login type:user", "-F", "per_page=16"
        ])
        return results.items.filter { $0.type == "User" }
    }

    func findInvitee(login: String) async throws -> Invitee {
        guard Invitee.isValidLogin(login) else {
            throw GitHubRepositoryError.requestFailed("Enter a valid GitHub username.")
        }
        let user: Invitee
        do {
            user = try await get("users/\(login)")
        } catch GitHubRepositoryError.notFound {
            throw GitHubRepositoryError.requestFailed("GitHub couldn’t find @\(login). Check the username and try again.")
        }
        guard user.type == "User", user.login.caseInsensitiveCompare(login) == .orderedSame else {
            throw GitHubRepositoryError.requestFailed("Enter the current GitHub username of the person you want to invite.")
        }
        return user
    }

    func invite(
        _ invitee: Invitee, role: CollaboratorRole, to repository: GitHubRepositorySummary,
        ownerKind: OwnerKind
    ) async throws -> Invitation? {
        let current = try await editableDetails(for: repository)
        guard current.ownerKind == ownerKind else { throw GitHubRepositoryError.settingsChanged }
        guard ownerKind == .organization || role == .write else {
            throw GitHubRepositoryError.requestFailed("Personal repositories grant collaborators write access.")
        }

        let account = try await findInvitee(login: invitee.login)
        guard account.id == invitee.id else {
            throw GitHubRepositoryError.requestFailed("The account changed on GitHub. Review the invitation again.")
        }

        let resource = "repos/\(current.summary.fullName)/collaborators/\(account.login)"
        do {
            _ = try await runRequest(resource, method: "GET", arguments: [])
            throw GitHubRepositoryError.requestFailed("@\(account.login) already has collaborator access.")
        } catch GitHubRepositoryError.notFound {
            // GitHub returns 404 when the account is not a repository collaborator.
        }

        let pending = try await pendingInvitations(for: current.summary)
        guard !pending.contains(where: { $0.invitee?.id == account.id }) else {
            throw GitHubRepositoryError.requestFailed("@\(account.login) already has a pending invitation.")
        }

        let fields = ownerKind == .organization ? ["-f", "permission=\(role.apiPermission)"] : []
        let result = try await runRequest(resource, method: "PUT", arguments: fields)
        if result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return nil }
        return try decode(result)
    }

    func updateAbout(
        description: String?, website: String?, from original: Details
    ) async throws -> Details {
        let current = try await editableDetails(for: original.summary)
        var fields: [String] = []
        if let description, description != (current.summary.summary ?? "") {
            guard (current.summary.summary ?? "") == (original.summary.summary ?? "") else {
                throw GitHubRepositoryError.settingsChanged
            }
            fields += ["-f", "description=\(description)"]
        }
        if let website, website != (current.homepage ?? "") {
            guard (current.homepage ?? "") == (original.homepage ?? "") else {
                throw GitHubRepositoryError.settingsChanged
            }
            fields += ["-f", "homepage=\(website)"]
        }
        guard !fields.isEmpty else { return current }
        return try await request("repos/\(current.summary.fullName)", method: "PATCH", arguments: fields)
    }

    func replaceTopics(_ names: [String], from original: Details) async throws -> Details {
        struct Topics: Decodable { let names: [String] }

        var current = try await editableDetails(for: original.summary)
        let resource = "repos/\(current.summary.fullName)/topics"
        let existing: Topics = try await get(resource)
        let saved: Topics
        if Set(existing.names) == Set(names) {
            saved = existing
        } else {
            guard Set(existing.names) == Set(original.summary.topics ?? []) else {
                throw GitHubRepositoryError.settingsChanged
            }
            let fields = names.isEmpty ? ["-F", "names[]"] : names.flatMap { ["-f", "names[]=\($0)"] }
            saved = try await request(resource, method: "PUT", arguments: fields)
        }
        current.setTopics(saved.names)
        return current
    }

    func updateDefaultBranch(_ name: String, from original: Details) async throws -> Details {
        let current = try await editableDetails(for: original.summary)
        if current.defaultBranch == name { return current }
        guard current.defaultBranch == original.defaultBranch else { throw GitHubRepositoryError.settingsChanged }

        guard let target = try await branch(named: name, in: current.summary), target.name == name else {
            throw GitHubRepositoryError.requestFailed("The selected branch is no longer available on GitHub. Choose another branch.")
        }

        let updated: Details = try await request("repos/\(current.summary.fullName)", method: "PATCH", arguments: [
            "-f", "default_branch=\(target.name)"
        ])
        guard updated.defaultBranch == target.name else { throw GitHubRepositoryError.settingsChanged }
        return updated
    }

    func setArchived(_ archived: Bool, for repository: GitHubRepositorySummary, account: String) async throws -> Details {
        let current = try await confirmedRepository(repository, account: account)
        if current.summary.archived == archived { return current }

        let updated: Details = try await request("repos/\(current.summary.fullName)", method: "PATCH", arguments: [
            "-F", "archived=\(archived)"
        ])
        guard updated.summary.id == current.summary.id else { throw GitHubRepositoryError.notFound }
        guard updated.summary.archived == archived else { throw GitHubRepositoryError.settingsChanged }
        return updated
    }

    func changeVisibility(_ visibility: GitHubRepositoryVisibility, from original: Details, account: String) async throws -> Details {
        let current = try await confirmedRepository(original.summary, account: account)
        if current.summary.displayVisibility == visibility { return current }
        guard !current.summary.archived, current.summary.displayVisibility == original.summary.displayVisibility else {
            throw GitHubRepositoryError.settingsChanged
        }
        if visibility == .internal, current.ownerKind != .organization {
            throw GitHubRepositoryError.requestFailed("Internal visibility requires an eligible GitHub organization.")
        }

        let updated: Details = try await request("repos/\(current.summary.fullName)", method: "PATCH", arguments: [
            "-f", "visibility=\(visibility.rawValue)"
        ])
        guard updated.summary.id == current.summary.id else { throw GitHubRepositoryError.notFound }
        guard updated.summary.displayVisibility == visibility else { throw GitHubRepositoryError.settingsChanged }
        return updated
    }

    func transferRepository(_ repository: GitHubRepositorySummary, to newOwner: String, account: String) async throws {
        guard Self.isTransferDestination(newOwner, currentOwner: repository.owner) else {
            throw GitHubRepositoryError.requestFailed("Enter a GitHub username or organization different from the current owner.")
        }
        let current = try await confirmedRepository(repository, account: account)
        guard !current.summary.archived else { throw GitHubRepositoryError.settingsChanged }
        _ = try await runRequest("repos/\(current.summary.fullName)/transfer", method: "POST", arguments: [
            "--silent", "-f", "new_owner=\(newOwner)"
        ])
    }

    static func isTransferDestination(_ login: String, currentOwner: String) -> Bool {
        login.count <= 39 && Invitee.isValidLogin(login) && login.caseInsensitiveCompare(currentOwner) != .orderedSame
    }

    func deleteRepository(_ repository: GitHubRepositorySummary, account: String) async throws {
        let current = try await confirmedRepository(repository, account: account)
        _ = try await runRequest("repos/\(current.summary.fullName)", method: "DELETE", arguments: ["--silent"])
    }

    private func confirmedRepository(_ repository: GitHubRepositorySummary, account: String) async throws -> Details {
        let current = try await detailsRequiringAdmin(for: repository)
        guard current.summary.fullName.caseInsensitiveCompare(repository.fullName) == .orderedSame else {
            throw GitHubRepositoryError.settingsChanged
        }
        let activeAccount = try await accountLogin()
        guard activeAccount.caseInsensitiveCompare(account) == .orderedSame else {
            throw GitHubRepositoryError.accountChanged
        }
        return current
    }

    private func editableDetails(for repository: GitHubRepositorySummary) async throws -> Details {
        let current = try await detailsRequiringAdmin(for: repository)
        guard !current.summary.archived else { throw GitHubRepositoryError.settingsChanged }
        return current
    }

    private func detailsRequiringAdmin(for repository: GitHubRepositorySummary) async throws -> Details {
        let current = try await details(for: repository)
        guard current.summary.id == repository.id else { throw GitHubRepositoryError.notFound }
        guard current.canAdminister else {
            throw GitHubRepositoryError.requestFailed("These settings require repository administrator access.")
        }
        return current
    }

    func readme(for repository: GitHubRepositorySummary) async throws -> Readme? {
        struct File: Decodable {
            let content: String
            let encoding: String
            let name: String
            let webURL: URL
            let downloadURL: URL?

            enum CodingKeys: String, CodingKey {
                case content, encoding, name
                case webURL = "html_url"
                case downloadURL = "download_url"
            }
        }

        do {
            let file: File = try await get("repos/\(repository.fullName)/readme", arguments: ["-H", "Accept: application/vnd.github.object+json"])
            guard file.encoding == "base64",
                  let data = Data(base64Encoded: file.content, options: .ignoreUnknownCharacters),
                  let text = String(data: data, encoding: .utf8) else {
                throw GitHubRepositoryError.requestFailed("This README format can be viewed on GitHub.")
            }
            return Readme(text: text, name: file.name, webURL: file.webURL, downloadURL: file.downloadURL)
        } catch GitHubRepositoryError.notFound {
            return nil
        }
    }

    func latestRelease(for repository: GitHubRepositorySummary) async throws -> Release? {
        do {
            return try await get("repos/\(repository.fullName)/releases/latest")
        } catch GitHubRepositoryError.notFound {
            return nil
        }
    }

    func branches(for repository: GitHubRepositorySummary) async throws -> [Branch] {
        let pages: [[Branch]] = try await get(
            "repos/\(repository.fullName)/branches?per_page=100", arguments: ["--paginate", "--slurp"]
        )
        var seen = Set<String>()
        return pages.joined().filter { seen.insert($0.name).inserted }
    }

    func branch(named name: String, in repository: GitHubRepositorySummary) async throws -> Branch? {
        guard let ref = Self.encodedBranchName(name) else { return nil }
        do {
            return try await get("repos/\(repository.fullName)/branches/\(ref)")
        } catch GitHubRepositoryError.notFound {
            return nil
        }
    }

    private static func encodedBranchName(_ name: String) -> String? {
        // Encode a ref as a single URL path segment, including any slash in its name.
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return name.addingPercentEncoding(withAllowedCharacters: unreserved)
    }

    func commits(at sha: String, in repository: GitHubRepositorySummary, page: Int) async throws -> CommitPage {
        let commits: [CommitSummary] = try await get("repos/\(repository.fullName)/commits", arguments: [
            "-f", "sha=\(sha)", "-F", "per_page=\(CommitPage.pageSize)", "-F", "page=\(page)"
        ])
        return CommitPage(commits: commits, nextPage: commits.count == CommitPage.pageSize ? page + 1 : nil)
    }

    func commitDetails(_ sha: String, in repository: GitHubRepositorySummary) async throws -> GitHubCommitDetails {
        let pages: [GitHubCommitDetails] = try await get(
            "repos/\(repository.fullName)/commits/\(sha)?per_page=100", arguments: ["--paginate", "--slurp"]
        )
        guard let first = pages.first else { throw GitHubRepositoryError.requestFailed("GitHub did not return commit details.") }
        return GitHubCommitDetails(commit: first.commit, stats: first.stats, files: pages.flatMap { $0.files ?? [] })
    }

    func directory(at sha: String, in repository: GitHubRepositorySummary) async throws -> Directory {
        try await get("repos/\(repository.fullName)/git/trees/\(sha)")
    }

    func preview(_ entry: Directory.Entry, in repository: GitHubRepositorySummary) async throws -> FilePreview {
        struct Blob: Decodable {
            let content: String
            let encoding: String
        }

        if entry.isSubmodule { return .unavailable("This is a submodule. Open it on GitHub to follow its repository link.") }
        if let size = entry.size, size > FilePreview.byteLimit {
            return .unavailable("This file exceeds the 256 KB preview limit.")
        }

        let blob: Blob = try await get("repos/\(repository.fullName)/git/blobs/\(entry.sha)")
        guard blob.encoding == "base64",
              let bytes = Data(base64Encoded: blob.content, options: .ignoreUnknownCharacters) else {
            return .unavailable("This file format can be viewed on GitHub.")
        }
        guard bytes.count <= FilePreview.byteLimit else { return .unavailable("This file exceeds the 256 KB preview limit.") }

        let encoding: String.Encoding = bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) ? .utf16 : .utf8
        guard let text = String(data: bytes, encoding: encoding),
              !text.unicodeScalars.contains(where: { $0.value < 32 && ![9, 10, 12, 13].contains($0.value) }) else {
            return .unavailable("Binary files can be opened on GitHub.")
        }
        if text.hasPrefix("version https://git-lfs.github.com/spec/v1\n"), text.contains("\noid sha256:") {
            return .unavailable("This file is stored with Git LFS. Open it on GitHub to view the file.")
        }
        return .text(text)
    }

    func prefersSSH() async -> Bool {
        guard let result = try? await cli.run(["config", "get", "git_protocol", "--host", "github.com"]), result.isSuccess else { return false }
        return result.standardOutput.trimmingCharacters(in: .whitespacesAndNewlines) == "ssh"
    }

    private func get<Value: Decodable>(_ resource: String, arguments: [String] = []) async throws -> Value {
        try Task.checkCancellation()
        let value: Value = try await request(resource, method: "GET", arguments: arguments)
        try Task.checkCancellation()
        return value
    }

    private func request<Value: Decodable>(_ resource: String, method: String, arguments: [String]) async throws -> Value {
        let result = try await runRequest(resource, method: method, arguments: arguments)
        return try decode(result)
    }

    private func runRequest(_ resource: String, method: String, arguments: [String]) async throws -> GitHubCLIResult {
        let result = try await cli.run(["api", "--hostname", "github.com", "--method", method, resource] + arguments)
        guard result.isSuccess else {
            if result.exitCode == 127 { throw GitHubRepositoryError.cliUnavailable }
            let message = result.output.split(separator: "\n").last.map(String.init) ?? ""
            if result.output.localizedStandardContains("gh auth login") || message.contains("HTTP 401") {
                throw GitHubRepositoryError.signInRequired
            }
            if message.contains("HTTP 404") { throw GitHubRepositoryError.notFound }
            if method != "GET",
               let response = try? JSONDecoder().decode(ValidationResponse.self, from: Data(result.standardOutput.utf8)),
               let issues = response.errors?.compactMap(\.message), !issues.isEmpty {
                throw GitHubRepositoryError.requestFailed(issues.joined(separator: "\n"))
            }
            throw GitHubRepositoryError.requestFailed(message)
        }
        return result
    }

    private func decode<Value: Decodable>(_ result: GitHubCLIResult) throws -> Value {
        try decode(Data(result.standardOutput.utf8))
    }

    private func decode<Value: Decodable>(_ data: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer()
            let text = try value.decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(text) { return date }
            return try Date.ISO8601FormatStyle().parse(text)
        }
        do {
            return try decoder.decode(Value.self, from: data)
        } catch {
            throw GitHubRepositoryError.requestFailed("GitHub returned repository data the app couldn’t read.")
        }
    }
}

extension GitHubRepositoryService {
    struct Cursor: Equatable, Sendable {
        fileprivate let query: String
    }

    struct Page<Item: Sendable>: Sendable {
        let items: [Item]
        let next: Cursor?
    }

    private struct HTTPResponse {
        let status: Int
        let body: Data
        let next: Cursor?

        init(output: String) throws {
            var response = output.replacingOccurrences(of: "\r\n", with: "\n")[...]
            var headers: Substring?
            while response.hasPrefix("HTTP/"), let boundary = response.range(of: "\n\n") {
                headers = response[..<boundary.lowerBound]
                response = response[boundary.upperBound...]
            }
            guard let headers, let first = headers.split(separator: "\n").first,
                  let status = first.split(separator: " ").dropFirst().first.flatMap({ Int($0) }) else {
                throw GitHubRepositoryError.requestFailed("GitHub returned an API response the app couldn’t read.")
            }
            self.status = status
            body = Data(response.utf8)
            let link = headers.split(separator: "\n").first { $0.lowercased().hasPrefix("link:") }
            let nextURL = link.flatMap { $0.firstMatch(of: /<([^>]+)>;\s*rel="next"/) }.map { String($0.1) }
            if let nextURL, let url = URLComponents(string: nextURL), url.scheme == "https", url.host == "api.github.com",
               url.user == nil, url.password == nil, let query = url.percentEncodedQuery, !query.isEmpty {
                next = Cursor(query: query)
            } else {
                next = nil
            }
        }
    }

    private func response(_ resource: String) async throws -> HTTPResponse {
        try Task.checkCancellation()
        let result = try await runRequest(resource, method: "GET", arguments: [
            "--include", "-H", "Accept: application/vnd.github+json", "-H", "X-GitHub-Api-Version: 2026-03-10"
        ])
        try Task.checkCancellation()
        return try HTTPResponse(output: result.standardOutput)
    }

    private func page<Item: Decodable & Sendable>(_ resource: String, query: String, cursor: Cursor?) async throws -> Page<Item> {
        let requestedQuery = cursor?.query ?? query
        let response = try await response("\(resource)?\(requestedQuery)")
        let items: [Item] = response.status == 204 ? [] : try decode(response.body)
        return Page(items: items, next: response.next?.query == requestedQuery ? nil : response.next)
    }

    func activity(for repository: GitHubRepositorySummary, period: GitHubRepositoryActivity.Period,
                  cursor: Cursor? = nil) async throws -> Page<GitHubRepositoryActivity> {
        try await page("repos/\(repository.fullName)/activity", query: "per_page=30&direction=desc&time_period=\(period.rawValue)", cursor: cursor)
    }

    func contributors(for repository: GitHubRepositorySummary) async throws -> GitHubRepositoryContributors {
        let result = try await response("repos/\(repository.fullName)/stats/contributors")
        if result.status == 202 { return .preparing }
        if result.status == 204 { return .ready([]) }
        let rows: [GitHubRepositoryContributor] = try decode(result.body)
        return .ready(rows.sorted {
            if $0.total != $1.total { return $0.total > $1.total }
            return ($0.author?.login ?? "").localizedStandardCompare($1.author?.login ?? "") == .orderedAscending
        })
    }

    func traffic(_ metric: GitHubRepositoryTraffic.Metric, for repository: GitHubRepositorySummary) async throws -> GitHubRepositoryTraffic {
        try await get("repos/\(repository.fullName)/traffic/\(metric.rawValue)?per=day")
    }

    func trafficReferrers(for repository: GitHubRepositorySummary) async throws -> [GitHubRepositoryReferral] {
        try await get("repos/\(repository.fullName)/traffic/popular/referrers")
    }

    func trafficPaths(for repository: GitHubRepositorySummary) async throws -> [GitHubRepositoryPopularPath] {
        try await get("repos/\(repository.fullName)/traffic/popular/paths")
    }

    func webhooks(for repository: GitHubRepositorySummary) async throws -> [GitHubRepositoryWebhook] {
        let pages: [[GitHubRepositoryWebhook]] = try await get("repos/\(repository.fullName)/hooks?per_page=100", arguments: ["--paginate", "--slurp"])
        return pages.flatMap { $0 }
    }

    func webhookDeliveries(for webhook: GitHubRepositoryWebhook, in repository: GitHubRepositorySummary,
                           filter: GitHubWebhookDelivery.Filter = .all, cursor: Cursor? = nil) async throws -> Page<GitHubWebhookDelivery> {
        let status = filter == .all ? "" : "&status=\(filter.rawValue)"
        return try await page("repos/\(repository.fullName)/hooks/\(webhook.id)/deliveries", query: "per_page=30\(status)", cursor: cursor)
    }

    func saveWebhook(_ draft: GitHubWebhookDraft, from original: GitHubRepositoryWebhook?,
                     in repository: GitHubRepositorySummary, account: String) async throws {
        let payload = try draft.request(from: original)
        let current = try await integrationRepository(repository, account: account)
        let hooks = "repos/\(current.fullName)/hooks"
        if let original {
            let endpoint = "\(hooks)/\(original.id)"
            let latest: GitHubRepositoryWebhook = try await get(endpoint)
            guard latest.configurationMatches(original) else { throw GitHubRepositoryError.settingsChanged }
            try await updateWebhook(payload, endpoint: endpoint)
        } else {
            let _: GitHubRepositoryWebhook = try await requestJSON(payload, method: "POST", resource: hooks)
        }
    }

    private func updateWebhook(_ payload: GitHubWebhookRequest, endpoint: String) async throws {
        // Use the config-specific endpoint so the hook update cannot clear an omitted signing secret.
        let metadata = GitHubWebhookRequest(name: nil, active: payload.active, events: payload.events, config: nil)
        var metadataSaved = false
        var configurationSaved = false
        do {
            if metadata.active == false {
                let _: GitHubRepositoryWebhook = try await requestJSON(metadata, method: "PATCH", resource: endpoint)
                metadataSaved = true
            }
            if let config = payload.config {
                let _: GitHubRepositoryWebhook.Config = try await requestJSON(config, method: "PATCH", resource: "\(endpoint)/config")
                configurationSaved = true
            }
            if !metadata.isEmpty && !metadataSaved {
                let _: GitHubRepositoryWebhook = try await requestJSON(metadata, method: "PATCH", resource: endpoint)
            }
        } catch {
            guard metadataSaved || configurationSaved else { throw error }
            let latest: GitHubRepositoryWebhook? = try? await get(endpoint)
            throw GitHubWebhookPartialSave(updated: latest, configurationSaved: configurationSaved, cause: error.localizedDescription)
        }
    }

    func deleteWebhook(_ webhook: GitHubRepositoryWebhook, in repository: GitHubRepositorySummary, account: String) async throws {
        let current = try await integrationRepository(repository, account: account)
        let endpoint = "repos/\(current.fullName)/hooks/\(webhook.id)"
        let latest: GitHubRepositoryWebhook = try await get(endpoint)
        guard latest.configurationMatches(webhook) else { throw GitHubRepositoryError.settingsChanged }
        _ = try await runRequest(endpoint, method: "DELETE", arguments: ["--silent"])
    }

    func deployKeys(for repository: GitHubRepositorySummary) async throws -> [GitHubRepositoryDeployKey] {
        let pages: [[GitHubRepositoryDeployKey]] = try await get("repos/\(repository.fullName)/keys?per_page=100", arguments: ["--paginate", "--slurp"])
        return pages.flatMap { $0 }
    }

    func addDeployKey(_ draft: GitHubDeployKeyDraft, to repository: GitHubRepositorySummary, account: String) async throws -> GitHubRepositoryDeployKey {
        let payload = try draft.request()
        let current = try await integrationRepository(repository, account: account)
        return try await requestJSON(payload, method: "POST", resource: "repos/\(current.fullName)/keys")
    }

    func deleteDeployKey(_ key: GitHubRepositoryDeployKey, in repository: GitHubRepositorySummary, account: String) async throws {
        let current = try await integrationRepository(repository, account: account)
        _ = try await runRequest("repos/\(current.fullName)/keys/\(key.id)", method: "DELETE", arguments: ["--silent"])
    }

    private func integrationRepository(_ repository: GitHubRepositorySummary, account: String) async throws -> GitHubRepositorySummary {
        let details = try await confirmedRepository(repository, account: account)
        guard !details.summary.archived else { throw GitHubRepositoryError.settingsChanged }
        return details.summary
    }

    func appInstallations(for details: Details) async throws -> GitHubRepositoryInstallations? {
        struct Installations: Decodable { let installations: [GitHubRepositoryInstallation] }
        struct Repositories: Decodable {
            struct Repository: Decodable { let id: Int64 }
            let repositories: [Repository]
        }
        let repository = details.summary
        let arguments = ["--paginate", "--slurp"]
        let pages: [Installations]
        do {
            if details.ownerKind == .organization {
                do { pages = try await get("orgs/\(repository.owner)/installations?per_page=100", arguments: arguments) }
                catch let error as GitHubRepositoryError where error.isRestrictedResource {
                    pages = try await get("user/installations?per_page=100", arguments: arguments)
                }
            } else {
                pages = try await get("user/installations?per_page=100", arguments: arguments)
            }
        } catch let error as GitHubRepositoryError where error.isRestrictedResource {
            return nil
        }

        var apps: [GitHubRepositoryInstallation] = []
        var incomplete = false
        var seen = Set<Int64>()
        for installation in pages.flatMap(\.installations) where seen.insert(installation.id).inserted {
            guard installation.account?.login.caseInsensitiveCompare(repository.owner) == .orderedSame else { continue }
            if installation.repositorySelection == "all" {
                apps.append(installation)
                continue
            }
            do {
                let pages: [Repositories] = try await get("user/installations/\(installation.id)/repositories?per_page=100", arguments: arguments)
                if pages.contains(where: { $0.repositories.contains { $0.id == repository.id } }) { apps.append(installation) }
            } catch let error as GitHubRepositoryError where error.isRestrictedResource {
                incomplete = true
            }
        }
        return GitHubRepositoryInstallations(installations: apps.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending },
                                             incomplete: incomplete)
    }
}

extension GitHubRepositoryService {
    struct NotificationPage: Sendable {
        let threads: [GitHubNotification]
        let nextPage: Int?
    }

    enum NotificationAction: Sendable {
        case markRead, markDone
    }

    func notifications(
        scope: GitHubNotificationScope, repository: GitHubNotification.Repository?, page: Int
    ) async throws -> NotificationPage {
        let resource: String
        if let repository {
            guard let route = repository.route else { throw GitHubRepositoryError.notFound }
            resource = "\(route)/notifications"
        } else {
            resource = "notifications"
        }

        try Task.checkCancellation()
        let result = try await runRequest(resource, method: "GET", arguments: [
            "--include", "-H", "X-GitHub-Api-Version: 2026-03-10",
            "-F", "all=\(scope != .unread)", "-F", "is_done=\(scope == .done)",
            "-F", "per_page=40", "-F", "page=\(page)"
        ])
        try Task.checkCancellation()

        let response = result.standardOutput.replacingOccurrences(of: "\r\n", with: "\n")
        guard let boundary = response.range(of: "\n\n") else {
            throw GitHubRepositoryError.requestFailed("GitHub returned a notifications response the app couldn’t read.")
        }

        let hasNext = response[..<boundary.lowerBound].split(separator: "\n").contains { header in
            header.lowercased().hasPrefix("link:") && header.contains("rel=\"next\"")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let threads = try? decoder.decode([GitHubNotification].self, from: Data(response[boundary.upperBound...].utf8)) else {
            throw GitHubRepositoryError.requestFailed("GitHub returned notifications the app couldn’t read.")
        }
        return NotificationPage(threads: threads, nextPage: hasNext ? page + 1 : nil)
    }

    func updateNotification(_ id: String, action: NotificationAction, account: String) async throws {
        guard !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }) else { throw GitHubRepositoryError.notFound }
        let activeAccount = try await accountLogin()
        guard activeAccount.caseInsensitiveCompare(account) == .orderedSame else { throw GitHubRepositoryError.accountChanged }
        let method = action == .markRead ? "PATCH" : "DELETE"
        _ = try await runRequest("notifications/threads/\(id)", method: method, arguments: [
            "--silent", "-H", "X-GitHub-Api-Version: 2026-03-10"
        ])
    }
}

nonisolated enum GitHubRepositoryError: LocalizedError {
    case cliUnavailable, signInRequired, notFound, settingsChanged, rulesetChanged, accountChanged, requestFailed(String)

    var needsSettings: Bool {
        switch self {
        case .cliUnavailable, .signInRequired: true
        case .notFound, .settingsChanged, .rulesetChanged, .accountChanged, .requestFailed: false
        }
    }

    fileprivate var isRestrictedResource: Bool {
        switch self {
        case .notFound: true
        case .requestFailed(let message): message.contains("HTTP 403")
        default: false
        }
    }

    var errorDescription: String? {
        switch self {
        case .cliUnavailable: "Install GitHub CLI to connect to GitHub."
        case .signInRequired: "Sign in to GitHub CLI in Settings, then try again."
        case .notFound: "GitHub couldn’t find this resource."
        case .accountChanged: "The active GitHub account changed. Refresh this view to continue."
        case .settingsChanged: "These settings changed on GitHub. Reload to review the latest values before saving."
        case .rulesetChanged: "This ruleset changed on GitHub. Reload it and review the latest rules before saving."
        case .requestFailed(let message): message.isEmpty ? "GitHub couldn’t complete the request." : message
        }
    }
}
