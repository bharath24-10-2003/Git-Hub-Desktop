import SwiftUI

enum GitHubRepositoryIntegrationAction: Identifiable {
    case addWebhook
    case editWebhook(GitHubRepositoryWebhook)
    case deleteWebhook(GitHubRepositoryWebhook)
    case addKey
    case deleteKey(GitHubRepositoryDeployKey)

    var id: String {
        switch self {
        case .addWebhook: "add-webhook"
        case .editWebhook(let hook): "edit-webhook-\(hook.id)"
        case .deleteWebhook(let hook): "delete-webhook-\(hook.id)"
        case .addKey: "add-key"
        case .deleteKey(let key): "delete-key-\(key.id)"
        }
    }

    var title: String {
        switch self {
        case .addWebhook: "Add Webhook"
        case .editWebhook: "Edit Webhook"
        case .deleteWebhook: "Delete Webhook"
        case .addKey: "Add Deploy Key"
        case .deleteKey: "Remove Deploy Key"
        }
    }

    var webhook: GitHubRepositoryWebhook? {
        switch self {
        case .editWebhook(let hook), .deleteWebhook(let hook): hook
        default: nil
        }
    }

    var deletes: Bool {
        switch self {
        case .deleteWebhook, .deleteKey: true
        default: false
        }
    }
}

struct GitHubRepositoryIntegrationEditor: View {
    let action: GitHubRepositoryIntegrationAction
    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool
    let onSaved: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var webhook: GitHubWebhookDraft
    @State private var webhookBaseline: GitHubRepositoryWebhook?
    @State private var key = GitHubDeployKeyDraft()
    @State private var account: String?
    @State private var accountRequest = UUID()
    @State private var error: GitHubRepositoryError?
    @State private var requiresRefresh = false

    init(action: GitHubRepositoryIntegrationAction, repository: GitHubRepositorySummary, service: GitHubRepositoryService,
         isSaving: Binding<Bool>, onSaved: @escaping (String) -> Void) {
        self.action = action
        self.repository = repository
        self.service = service
        _isSaving = isSaving
        self.onSaved = onSaved
        _webhook = State(initialValue: GitHubWebhookDraft(webhook: action.webhook))
        _webhookBaseline = State(initialValue: action.webhook)
    }

    private var validation: Result<Bool, Error> {
        Result {
            switch action {
            case .addWebhook, .editWebhook: return try !webhook.request(from: webhookBaseline).isEmpty
            case .addKey:
                _ = try key.request()
                return true
            case .deleteWebhook, .deleteKey: return true
            }
        }
    }

    private var canSave: Bool {
        if case .settingsChanged = error { return false }
        return !isSaving && !requiresRefresh && account != nil && (try? validation.get()) == true
    }

    private var submitTitle: String {
        if case .editWebhook = action { return "Save Changes" }
        return action.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(action.title).appFont(.title2, weight: .semibold).accessibilityAddTraits(.isHeader)
                Text(repository.fullName).appFont(.callout, design: .monospaced).foregroundStyle(.secondary)
                if let account {
                    Text("Signed in as @\(account)").appFont(.caption).foregroundStyle(.secondary)
                } else if error == nil {
                    ProgressView("Checking GitHub account…").controlSize(.small)
                }
            }
            .padding(20)

