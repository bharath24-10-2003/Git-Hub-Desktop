import SwiftUI

enum RepositoryManagementOutcome {
    case transferRequested(GitHubRepositorySummary, newOwner: String)
    case deleted(GitHubRepositorySummary)
}

struct GitHubRepositoryDangerZone: View {
    let details: GitHubRepositoryService.Details
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool
    let onUpdate: (GitHubRepositoryService.Details) -> Void
    let onComplete: (RepositoryManagementOutcome) -> Void

    @State private var action: RepositoryDangerAction?
    @State private var notice: String?

    private var repository: GitHubRepositorySummary { details.summary }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Danger Zone", systemImage: "exclamationmark.triangle")
                .appFont(.title3, weight: .semibold)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                row("Change Repository Visibility", "Currently \(repository.displayVisibility.rawValue).") {
                    button(.visibility).disabled(repository.archived)
                }
                Divider()
                row("Disable Branch Protection Rules", "Manage the repository-wide switch in GitHub’s Danger Zone where available.") {
                    Link(destination: repository.dangerZoneURL) {
                        Label("Open on GitHub", systemImage: "arrow.up.right")
                    }
                    .buttonStyle(.bordered)
                }
                Divider()
                row("Transfer Ownership", "Move the repository to another GitHub user or organization.") {
                    button(.transfer).disabled(repository.archived)
                }
                Divider()
                row(repository.archived ? "Restore Repository" : "Archive Repository",
                    repository.archived ? "This repository is read-only on GitHub." : "Make this repository read-only on GitHub.") {
                    button(repository.archived ? .restore : .archive)
                }
                Divider()
                row("Delete Repository", "Delete the repository on GitHub, including its issues and pull requests.") {
                    button(.delete)
                }
            }
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.red.opacity(0.38)) }

            if let notice {
                Label(notice, systemImage: "checkmark.circle.fill")
                    .appFont(.callout)
                    .foregroundStyle(.green)
            }
        }
        .disabled(isSaving)
        .sheet(item: $action) { action in
            RepositoryDangerConfirmation(action: action, details: details, service: service, isSaving: $isSaving) { result in
                self.action = nil
                switch result {
                case .updated(let updated, let message):
                    notice = message
                    onUpdate(updated)
                case .finished(let outcome):
                    onComplete(outcome)
                }
            }
        }
    }

    private func row<Control: View>(_ title: String, _ caption: String, @ViewBuilder control: () -> Control) -> some View {
        let label = VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(.headline, weight: .semibold)
            Text(caption).appFont(.callout).foregroundStyle(.secondary)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                label.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                control().fixedSize()
            }
            VStack(alignment: .leading, spacing: 10) {
                label
                control()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ option: RepositoryDangerAction) -> some View {
        Button(option.buttonTitle, role: option == .restore ? nil : .destructive) {
            notice = nil
            action = option
        }
        .buttonStyle(.bordered)
    }
}

private enum RepositoryDangerAction: String, Identifiable {
    case visibility, transfer, archive, restore, delete

    var id: Self { self }

    var buttonTitle: String {
        switch self {
        case .visibility: "Change Visibility"
        case .transfer: "Transfer Ownership"
        case .archive: "Archive Repository"
        case .restore: "Restore Repository"
        case .delete: "Delete Repository"
        }
    }

    var requiresRepositoryName: Bool {
        self == .visibility || self == .transfer || self == .delete
    }
}

private struct RepositoryDangerConfirmation: View {
    enum Outcome {
        case updated(GitHubRepositoryService.Details, message: String?)
        case finished(RepositoryManagementOutcome)
    }

    let action: RepositoryDangerAction
    let details: GitHubRepositoryService.Details
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool
    let onComplete: (Outcome) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var visibility: GitHubRepositoryVisibility
    @State private var ownerInput = ""
    @State private var confirmation = ""
    @State private var account: String?
    @State private var accountAttempt = UUID()
    @State private var error: GitHubRepositoryError?

    init(action: RepositoryDangerAction, details: GitHubRepositoryService.Details, service: GitHubRepositoryService,
         isSaving: Binding<Bool>, onComplete: @escaping (Outcome) -> Void) {
        self.action = action
        self.details = details
        self.service = service
        _isSaving = isSaving
        self.onComplete = onComplete
        _visibility = State(initialValue: details.summary.displayVisibility)
    }

    private var repository: GitHubRepositorySummary { details.summary }

    private var newOwner: String {
        let name = ownerInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.hasPrefix("@") ? String(name.dropFirst()) : name
    }

    private var snapshotChanged: Bool {
        if case .settingsChanged = error { return true }
        return false
    }

    private var canSubmit: Bool {
        guard !isSaving, account != nil, !snapshotChanged else { return false }
        guard !action.requiresRepositoryName || confirmation == repository.fullName else { return false }
        switch action {
        case .visibility: return visibility != repository.displayVisibility
        case .transfer: return GitHubRepositoryService.isTransferDestination(newOwner, currentOwner: repository.owner)
        case .archive, .restore, .delete: return true
        }
    }

    private var submitTitle: String {
        if action == .visibility, visibility != repository.displayVisibility { return "Make \(visibility.title)" }
        if action == .transfer { return "Request Transfer" }
        return action.buttonTitle
    }

