import Foundation

nonisolated struct GitHubRulesetDraft: Sendable {
    typealias Parameter = GitHubRepositoryService.Parameter
    enum Target: String, CaseIterable, Encodable, Sendable {
        case branch, tag

        var title: String { self == .branch ? "Branches" : "Tags" }
        var refPrefix: String { self == .branch ? "refs/heads/" : "refs/tags/" }
    }

    enum Enforcement: String, CaseIterable, Encodable, Sendable {
        case disabled, active, evaluate

        var title: String { self == .evaluate ? "Evaluate Only" : rawValue.capitalized }
    }

    enum Scope: String, CaseIterable, Sendable {
        case defaultBranch = "Default Branch"
        case all = "All"
        case patterns = "Matching Patterns"
    }

    enum Rule: String, CaseIterable, Encodable, Sendable {
        case deletion
        case forcePushes = "non_fast_forward"
        case linearHistory = "required_linear_history"
        case signedCommits = "required_signatures"
        case pullRequest = "pull_request"
        case statusChecks = "required_status_checks"

        var title: String { GitHubRepositoryService.Rule.title(for: rawValue) }

        func supports(_ target: Target) -> Bool {
            switch self {
            case .deletion, .forcePushes, .linearHistory: true
            case .signedCommits, .pullRequest, .statusChecks: target == .branch
            }
        }
    }

    var name = ""
    var target = Target.branch
    var enforcement = Enforcement.disabled
    var scope = Scope.defaultBranch
    var inclusionPatterns = ""
    var exclusionPatterns = ""
    var rules: Set<Rule> = [.deletion, .forcePushes]
    var requiredApprovals = 1
    var requireCodeOwnerReview = false
    var dismissStaleReviews = false
    var requireConversationResolution = false
    var checkNames = ""
    var requireUpToDate = false

    init() {}

    init(ruleset: GitHubRepositoryService.Ruleset) {
        name = ruleset.name
        target = ruleset.target == "tag" ? .tag : .branch
        enforcement = Enforcement(rawValue: ruleset.enforcement) ?? (ruleset.enforcement == "enabled" ? .active : .disabled)
        if ruleset.conditions?.refs?.include == ["~DEFAULT_BRANCH"], target == .branch {
            scope = .defaultBranch
        } else if ruleset.conditions?.refs?.include == ["~ALL"] {
            scope = .all
        } else {
            scope = .patterns
            inclusionPatterns = ruleset.conditions?.refs?.include.joined(separator: "\n") ?? ""
        }
        exclusionPatterns = ruleset.conditions?.refs?.exclude.joined(separator: "\n") ?? ""
        let savedRules = ruleset.rules ?? []
        rules = Set(savedRules.compactMap { Rule(rawValue: $0.type) })
        let reviews = savedRules.first { $0.type == Rule.pullRequest.rawValue }?.parameters
        requiredApprovals = reviews?["required_approving_review_count"]?.intValue ?? 1
        requireCodeOwnerReview = reviews?["require_code_owner_review"]?.boolValue ?? false
        dismissStaleReviews = reviews?["dismiss_stale_reviews_on_push"]?.boolValue ?? false
        requireConversationResolution = reviews?["required_review_thread_resolution"]?.boolValue ?? false
        let checks = savedRules.first { $0.type == Rule.statusChecks.rawValue }?.parameters
        checkNames = Self.unique(checks?["required_status_checks"]?.values?.compactMap(Self.checkContext) ?? []).joined(separator: "\n")
        requireUpToDate = checks?["strict_required_status_checks_policy"]?.boolValue ?? false
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var availableRules: [Rule] { Rule.allCases.filter { $0.supports(target) } }

    func request() throws -> GitHubRulesetCreation {
        try validateName()
        let include = try includedRefs()
        let exclude = try refPatterns(exclusionPatterns)
        let selected = availableRules.filter(rules.contains)
        guard !selected.isEmpty else { throw GitHubRepositoryError.requestFailed("Select at least one rule.") }
        let configuration = try selected.map { rule -> GitHubRulesetCreation.Rule in
            try validateRule(rule)
            return .init(type: rule, parameters: parameters(for: rule))
        }
        return GitHubRulesetCreation(name: trimmedName, target: target, enforcement: enforcement,
                                     conditions: .init(refName: .init(include: include, exclude: exclude)), rules: configuration)
    }

    func updateRequest(from original: GitHubRepositoryService.Ruleset) throws -> [String: Parameter] {
        try validateName()
        let baseline = Self(ruleset: original)
        guard original.isEditableTarget, target == baseline.target else { throw GitHubRepositoryError.settingsChanged }
        var update: [String: Parameter] = [:]
        if trimmedName != baseline.trimmedName { update["name"] = .text(trimmedName) }
        if enforcement != baseline.enforcement { update["enforcement"] = .text(enforcement.rawValue) }

        var conditions = original.conditions?.fields ?? [:]
        var refs = conditions["ref_name"]?.fields ?? [:]
        let originalRefs = refs
        if scope != baseline.scope || (scope == .patterns && inclusionPatterns != baseline.inclusionPatterns) {
            refs["include"] = .list(try includedRefs().map(Parameter.text))
        }
        if exclusionPatterns != baseline.exclusionPatterns {
            refs["exclude"] = .list(try refPatterns(exclusionPatterns).map(Parameter.text))
        }
        if refs != originalRefs {
            if refs["include"] == nil { refs["include"] = .list([]) }
            if refs["exclude"] == nil { refs["exclude"] = .list([]) }
            conditions["ref_name"] = .object(refs)
            update["conditions"] = .object(conditions)
        }
        if let rules = try updatedRules(from: original.rules, baseline: baseline) { update["rules"] = .list(rules) }
        return update
    }

    private func updatedRules(from existing: [GitHubRepositoryService.Rule]?, baseline: Self) throws -> [Parameter]? {
        guard let existing else {
            if rules != baseline.rules { throw GitHubRepositoryError.settingsChanged }
            return nil
        }

        var result: [Parameter] = []
        for saved in existing {
            guard let kind = Rule(rawValue: saved.type), kind.supports(target) else {
                result.append(saved.requestValue(parameters: saved.parameters))
                continue
            }
            guard rules.contains(kind) else { continue }
            let previous = baseline.parameters(for: kind) ?? [:]
            let changes = (parameters(for: kind) ?? [:]).filter { previous[$0.key] != $0.value }
            var fields = saved.parameters
            if !changes.isEmpty {
                try validateRule(kind)
                var merged = fields ?? [:]
                for (key, value) in changes {
                    if key == "required_status_checks", let checks = value.values {
                        let originals = merged[key]?.values ?? []
                        let knownChecks = checks.flatMap { check in
                            let matching = originals.filter { Self.checkContext($0) == Self.checkContext(check) }
                            return matching.isEmpty ? [check] : matching
                        }
                        merged[key] = .list(knownChecks + originals.filter { Self.checkContext($0) == nil })
                    } else {
                        merged[key] = value
                    }
                }
                fields = merged
            }
            result.append(saved.requestValue(parameters: fields))
        }
        for kind in availableRules where rules.contains(kind) && !baseline.rules.contains(kind) {
            try validateRule(kind)
            var value: [String: Parameter] = ["type": .text(kind.rawValue)]
            if let parameters = parameters(for: kind) { value["parameters"] = .object(parameters) }
            result.append(.object(value))
        }
        return result == existing.map({ $0.requestValue(parameters: $0.parameters) }) ? nil : result
    }

    private func validateName() throws {
        guard !trimmedName.isEmpty else { throw GitHubRepositoryError.requestFailed("Enter a ruleset name.") }
    }

    private func includedRefs() throws -> [String] {
        switch scope {
        case .defaultBranch:
            guard target == .branch else { throw GitHubRepositoryError.requestFailed("Choose which tags to include.") }
            return ["~DEFAULT_BRANCH"]
        case .all: return ["~ALL"]
        case .patterns:
            let include = try refPatterns(inclusionPatterns)
            guard !include.isEmpty else { throw GitHubRepositoryError.requestFailed("Enter at least one included pattern.") }
            return include
        }
    }

    private func validateRule(_ rule: Rule) throws {
        if rule == .pullRequest, !(0...10).contains(requiredApprovals) {
            throw GitHubRepositoryError.requestFailed("Choose between 0 and 10 approvals.")
        }
        if rule == .statusChecks, Self.lines(checkNames).isEmpty {
            throw GitHubRepositoryError.requestFailed("Enter at least one required status check.")
        }
    }

    private func parameters(for rule: Rule) -> [String: Parameter]? {
        switch rule {
        case .pullRequest:
            ["required_approving_review_count": .integer(Int64(requiredApprovals)),
             "require_code_owner_review": .flag(requireCodeOwnerReview),
             "dismiss_stale_reviews_on_push": .flag(dismissStaleReviews),
             "required_review_thread_resolution": .flag(requireConversationResolution),
             "require_last_push_approval": .flag(false)]
        case .statusChecks:
            ["required_status_checks": .list(Self.lines(checkNames).map { .object(["context": .text($0)]) }),
             "strict_required_status_checks_policy": .flag(requireUpToDate)]
        default: nil
        }
    }

    private static func checkContext(_ value: Parameter) -> String? {
        value.fields?["context"]?.stringValue
    }

    private func refPatterns(_ input: String) throws -> [String] {
        let patterns = try Self.lines(input).map { pattern in
            if pattern == "~ALL" || (target == .branch && pattern == "~DEFAULT_BRANCH") { return pattern }
            let qualified = pattern.hasPrefix("refs/")
            let name = qualified && pattern.hasPrefix(target.refPrefix) ? String(pattern.dropFirst(target.refPrefix.count)) : pattern
            guard (!qualified || pattern.hasPrefix(target.refPrefix)), !name.isEmpty,
                  name.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
                  !name.contains("\\") else {
                let ref = target == .branch ? "branch" : "tag"
                throw GitHubRepositoryError.requestFailed("Use \(ref) patterns without spaces or backslashes. Check “\(pattern)”.")
            }
            return target.refPrefix + name
        }
        return Self.unique(patterns)
    }

    private static func lines(_ value: String) -> [String] {
        let lines = value.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return unique(lines.filter { !$0.isEmpty })
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}

nonisolated struct GitHubRulesetCreation: Encodable, Sendable {
    struct Conditions: Encodable, Sendable {
        struct Refs: Encodable, Sendable {
            let include: [String]
            let exclude: [String]
        }

        let refName: Refs
    }

    struct Rule: Encodable, Sendable {
        let type: GitHubRulesetDraft.Rule
        let parameters: [String: GitHubRepositoryService.Parameter]?
    }

    let name: String
    let target: GitHubRulesetDraft.Target
    let enforcement: GitHubRulesetDraft.Enforcement
    let conditions: Conditions
    let rules: [Rule]
}