            Divider()
            if action.deletes {
                content.padding(20)
            } else {
                ScrollView { content.padding(20).disabled(isSaving) }
                    .frame(idealHeight: formHeight)
            }
            Divider()
            footer
        }
        .frame(width: 560)
        .buttonBorderShape(.capsule)
        .interactiveDismissDisabled(isSaving)
        .task(id: accountRequest) { await loadAccount() }
    }

    private var formHeight: CGFloat {
        if case .addKey = action { return 245 }
        return 430
    }

    @ViewBuilder
    private var content: some View {
        switch action {
        case .addWebhook, .editWebhook: webhookForm
        case .addKey: keyForm
        case .deleteWebhook(let hook):
            deletion(title: hook.destination, message: "GitHub will stop sending events to this endpoint and remove its delivery history.")
        case .deleteKey(let key):
            deletion(title: key.title, message: "Deployments that use this key will lose SSH access to this repository.")
        }
    }

    private var webhookForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox("Endpoint") {
                VStack(alignment: .leading, spacing: 10) {
                    CustomTextField(url: $webhook.url, imageName: "link", placeholder: "https://example.com/webhook", autofocus: action.webhook == nil)
                        .accessibilityLabel("Payload URL")

                    Picker("Content Type", selection: $webhook.contentType) {
                        Text("JSON").tag(GitHubWebhookDraft.ContentType.json)
                        Text("Form encoded").tag(GitHubWebhookDraft.ContentType.form)
                    }
                    .workspaceTabPickerStyle()

                    SecureField(action.webhook == nil ? "Optional signing secret" : "New signing secret", text: $webhook.secret)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Signing Secret")
                    if action.webhook != nil {
                        Text("Leave the field empty to keep the current secret.").appFont(.caption).foregroundStyle(.secondary)
                    }
                    Toggle("Active", isOn: $webhook.active)
                    Text("GitHub sends subscribed events to the payload URL while this webhook is active.")
                        .appFont(.caption).foregroundStyle(.secondary)
                }
                .padding(8)
            }

            GroupBox("Events") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Send all events", isOn: $webhook.allEvents)
                    let additional = Set(action.webhook?.events ?? []).subtracting(GitHubWebhookDraft.commonEvents).subtracting(["*"])
                    let available = GitHubWebhookDraft.commonEvents + additional.sorted()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(available, id: \.self) { event in
                            Toggle(event.replacingOccurrences(of: "_", with: " ").capitalized, isOn: eventSelection(event))
                        }
                    }
                    .disabled(webhook.allEvents)
                }
                .toggleStyle(.checkbox)
                .padding(8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func eventSelection(_ event: String) -> Binding<Bool> {
        Binding(get: { webhook.events.contains(event) }, set: { enabled in
            if enabled { webhook.events.insert(event) } else { webhook.events.remove(event) }
        })
    }

    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            CustomTextField(url: $key.title, imageName: "key", placeholder: "Deploy key title", autofocus: true)
                .accessibilityLabel("Deploy Key Title")

            Text("SSH Public Key").appFont(.callout, weight: .semibold)
            TextEditor(text: $key.publicKey)
                .appFont(.callout, design: .monospaced)
                .accessibilityLabel("SSH Public Key")
                .frame(minHeight: 90)
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.35)).allowsHitTesting(false) }

            Toggle("Allow write access", isOn: $key.allowWrite)
            Text(key.allowWrite ? "This key can read and push to this repository." : "This key will have read-only access.")
                .appFont(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func deletion(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).appFont(.headline, weight: .semibold).textSelection(.enabled)
            Text(message).appFont(.callout).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let error {
                Label(errorMessage(error), systemImage: "exclamationmark.triangle")
                    .appFont(.callout).foregroundStyle(.red).textSelection(.enabled)
                if account == nil { Button("Check GitHub Account Again") { accountRequest = UUID() } }
                if error.needsSettings { SettingsLink { Text("Open App Settings") } }
            } else if case .failure(let issue) = validation, !webhook.url.isEmpty || !key.title.isEmpty || !key.publicKey.isEmpty {
                Text(issue.localizedDescription).appFont(.callout).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                Spacer()
                if isSaving { ProgressView().controlSize(.small).accessibilityLabel("Contacting GitHub") }
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).disabled(isSaving)
                Button(submitTitle, role: action.deletes ? .destructive : nil) { Task { await save() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
            }
        }
        .padding(16)
    }

    private func errorMessage(_ error: GitHubRepositoryError) -> String {
        switch error {
        case .accountChanged: "The active GitHub account changed. Check the account again before continuing."
        case .settingsChanged: "The repository or integration changed on GitHub. Close this dialog and refresh before trying again."
        default: error.localizedDescription
        }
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

    private func save() async {
        guard let account, canSave else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            let message: String
            switch action {
            case .addWebhook, .editWebhook:
                try await service.saveWebhook(webhook, from: webhookBaseline, in: repository, account: account)
                message = action.webhook == nil ? "Webhook added." : "Webhook updated."
            case .deleteWebhook(let hook):
                try await service.deleteWebhook(hook, in: repository, account: account)
                message = "Webhook deleted."
            case .addKey:
                _ = try await service.addDeployKey(key, to: repository, account: account)
                message = "Deploy key added."
            case .deleteKey(let key):
                try await service.deleteDeployKey(key, in: repository, account: account)
                message = "Deploy key removed."
            }
            onSaved(message)
        } catch let partial as GitHubWebhookPartialSave {
            if let updated = partial.updated { webhookBaseline = updated }
            if partial.configurationSaved { webhook.secret = "" }
            if partial.updated == nil {
                requiresRefresh = true
                error = .requestFailed("\(partial.localizedDescription) Close this dialog and refresh before trying again.")
            } else {
                error = .requestFailed(partial.localizedDescription)
            }
        } catch {
            self.error = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
            if case .accountChanged = self.error { self.account = nil }
        }
    }
}