    private var consequence: String {
        switch action {
        case .visibility:
            switch visibility {
            case .public: "Anyone can view the repository and its history when it’s public."
            case .private: "Access to a private repository is limited to authorized users. GitHub may detach existing public forks."
            case .internal: "Internal repositories are visible to members of the owning enterprise. Organization policy determines availability."
            }
        case .transfer: "The destination may need to accept the transfer before ownership changes."
        case .archive: "GitHub will make the code, issues, and pull requests read-only. You can restore the repository here."
        case .restore: "People with write access will be able to make changes again."
        case .delete: "This removes the repository, issues, and pull requests from GitHub. Your local checkout stays on this Mac."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(action.buttonTitle)
                    .appFont(.title2, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                Text(repository.fullName)
                    .appFont(.callout, design: .monospaced)
                    .textSelection(.enabled)
                if let account {
                    Text("Signed in as @\(account)").appFont(.caption).foregroundStyle(.secondary)
                } else if error == nil {
                    ProgressView("Checking GitHub account…").controlSize(.small)
                }
            }

            if action == .visibility {
                Picker("New Visibility", selection: $visibility) {
                    ForEach(GitHubRepositoryVisibility.allCases.filter {
                        $0 != .internal || details.ownerKind == .organization || repository.displayVisibility == .internal
                    }, id: \.self) { value in
                        Text(value.title).tag(value)
                    }
                }
                .workspaceTabPickerStyle()
                .disabled(isSaving)
            }
            if action == .transfer {
                CustomTextField(url: $ownerInput, imageName: "person.crop.circle", placeholder: "New owner’s username or organization")
                    .accessibilityLabel("New Owner")
                    .disabled(isSaving)
                if !newOwner.isEmpty, !GitHubRepositoryService.isTransferDestination(newOwner, currentOwner: repository.owner) {
                    Text("Enter a valid GitHub username or organization different from the current owner.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text(consequence).appFont(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            if action.requiresRepositoryName {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Type \(repository.fullName) to confirm.").appFont(.callout)
                    CustomTextField(url: $confirmation, imageName: "checkmark.shield", placeholder: "Repository name")
                        .accessibilityLabel("Confirm Repository Name")
                        .disabled(isSaving)
                }
            }

            if let error { errorMessage(error) }

            HStack(spacing: 8) {
                Spacer()
                if isSaving { ProgressView().controlSize(.small).accessibilityLabel("Contacting GitHub") }
                Button("Cancel", role: .cancel) { dismiss() }.disabled(isSaving)
                Button(submitTitle, role: action == .restore ? nil : .destructive) { Task { await submit() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSubmit)
            }
        }
        .padding(24)
        .frame(width: 490)
        .buttonBorderShape(.capsule)
        .interactiveDismissDisabled(isSaving)
        .task(id: accountAttempt) { await loadAccount() }
    }

    private func errorMessage(_ error: GitHubRepositoryError) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(errorText(error), systemImage: "exclamationmark.triangle")
                .appFont(.callout)
                .foregroundStyle(.red)
                .textSelection(.enabled)

            if snapshotChanged {
                Button("Reload Repository") { Task { await reloadRepository() } }.disabled(isSaving)
            } else if account == nil {
                Button("Check GitHub Account Again") { accountAttempt = UUID() }
            }
            if error.needsSettings { SettingsLink { Text("Open App Settings") } }
            Link("Open Danger Zone on GitHub", destination: repository.dangerZoneURL)
        }
    }

    private func errorText(_ error: GitHubRepositoryError) -> String {
        if case .accountChanged = error { return "The active GitHub account changed. Check the account again before continuing." }
        if action == .delete, case .requestFailed(let message) = error, message.contains("delete_repo") {
            return "GitHub requires the delete_repo scope for this credential to delete repositories."
        }
        return error.localizedDescription
    }

    private func loadAccount() async {
        error = nil
        do {
            let login = try await service.accountLogin()
            if !Task.isCancelled { account = login }
        } catch {
            if !Task.isCancelled { self.error = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription) }
        }
    }

    private func reloadRepository() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let updated = try await service.details(for: repository)
            guard updated.summary.id == repository.id else { throw GitHubRepositoryError.notFound }
            onComplete(.updated(updated, message: nil))
        } catch {
            self.error = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
        }
    }

    private func submit() async {
        guard canSubmit, let account else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            let outcome: Outcome
            switch action {
            case .visibility:
                let target = visibility
                let updated = try await service.changeVisibility(target, from: details, account: account)
                outcome = .updated(updated, message: "Repository is now \(target.rawValue).")
            case .transfer:
                let owner = newOwner
                try await service.transferRepository(repository, to: owner, account: account)
                outcome = .finished(.transferRequested(repository, newOwner: owner))
            case .archive, .restore:
                let archived = action == .archive
                let updated = try await service.setArchived(archived, for: repository, account: account)
                outcome = .updated(updated, message: archived ? "Repository archived." : "Repository restored.")
            case .delete:
                try await service.deleteRepository(repository, account: account)
                outcome = .finished(.deleted(repository))
            }
            onComplete(outcome)
        } catch {
            self.error = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
            if case .accountChanged = self.error {
                self.account = nil
                confirmation = ""
            }
        }
    }
}

private extension GitHubRepositorySummary {
    var dangerZoneURL: URL {
        let settings = webURL.appending(path: "settings")
        var components = URLComponents(url: settings, resolvingAgainstBaseURL: false)
        components?.fragment = "danger-zone"
        return components?.url ?? settings
    }
}
