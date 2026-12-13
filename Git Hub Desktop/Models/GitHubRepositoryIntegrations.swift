import Foundation

nonisolated struct GitHubRepositoryWebhook: Decodable, Identifiable, Sendable {
    struct Config: Decodable, Equatable, Sendable {
        let url: String?
        let contentType: String?
        let insecureSSL: String?

        private enum CodingKeys: String, CodingKey {
            case url
            case contentType = "content_type"
            case insecureSSL = "insecure_ssl"
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            url = try container.decodeIfPresent(String.self, forKey: .url)
            contentType = try container.decodeIfPresent(String.self, forKey: .contentType)
            if let string = try? container.decode(String.self, forKey: .insecureSSL) { insecureSSL = string }
            else { insecureSSL = (try? container.decode(Int.self, forKey: .insecureSSL)).map(String.init) }
        }
    }

    let id: Int64
    let active: Bool
    let events: [String]
    let config: Config
    private let updatedAt: String?

    var destination: String {
        guard let address = config.url, let url = URL(string: address), let host = url.host else { return "Webhook \(id)" }
        return host + url.path
    }

    func configurationMatches(_ other: Self) -> Bool {
        id == other.id && active == other.active && Set(events) == Set(other.events) && config == other.config && updatedAt == other.updatedAt
    }

    private enum CodingKeys: String, CodingKey {
        case id, active, events, config
        case updatedAt = "updated_at"
    }
}

nonisolated struct GitHubWebhookDelivery: Decodable, Identifiable, Sendable {
    enum Filter: String, CaseIterable, Sendable {
        case all, success, failure

        var title: String {
            switch self {
            case .all: "All Deliveries"
            case .success: "Successful"
            case .failure: "Failed"
            }
        }
    }

    let id: Int64
    let guid: String
    let event: String
    let action: String?
    let status: String
    let statusCode: Int?
    let deliveredAt: Date
    let duration: Double?
    let redelivery: Bool

    var isSuccessful: Bool { statusCode.map { (200..<400).contains($0) } == true }

    private enum CodingKeys: String, CodingKey {
        case id, guid, event, action, status, duration, redelivery
        case statusCode = "status_code"
        case deliveredAt = "delivered_at"
    }
}

nonisolated struct GitHubWebhookPartialSave: LocalizedError {
    let updated: GitHubRepositoryWebhook?
    let configurationSaved: Bool
    let cause: String

    var errorDescription: String? {
        let progress = configurationSaved ? "The endpoint settings were saved." : "The event and activation settings were saved."
        return "\(progress) \(cause)"
    }
}

nonisolated struct GitHubWebhookDraft: Sendable {
    enum ContentType: String, CaseIterable, Sendable { case json, form }

    static let commonEvents = ["push", "pull_request", "issues", "issue_comment", "release", "create", "delete",
                               "check_run", "workflow_run", "deployment", "deployment_status", "repository"]

    var url: String
    var contentType: ContentType
    var active: Bool
    var allEvents: Bool
    var events: Set<String>
    var secret = ""

    init(webhook: GitHubRepositoryWebhook? = nil) {
        url = webhook?.config.url ?? ""
        contentType = webhook?.config.contentType.flatMap(ContentType.init(rawValue:)) ?? .json
        active = webhook?.active ?? true
        allEvents = webhook?.events.contains("*") == true
        events = Set(webhook?.events.filter { $0 != "*" } ?? ["push"])
    }

    func request(from original: GitHubRepositoryWebhook?) throws -> GitHubWebhookRequest {
        let address = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let changesAddress = address != original?.config.url
        if changesAddress {
            guard let value = URLComponents(string: address), value.scheme?.lowercased() == "https",
                  let host = value.host, !host.isEmpty, value.user == nil, value.password == nil, value.fragment == nil,
                  address.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
                throw GitHubRepositoryError.requestFailed("Enter an HTTPS payload URL without credentials or a fragment.")
            }
        }
        let requestedEvents = allEvents ? ["*"] : events.sorted()
        let changesEvents = Set(requestedEvents) != Set(original?.events ?? []) || original == nil
        if changesEvents, requestedEvents.isEmpty { throw GitHubRepositoryError.requestFailed("Select at least one event.") }

        let changesType = contentType != original.map { Self(webhook: $0).contentType }
        let config = GitHubWebhookRequest.Config(url: changesAddress ? address : nil,
                                                 contentType: changesType ? contentType.rawValue : nil,
                                                 secret: secret.isEmpty ? nil : secret,
                                                 insecureSSL: changesAddress ? "0" : nil)
        return GitHubWebhookRequest(name: original == nil ? "web" : nil,
                                    active: active != original?.active ? active : nil,
                                    events: changesEvents ? requestedEvents : nil,
                                    config: config.isEmpty ? nil : config)
    }
}

