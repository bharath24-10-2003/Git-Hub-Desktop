import SwiftUI

struct GitHubRepositoryRulesView: View {
    private enum Section: String, CaseIterable {
        case rulesets = "Rulesets"
        case branchRules = "Branch Rules"
    }

    private enum Editor: Identifiable {
        case create
        case edit(Int64)

        var rulesetID: Int64? { if case .edit(let id) = self { id } else { nil } }
        var id: String { rulesetID.map(String.init) ?? "new" }
    }

    let details: GitHubRepositoryService.Details
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool

    @State private var section = Section.rulesets
    @State private var branches: RepositoryBranchSelection
    @State private var refreshID = UUID()
    @State private var editor: Editor?
    @State private var recentlySaved: GitHubRepositoryService.Ruleset?
    @State private var saveMessage: String?

    init(details: GitHubRepositoryService.Details, service: GitHubRepositoryService, isSaving: Binding<Bool>) {
        self.details = details
        self.service = service
        _isSaving = isSaving
        _branches = State(initialValue: RepositoryBranchSelection(repository: details.summary, defaultBranch: details.defaultBranch))
    }

    private var repository: GitHubRepositorySummary { details.summary }
    private var canReload: Bool { !isSaving && editor == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        sectionPicker.fixedSize()
                        Spacer(minLength: 8)
                        actions.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        sectionPicker
                        actions
                    }
                }

                if section == .branchRules {
                    RepositoryBranchButton(branches: branches, helpText: "Choose a branch to inspect")
                } else if let saveMessage {
                    Label(saveMessage, systemImage: "checkmark.circle.fill")
                        .appFont(.callout)
                        .foregroundStyle(.green)
                }
            }
            .padding(.bottom, 12)
            Divider()

            Group {
                switch section {
                case .rulesets:
                    RepositoryRulesetList(repository: repository, service: service, recentlySaved: recentlySaved,
                                          canReload: canReload, onReload: clearRulesetNotice,
                                          onEdit: details.canEditGeneralSettings ? { editor = .edit($0.id) } : nil)
                case .branchRules:
                    branchContent
                        .task { await branches.loadDefaultBranch() }
                }
            }
            .id(refreshID)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: 980, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .reloadCommand(enabled: canReload, action: reload)
        .sheet(item: $editor) { selection in
            GitHubRulesetEditorView(details: details, service: service, isSaving: $isSaving, rulesetID: selection.rulesetID) { ruleset in
                recentlySaved = ruleset
                saveMessage = selection.rulesetID == nil ? "Created \(ruleset.name)" : "Saved \(ruleset.name)"
                section = .rulesets
                refreshID = UUID()
                editor = nil
            }
        }
    }

    private var sectionPicker: some View {
        Picker("Repository Rules", selection: $section) {
            ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .workspaceTabPickerStyle()
        .labelsHidden()
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Refresh Rules", systemImage: "arrow.clockwise", action: reload)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .help("Refresh Rules")
                .disabled(!canReload)

            let showsRulesets = section == .rulesets
            Link(destination: repository.webURL.appending(path: showsRulesets ? "settings/rules" : "settings/branches")) {
                Label(showsRulesets ? "Manage Rulesets on GitHub" : "Branch Protection on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(.bordered)

            if details.canEditGeneralSettings {
                Button("New Ruleset", systemImage: "plus") { editor = .create }
                    .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
    }

    private func reload() {
        if section == .rulesets { clearRulesetNotice() }
        refreshID = UUID()
    }

    private func clearRulesetNotice() {
        recentlySaved = nil
        saveMessage = nil
    }

    @ViewBuilder
    private var branchContent: some View {
        if let branch = branches.selected {
            RepositoryBranchRules(branch: branch.name, repository: repository, service: service, canReload: canReload)
                .id(branch.name)
        } else if let error = branches.defaultBranchError {
            RepositoryRulesError(title: "Couldn’t Load the Default Branch", message: error) { refreshID = UUID() }
        } else if branches.checkedDefaultBranch {
            ContentUnavailableView("Choose a Branch", systemImage: "arrow.triangle.branch",
                                   description: Text("Select a branch to see its active rulesets."))
        } else {
            ProgressView("Loading default branch…")
        }
    }
}

private struct RepositoryRulesetList: View {
    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService
    let recentlySaved: GitHubRepositoryService.Ruleset?
    let canReload: Bool
    let onReload: () -> Void
    let onEdit: ((GitHubRepositoryService.Ruleset) -> Void)?

    @State private var result: Result<[GitHubRepositoryService.Ruleset], Error>?
    @State private var retryID = UUID()
    @State private var loading = false

    var body: some View {
        Group {
            switch result {
            case nil:
                ProgressView("Loading rulesets…")
            case .failure(let error):
                VStack(spacing: 12) {
                    if let recentlySaved {
                        RepositoryRulesetRow(ruleset: recentlySaved, repository: repository, service: service, onEdit: onEdit)
                            .padding(.top, 12)
                    }
                    RepositoryRulesError(title: "Couldn’t Load Rulesets", error: error) { retryID = UUID() }
                        .frame(maxHeight: .infinity)
                }
            case .success(let rulesets) where rulesets.isEmpty && recentlySaved == nil:
                ContentUnavailableView("No Rulesets", systemImage: "shield",
                                       description: Text("GitHub reported no visible rulesets for this repository."))
            case .success(let rulesets):
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(displayedRulesets(rulesets)) { ruleset in
                            RepositoryRulesetRow(ruleset: ruleset, repository: repository, service: service, onEdit: onEdit)
                        }
                    }
                    .padding(.vertical, 12)
                }
                .accessibilityLabel("Repository Rulesets")
                .pullToReload(enabled: canReload && !loading) {
                    guard canReload, !loading else { return }
                    onReload()
                    await load()
                }
            }
        }
        .task(id: retryID) {
            result = nil
            await load()
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let rulesets = try await service.rulesets(for: repository)
            if !Task.isCancelled { result = .success(rulesets) }
        } catch {
            if !Task.isCancelled { result = .failure(error) }
        }
    }

    private func displayedRulesets(_ rulesets: [GitHubRepositoryService.Ruleset]) -> [GitHubRepositoryService.Ruleset] {
        guard let recentlySaved, !rulesets.contains(where: { $0.id == recentlySaved.id }) else { return rulesets }
        return [recentlySaved] + rulesets
    }
}

private struct RepositoryRulesetRow: View {
    typealias Ruleset = GitHubRepositoryService.Ruleset

    let ruleset: Ruleset
    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService
    let onEdit: ((Ruleset) -> Void)?

    @State private var expanded = false
    @State private var details: Result<Ruleset, Error>?
    @State private var retryID = UUID()

    private var subtitle: String {
        let source = ruleset.isInherited(by: repository) ? "Inherited from \(ruleset.source)" : "Repository ruleset"
        return [ruleset.targetTitle, source].compactMap { $0 }.joined(separator: " · ")
    }

    private var statusColor: Color {
        switch ruleset.enforcement {
        case "active", "enabled": .green
        case "evaluate": .orange
        default: .secondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    expanded.toggle()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.caption.weight(.semibold))
                            .frame(width: 14)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ruleset.name).appFont(.headline, weight: .semibold)
                            Text(subtitle).appFont(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(ruleset.enforcementTitle)
                            .appFont(.caption, weight: .semibold)
                            .foregroundStyle(statusColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(statusColor.opacity(0.12), in: Capsule())
                    }
                    .padding(12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(expanded ? "Expanded" : "Collapsed")

                if let onEdit, !ruleset.isInherited(by: repository), ruleset.isEditableTarget {
                    Button("Edit Ruleset", systemImage: "pencil") { onEdit(ruleset) }
                        .buttonStyle(.bordered)
                        .labelStyle(.iconOnly)
                        .help("Edit Ruleset")
                        .accessibilityLabel("Edit Ruleset \(ruleset.name)")
                        .padding(.trailing, 12)
                }
            }

            if expanded {
                Divider()
                detail
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .task(id: retryID) { await load() }
            }
        }
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var detail: some View {
        switch details {
        case nil:
            ProgressView("Loading ruleset…").controlSize(.small)
        case .failure(let error):
            VStack(alignment: .leading, spacing: 8) {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                    .appFont(.callout)
                    .textSelection(.enabled)
                Button("Try Again") {
                    details = nil
                    retryID = UUID()
                }
                .buttonStyle(.bordered)
                Link("Open Ruleset on GitHub", destination: ruleset.webURL(in: repository))
            }
        case .success(let configuration):
            VStack(alignment: .leading, spacing: 12) {
                if let description = configuration.description, !description.isEmpty {
                    Text(description).appFont(.callout).textSelection(.enabled)
                }
                if let refs = configuration.conditions?.refs {
                    if !refs.include.isEmpty { patterns("Included Refs", refs.include) }
                    if !refs.exclude.isEmpty { patterns("Excluded Refs", refs.exclude) }
                }
                if let rules = configuration.rules, !rules.isEmpty {
                    RepositoryRuleList(rules: rules)
                } else {
                    Text(configuration.rules == nil ? "Rule details are unavailable." : "This ruleset has no rules.")
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                }
                Link("Open Ruleset on GitHub", destination: configuration.webURL(in: repository))
            }
        }
    }

    private func patterns(_ title: String, _ refs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(.caption, weight: .semibold).foregroundStyle(.secondary)
            Text(refs.joined(separator: ", ")).appFont(.callout, design: .monospaced).textSelection(.enabled)
        }
    }

    private func load() async {
        guard details == nil else { return }
        do {
            let configuration = try await service.ruleset(ruleset.id, in: repository)
            if !Task.isCancelled { details = .success(configuration) }
        } catch {
            if !Task.isCancelled { details = .failure(error) }
        }
    }
}

