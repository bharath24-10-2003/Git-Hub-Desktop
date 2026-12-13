import Foundation

extension GitHubRepositoryService {
    nonisolated enum CollaboratorRole: String, CaseIterable, Sendable {
        case read, triage, write, maintain, admin

        var title: String { rawValue.capitalized }

        var apiPermission: String {
            switch self {
            case .read: "pull"
            case .write: "push"
            default: rawValue
            }
        }

        static func displayName(_ value: String) -> String {
            if let role = allCases.first(where: { $0.rawValue == value || $0.apiPermission == value }) {
                return role.title
            }
            return value
        }
    }

    nonisolated struct Collaborator: Decodable, Identifiable, Sendable {
        let id: Int64
        let login: String
        let profileURL: URL?
        private let roleName: String?
        private let permissions: [String: Bool]?

        var roleTitle: String? {
            if let roleName, !roleName.isEmpty { return CollaboratorRole.displayName(roleName) }
            return CollaboratorRole.allCases.reversed().first { permissions?[$0.apiPermission] == true }?.title
        }

        func canManage(in repository: GitHubRepositorySummary) -> Bool {
            Invitee.isValidLogin(login) && login.caseInsensitiveCompare(repository.owner) != .orderedSame
        }

        private enum CodingKeys: String, CodingKey {
            case id, login, permissions
            case profileURL = "html_url"
            case roleName = "role_name"
        }
    }

    nonisolated struct Invitation: Decodable, Identifiable, Sendable {
        struct Recipient: Decodable, Sendable {
            let id: Int64
            let login: String
        }

        let id: Int64
        let invitee: Recipient?
        let email: String?
        let permissions: String?
        let createdAt: Date?
        let expired: Bool?

        var recipientName: String { invitee.map { "@\($0.login)" } ?? email ?? "Invitation #\(id)" }
        var roleTitle: String? { permissions.map(CollaboratorRole.displayName) }

        private enum CodingKeys: String, CodingKey {
            case id, invitee, email, permissions, expired
            case createdAt = "created_at"
        }
    }

    nonisolated struct Invitee: Decodable, Identifiable, Sendable {
        let id: Int64
        let login: String
        let name: String?
        let type: String?

        static func isValidLogin(_ login: String) -> Bool {
            login.range(of: #"\A[A-Za-z0-9][A-Za-z0-9_-]*\z"#, options: .regularExpression) != nil
        }
    }
}
