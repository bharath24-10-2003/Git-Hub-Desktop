import SwiftUI

struct GitHubRulesetEditorView: View {
    let details: GitHubRepositoryService.Details
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool
    let rulesetID: Int64?
    let onSaved: (GitHubRepositoryService.Ruleset) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft = GitHubRulesetDraft()
    @State private var original: GitHubRepositoryService.Ruleset?
    @State private var account: String?
    @State private var accountAttempt = UUID()
    @State private var error: GitHubRepositoryError?

    private var repository: GitHubRepositorySummary { details.summary }
    private var isEditing: Bool { rulesetID != nil }

    private var validation: Result<Bool, Error> {
        Result {
            if let original { return try !draft.updateRequest(from: original).isEmpty }
            guard !isEditing else { return false }
            _ = try draft.request()
            return true
        }
    }

    private var canSave: Bool {
        if case .rulesetChanged = error { return false }
        return !isSaving && account != nil && (try? validation.get()) == true
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(isEditing ? "Edit Ruleset" : "New Ruleset")
                    .appFont(.title2, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                Text(repository.fullName)
                    .appFont(.callout, design: .monospaced)
                    .textSelection(.enabled)
                if let account {
                    Text("Signed in as @\(account)").appFont(.caption).foregroundStyle(.secondary)
                } else if error == nil && !isEditing {
                    ProgressView("Checking GitHub account…").controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)

            Divider()

            if isEditing && original == nil {
                Group {
                    if error == nil { ProgressView("Loading ruleset…") }
                    else { Spacer(minLength: 0) }
                }
                .frame(minHeight: 50)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        identitySection
                        targetingSection
                        if !isEditing || original?.rules != nil { rulesSection }
                    }
                    .padding(20)
                    .disabled(isSaving)
                }
                .frame(idealHeight: 475)
            }