nonisolated struct GitHubWebhookRequest: Encodable, Sendable {
    struct Config: Encodable, Sendable {
        let url: String?
        let contentType: String?
        let secret: String?
        let insecureSSL: String?

        var isEmpty: Bool { url == nil && contentType == nil && secret == nil && insecureSSL == nil }

        private enum CodingKeys: String, CodingKey {
            case url, secret
            case contentType = "content_type"
            case insecureSSL = "insecure_ssl"
        }
    }

    let name: String?
    let active: Bool?
    let events: [String]?
    let config: Config?

    var isEmpty: Bool { name == nil && active == nil && events == nil && config == nil }
}

nonisolated struct GitHubRepositoryDeployKey: Decodable, Identifiable, Sendable {
    let id: Int64
    let title: String
    let readOnly: Bool
    let enabled: Bool?
    let createdAt: Date?
    let lastUsed: Date?

    private enum CodingKeys: String, CodingKey {
        case id, title, enabled
        case readOnly = "read_only"
        case createdAt = "created_at"
        case lastUsed = "last_used"
    }
}

nonisolated struct GitHubDeployKeyDraft: Sendable {
    var title = ""
    var publicKey = ""
    var allowWrite = false

    func request() throws -> GitHubDeployKeyRequest {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { throw GitHubRepositoryError.requestFailed("Enter a title for the deploy key.") }
        let key = publicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields = key.split(whereSeparator: \.isWhitespace)
        let supported = ["ssh-ed25519", "ssh-rsa", "ecdsa-sha2-nistp256", "ecdsa-sha2-nistp384", "ecdsa-sha2-nistp521",
                         "sk-ssh-ed25519@openssh.com", "sk-ecdsa-sha2-nistp256@openssh.com"]
        guard !key.contains(where: \.isNewline), fields.count >= 2, supported.contains(String(fields[0])),
              let data = Data(base64Encoded: String(fields[1])), data.count > 4 else {
            throw GitHubRepositoryError.requestFailed("Paste a one-line OpenSSH public key.")
        }
        let length = data.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        guard length > 0, length < data.count - 4, Data(fields[0].utf8) == data.dropFirst(4).prefix(length) else {
            throw GitHubRepositoryError.requestFailed("The public key’s contents don’t match its key type.")
        }
        return GitHubDeployKeyRequest(title: trimmedTitle, key: key, readOnly: !allowWrite)
    }
}

nonisolated struct GitHubDeployKeyRequest: Encodable, Sendable {
    let title: String
    let key: String
    let readOnly: Bool
}

nonisolated struct GitHubRepositoryInstallation: Decodable, Identifiable, Sendable {
    let id: Int64
    let account: GitHubRepositoryActor?
    let appSlug: String?
    let repositorySelection: String?
    let permissions: [String: String]?
    let suspendedAt: Date?
    private let htmlURL: URL?

    var title: String { appSlug ?? "App installation \(id)" }
    var managementURL: URL? {
        guard let htmlURL, htmlURL.scheme == "https", htmlURL.host?.lowercased() == "github.com",
              htmlURL.user == nil, htmlURL.password == nil else { return nil }
        return htmlURL
    }

    private enum CodingKeys: String, CodingKey {
        case id, account, permissions
        case appSlug = "app_slug"
        case repositorySelection = "repository_selection"
        case suspendedAt = "suspended_at"
        case htmlURL = "html_url"
    }
}

nonisolated struct GitHubRepositoryInstallations: Sendable {
    let installations: [GitHubRepositoryInstallation]
    let incomplete: Bool
}