private struct RepositoryBranchRules: View {
    private typealias Rule = GitHubRepositoryService.Rule

    let branch: String
    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService
    let canReload: Bool

    @State private var result: Result<[Rule], Error>?
    @State private var retryID = UUID()
    @State private var loading = false

    var body: some View {
        Group {
            switch result {
            case nil:
                ProgressView("Loading branch rules…")
            case .failure(let error):
                RepositoryRulesError(title: "Couldn’t Load Branch Rules", error: error) { retryID = UUID() }
            case .success(let rules) where rules.isEmpty:
                ContentUnavailableView("No Active Rules", systemImage: "shield",
                                       description: Text("GitHub returned no active ruleset rules for \(branch)."))
            case .success(let rules):
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Rules enforced by active rulesets on \(branch)")
                            .appFont(.callout)
                            .foregroundStyle(.secondary)
                        let grouped = Dictionary(grouping: rules, by: \.origin)
                        let origins = grouped.keys.sorted {
                            if $0.title == $1.title { return ($0.rulesetID ?? 0) < ($1.rulesetID ?? 0) }
                            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
                        }
                        ForEach(origins, id: \.self) { origin in
                            GroupBox {
                                RepositoryRuleList(rules: grouped[origin, default: []])
                                    .padding(8)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(origin.title).appFont(.headline, weight: .semibold)
                                    if let id = origin.rulesetID {
                                        Link("Ruleset #\(id)", destination: repository.webURL.appending(path: "rules/\(id)"))
                                            .appFont(.callout)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }
                .pullToReload(enabled: canReload && !loading) {
                    guard canReload, !loading else { return }
                    await load()
                }
            }
        }
        .task(id: retryID) {
            result = nil
            await load()
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let rules = try await service.activeRules(for: branch, in: repository)
            if !Task.isCancelled { result = .success(rules) }
        } catch {
            if !Task.isCancelled { result = .failure(error) }
        }
    }
}

private struct RepositoryRuleList: View {
    let rules: [GitHubRepositoryService.Rule]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rules.indices, id: \.self) { index in
                let rule = rules[index]
                if index > 0 { Divider() }
                VStack(alignment: .leading, spacing: 5) {
                    Label(rule.title, systemImage: "checkmark.shield")
                        .appFont(.callout, weight: .semibold)
                    if let parameters = rule.parameters {
                        ForEach(parameters.keys.sorted(), id: \.self) { key in
                            if let value = parameters[key] {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(GitHubRepositoryService.Rule.displayIdentifier(key))
                                        .appFont(.caption, weight: .medium)
                                        .foregroundStyle(.secondary)
                                    Text(value.displayValue)
                                        .appFont(.callout)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        .padding(.leading, 22)
                    }
                }
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct RepositoryRulesError: View {
    let title: String
    let message: String
    let needsSettings: Bool
    let retry: () -> Void

    init(title: String, message: String, retry: @escaping () -> Void) {
        self.title = title
        self.message = message
        self.needsSettings = false
        self.retry = retry
    }

    init(title: String, error: Error, retry: @escaping () -> Void) {
        self.title = title
        self.message = error.localizedDescription
        self.needsSettings = (error as? GitHubRepositoryError)?.needsSettings == true
        self.retry = retry
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message).textSelection(.enabled)
        } actions: {
            Button("Try Again", action: retry)
            if needsSettings { SettingsLink { Text("Open App Settings") } }
        }
    }
}