            Divider()
            footer
        }
        .frame(width: 600)
        .buttonBorderShape(.capsule)
        .interactiveDismissDisabled(isSaving)
        .onChange(of: draft.target) {
            if draft.target == .tag && draft.scope == .defaultBranch { draft.scope = .patterns }
        }
        .task(id: accountAttempt) { await load() }
    }

    private var identitySection: some View {
        section("Details", symbol: "shield") {
            CustomTextField(url: $draft.name, imageName: "textformat", placeholder: "Ruleset name", autofocus: true)
                .accessibilityLabel("Ruleset Name")

            Picker("Enforcement", selection: $draft.enforcement) {
                ForEach(GitHubRulesetDraft.Enforcement.allCases, id: \.self) { value in
                    Text(value.title).tag(value)
                }
            }
            .workspaceTabPickerStyle()
            Text(enforcementDescription)
                .appFont(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var enforcementDescription: String {
        switch draft.enforcement {
        case .disabled: "Save the ruleset with enforcement turned off."
        case .active: "GitHub starts enforcing the selected rules immediately."
        case .evaluate: "GitHub logs rule violations without blocking changes. Requires GitHub Enterprise."
        }
    }

    private var targetingSection: some View {
        section("Target", symbol: "scope") {
            if isEditing {
                Text(draft.target.title).appFont(.callout, weight: .semibold)
            } else {
                Picker("Ref Type", selection: $draft.target) {
                    ForEach(GitHubRulesetDraft.Target.allCases, id: \.self) { value in
                        Text(value.title).tag(value)
                    }
                }
                .workspaceTabPickerStyle()
            }

            Picker("Applies To", selection: $draft.scope) {
                if draft.target == .branch { Text("Default Branch").tag(GitHubRulesetDraft.Scope.defaultBranch) }
                Text("All \(draft.target.title)").tag(GitHubRulesetDraft.Scope.all)
                Text("Matching Patterns").tag(GitHubRulesetDraft.Scope.patterns)
            }
            .workspaceTabPickerStyle()

            if draft.scope == .patterns {
                lineField("Included Patterns", example: draft.target == .branch ? "release/*" : "v*", text: $draft.inclusionPatterns)
            } else if draft.scope == .defaultBranch, let name = details.defaultBranch {
                Text("Current default branch is \(name).")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            lineField("Excluded Patterns (Optional)", example: draft.target == .branch ? "automation/*" : "preview-*",
                      text: $draft.exclusionPatterns)
        }
    }

    private var rulesSection: some View {
        section("Rules", symbol: "checklist") {
            ForEach(draft.availableRules, id: \.self) { rule in
                Toggle(rule.title, isOn: selection(for: rule))
                    .appFont(.callout)
                if draft.rules.contains(rule) {
                    ruleOptions(rule)
                }
            }
        }
    }

    private func selection(for rule: GitHubRulesetDraft.Rule) -> Binding<Bool> {
        Binding(get: { draft.rules.contains(rule) }, set: { enabled in
            if enabled { draft.rules.insert(rule) } else { draft.rules.remove(rule) }
        })
    }

    @ViewBuilder
    private func ruleOptions(_ rule: GitHubRulesetDraft.Rule) -> some View {
        switch rule {
        case .pullRequest:
            VStack(alignment: .leading, spacing: 8) {
                Stepper("Approvals required · \(draft.requiredApprovals)", value: $draft.requiredApprovals, in: 0...10)
                Toggle("Require Code Owner review", isOn: $draft.requireCodeOwnerReview)
                Toggle("Dismiss stale reviews after a push", isOn: $draft.dismissStaleReviews)
                Toggle("Require resolved conversations", isOn: $draft.requireConversationResolution)
            }
            .padding(.leading, 22)
        case .statusChecks:
            VStack(alignment: .leading, spacing: 8) {
                lineField("Status Check Names", example: "Build macOS", text: $draft.checkNames)
                Toggle("Require the branch to be up to date", isOn: $draft.requireUpToDate)
            }
            .padding(.leading, 22)
        default:
            EmptyView()
        }
    }

    private func section<Content: View>(_ title: String, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
        } label: {
            Label(title, systemImage: symbol).appFont(.headline, weight: .semibold)
        }
    }

    private func lineField(_ title: String, example: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(.callout, weight: .semibold)
            TextField(example, text: text, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)
                .appFont(.callout, design: .monospaced)
                .accessibilityLabel(title)
            Text("Enter one per line.").appFont(.caption).foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error {
                Label(failureMessage(error), systemImage: "exclamationmark.triangle")
                    .appFont(.callout).foregroundStyle(.red).textSelection(.enabled)
                if isEditing && (original == nil || isRulesetConflict) {
                    Button("Reload Ruleset") {
                        original = nil
                        accountAttempt = UUID()
                    }
                } else if account == nil {
                    Button("Check GitHub Account Again") { accountAttempt = UUID() }
                }
                if error.needsSettings { SettingsLink { Text("Open App Settings") } }
            } else if !draft.trimmedName.isEmpty, case .failure(let issue) = validation {
                Text(issue.localizedDescription).appFont(.callout).foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                Spacer()
                if isSaving { ProgressView().controlSize(.small).accessibilityLabel("Saving ruleset") }
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isSaving)
                Button(isEditing ? "Save Changes" : "Create Ruleset") { Task { await save() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
            }
        }
        .padding(16)
    }

    private func failureMessage(_ error: GitHubRepositoryError) -> String {
        switch error {
        case .accountChanged: "The active GitHub account changed. Check the account again before saving."
        case .settingsChanged: "The repository changed on GitHub. Reopen Repository Settings to check its current settings."
        default: error.localizedDescription
        }
    }

    private var isRulesetConflict: Bool {
        if case .rulesetChanged = error { return true }
        return false
    }

    private func load() async {
        error = nil
        do {
            let login = try await service.accountLogin()
            if let rulesetID, original == nil {
                let loaded = try await service.editableRuleset(rulesetID, in: repository)
                guard !Task.isCancelled else { return }
                let loadedDraft = GitHubRulesetDraft(ruleset: loaded)
                draft = loadedDraft
                original = loaded
            }
            if !Task.isCancelled { account = login }
        } catch {
            if !Task.isCancelled { self.error = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription) }
        }
    }

    private func save() async {
        guard let account, canSave else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            let ruleset: GitHubRepositoryService.Ruleset
            if let original {
                ruleset = try await service.updateRuleset(draft, from: original, in: repository, account: account)
            } else {
                ruleset = try await service.createRuleset(draft, in: repository, account: account)
            }
            onSaved(ruleset)
        } catch {
            self.error = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
            if case .accountChanged = self.error {
                self.account = nil
                if isEditing { original = nil }
            }
        }
    }
}
