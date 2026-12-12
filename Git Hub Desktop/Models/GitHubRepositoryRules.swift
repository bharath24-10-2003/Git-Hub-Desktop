import Foundation

extension GitHubRepositoryService {
    nonisolated struct Ruleset: Decodable, Identifiable, Sendable {
        private struct Links: Decodable {
            struct WebLink: Decodable { let href: URL }
            let html: WebLink?
        }

        struct Conditions: Decodable, Equatable, Sendable {
            struct Refs: Sendable {
                let include: [String]
                let exclude: [String]
            }

            let fields: [String: Parameter]

            var refs: Refs? {
                guard let refs = fields["ref_name"]?.fields else { return nil }
                return Refs(include: refs["include"]?.values?.compactMap(\.stringValue) ?? [],
                            exclude: refs["exclude"]?.values?.compactMap(\.stringValue) ?? [])
            }

            init(from decoder: any Decoder) throws {
                fields = try decoder.singleValueContainer().decode([String: Parameter].self)
            }
        }

        let id: Int64
        let name: String
        let description: String?
        let target: String?
        let sourceType: String?
        let source: String
        let enforcement: String
        let conditions: Conditions?
        let rules: [Rule]?
        private let bypassActors: [Parameter]?
        private let updatedAt: String?
        private let links: Links?

        func isInherited(by repository: GitHubRepositorySummary) -> Bool {
            sourceType.map { $0 != "Repository" } == true || source.caseInsensitiveCompare(repository.fullName) != .orderedSame
        }

        var isEditableTarget: Bool { target == nil || target == "branch" || target == "tag" }

        func configurationMatches(_ other: Self) -> Bool {
            id == other.id && name == other.name && target == other.target && enforcement == other.enforcement &&
                conditions == other.conditions && rules == other.rules && bypassActors == other.bypassActors && updatedAt == other.updatedAt
        }

        func webURL(in repository: GitHubRepositorySummary) -> URL {
            if let url = links?.html?.href, url.scheme == "https", url.host == "github.com" { return url }
            return repository.webURL.appending(path: "rules/\(id)")
        }

        var targetTitle: String? {
            switch target {
            case "branch": "Branches"
            case "tag": "Tags"
            case "push": "Pushes"
            default: target.map(Rule.displayIdentifier)
            }
        }

        var enforcementTitle: String {
            switch enforcement {
            case "active", "enabled": "Active"
            case "evaluate": "Evaluate only"
            default: Rule.displayIdentifier(enforcement)
            }
        }

        private enum CodingKeys: String, CodingKey {
            case id, name, description, target, source, enforcement, conditions, rules
            case sourceType = "source_type"
            case bypassActors = "bypass_actors"
            case updatedAt = "updated_at"
            case links = "_links"
        }
    }

    nonisolated struct Rule: Decodable, Equatable, Sendable {
        struct Origin: Hashable, Sendable {
            let type: String?
            let source: String?
            let rulesetID: Int64?

            var title: String {
                if let source, let type { return "\(type) · \(source)" }
                return source ?? type ?? "Active Rules"
            }
        }

        let type: String
        let parameters: [String: Parameter]?
        private let rulesetSourceType: String?
        private let rulesetSource: String?
        private let rulesetID: Int64?

        var origin: Origin { Origin(type: rulesetSourceType, source: rulesetSource, rulesetID: rulesetID) }

        var title: String { Self.title(for: type) }

        func requestValue(parameters: [String: Parameter]?) -> Parameter {
            var value: [String: Parameter] = ["type": .text(type)]
            if let parameters { value["parameters"] = .object(parameters) }
            return .object(value)
        }

        static func title(for type: String) -> String {
            switch type {
            case "creation": "Restrict creation"
            case "update": "Restrict updates"
            case "deletion": "Restrict deletion"
            case "non_fast_forward": "Block force pushes"
            case "required_linear_history": "Require linear history"
            case "required_signatures": "Require signed commits"
            case "required_deployments": "Require deployments to succeed"
            case "pull_request": "Require a pull request before merging"
            case "required_status_checks": "Require status checks to pass"
            case "merge_queue": "Require a merge queue"
            case "workflows": "Require workflows to pass"
            case "code_scanning": "Require code scanning results"
            case "file_path_restriction": "Restrict file paths"
            case "file_extension_restriction": "Restrict file extensions"
            default: Self.displayIdentifier(type)
            }
        }

        static func displayIdentifier(_ value: String) -> String {
            switch value {
            case "required_approving_review_count": "Required approvals"
            case "require_code_owner_review": "Require Code Owner review"
            case "strict_required_status_checks_policy": "Require branch to be up to date"
            case "context": "Check"
            default: value.replacingOccurrences(of: "_", with: " ").capitalized
            }
        }

        private enum CodingKeys: String, CodingKey {
            case type, parameters
            case rulesetSourceType = "ruleset_source_type"
            case rulesetSource = "ruleset_source"
            case rulesetID = "ruleset_id"
        }
    }

    nonisolated indirect enum Parameter: Codable, Equatable, Sendable {
        case text(String), flag(Bool), integer(Int64), decimal(Double), null
        case list([Self]), object([String: Self])

        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            if value.decodeNil() { self = .null }
            else if let text = try? value.decode(String.self) { self = .text(text) }
            else if let flag = try? value.decode(Bool.self) { self = .flag(flag) }
            else if let count = try? value.decode(Int64.self) { self = .integer(count) }
            else if let number = try? value.decode(Double.self) { self = .decimal(number) }
            else if let list = try? value.decode([Self].self) { self = .list(list) }
            else { self = .object(try value.decode([String: Self].self)) }
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let value): try container.encode(value)
            case .flag(let value): try container.encode(value)
            case .integer(let value): try container.encode(value)
            case .decimal(let value): try container.encode(value)
            case .null: try container.encodeNil()
            case .list(let values): try container.encode(values)
            case .object(let values): try container.encode(values)
            }
        }

        var stringValue: String? { if case .text(let value) = self { value } else { nil } }
        var boolValue: Bool? { if case .flag(let value) = self { value } else { nil } }
        var intValue: Int? { if case .integer(let value) = self { Int(exactly: value) } else { nil } }
        var values: [Self]? { if case .list(let values) = self { values } else { nil } }
        var fields: [String: Self]? { if case .object(let fields) = self { fields } else { nil } }

        var displayValue: String {
            switch self {
            case .text(let value): value.isEmpty ? "None" : value
            case .flag(let value): value ? "Yes" : "No"
            case .integer(let value): String(value)
            case .decimal(let value): String(value)
            case .null: "None"
            case .list(let list): list.isEmpty ? "None" : list.map(\.displayValue).joined(separator: ", ")
            case .object(let fields): fields.isEmpty ? "None" : fields.sorted(by: { $0.key < $1.key })
                .map { "\(Rule.displayIdentifier($0.key)) · \($0.value.displayValue)" }.joined(separator: ", ")
            }
        }
    }
}
