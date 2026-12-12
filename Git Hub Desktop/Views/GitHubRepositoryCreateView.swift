import SwiftUI

struct GitHubRepositoryCreateView: View {
    let service: GitHubRepositoryService
    @Binding var isCreating: Bool
    let onCancel: () -> Void
    let onCreated: (GitHubRepositorySummary, String) -> Void

    @State private var name = ""
    @State private var description = ""
    @State private var makePrivate = true
    @State private var addReadme = false
    @State private var account: String?
    @State private var organization: String?
    @State private var organizations: [String] = []
    @State private var loadingOwners = true
    @State private var ownerAttempt = UUID()
    @State private var accountError: GitHubRepositoryError?
    @State private var organizationsError: GitHubRepositoryError?
    @State private var createError: GitHubRepositoryError?

    private var repositoryName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var nameError: String? {
        let name = repositoryName
        guard !name.isEmpty else { return nil }
        if name.count > 100 { return "Use 100 characters or fewer." }
        if name == "." || name == ".." { return "Enter a repository name other than . or .." }
        if name.range(of: #"[^A-Za-z0-9._-]"#, options: .regularExpression) != nil {
            return "Use letters A–Z, numbers, periods, hyphens, or underscores."
        }
        return nil
    }

    private var canCreate: Bool {
        account != nil && !loadingOwners && !repositoryName.isEmpty && nameError == nil && !isCreating
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("New Repository")
                .appFont(.largeTitle, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: 980, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let createError {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Couldn’t Create Repository", systemImage: "exclamationmark.triangle.fill")
                                .appFont(.headline, weight: .semibold)
                            Text(createError.localizedDescription).textSelection(.enabled)
                            if createError.needsSettings { SettingsLink { Text("Open Settings") } }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.10), in: .rect(cornerRadius: 10))
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            details.frame(minWidth: 390, idealWidth: 525, maxWidth: .infinity)
                            options.frame(width: 300)
                        }
                        VStack(alignment: .leading, spacing: 16) {
                            details
                            options
                        }
                    }
                    .disabled(isCreating)

                    actions
                }
                .frame(maxWidth: 980)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .task(id: ownerAttempt) { await loadOwners() }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            if isCreating {
                ProgressView().controlSize(.small).accessibilityLabel("Creating repository")
            }
            Button("Cancel", role: .cancel, action: onCancel)
                .keyboardShortcut(.cancelAction)
                .disabled(isCreating)
            Button("Create Repository") { Task { await create() } }
                .buttonStyle(.borderedProminent)
                .disabled(!canCreate)
        }
        .controlSize(.large)
    }

    private var details: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Owner").appFont(.callout, weight: .semibold)
                    ownerPicker
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Repository Name").appFont(.callout, weight: .semibold)
                    CustomTextField(url: $name, imageName: "folder", placeholder: "my-project", autofocus: true)
                        .accessibilityLabel("Repository Name")
                    if let nameError {
                        Text(nameError).appFont(.caption).foregroundStyle(.red)
                    } else if let owner = organization ?? account, !repositoryName.isEmpty {
                        Text("\(owner)/\(repositoryName)")
                            .appFont(.caption, design: .monospaced)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Description (Optional)").appFont(.callout, weight: .semibold)
                    CustomTextField(url: $description, imageName: "text.alignleft", placeholder: "A short description")
                        .accessibilityLabel("Description")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } label: {
            Label("Repository Details", systemImage: "folder").appFont(.headline)
        }
    }

    private var options: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Visibility").appFont(.callout, weight: .semibold)
                    Picker("Visibility", selection: $makePrivate) {
                        Label("Private", systemImage: "lock").tag(true)
                        Label("Public", systemImage: "globe").tag(false)
                    }
                    .workspaceTabPickerStyle()
                    .labelsHidden()
                    Text(makePrivate ? "Only people with access can see this repository." : "Anyone can see this repository.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 5) {
                    Toggle("Add a README", isOn: $addReadme)
                        .toggleStyle(.switch)
                        .appFont(.callout, weight: .semibold)
                    Text("Create the first commit with a README file.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        } label: {
            Label("Settings", systemImage: "slider.horizontal.3").appFont(.headline)
        }
    }

    @ViewBuilder
    private var ownerPicker: some View {
        if let account {
            Menu {
                ownerOption(account, organization: nil)
                ForEach(organizations, id: \.self) { organization in
                    ownerOption(organization, organization: organization)
                }
                Divider()
                Button("Reload Owners", systemImage: "arrow.clockwise", action: reloadOwners)
                    .disabled(loadingOwners)
            } label: {
                Label(organization ?? account, systemImage: organization == nil ? "person.crop.circle" : "building.2")
                    .appFont(.callout)
            }
            .menuStyle(.button)
            .buttonStyle(.glass)
            .controlSize(.large)
            .accessibilityLabel("Owner")
            .accessibilityValue(organization ?? account)

            if loadingOwners {
                ProgressView("Loading organizations…").controlSize(.small)
            } else if let organizationsError {
                ownerError("Couldn’t load organizations.", error: organizationsError)
            }
        } else if let accountError {
            ownerError("Couldn’t load the GitHub account.", error: accountError)
        } else {
            ProgressView("Loading GitHub owner…").controlSize(.small)
        }
    }

    private func ownerOption(_ title: String, organization option: String?) -> some View {
        Button {
            organization = option
        } label: {
            if organization == option {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private func ownerError(_ title: String, error: GitHubRepositoryError) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).appFont(.callout, weight: .semibold)
            Text(error.localizedDescription).appFont(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Reload Owners", action: reloadOwners)
                if error.needsSettings { SettingsLink { Text("Open Settings") } }
            }
        }
    }

    private func reloadOwners() {
        loadingOwners = true
        ownerAttempt = UUID()
        createError = nil
    }

    private func loadOwners() async {
        loadingOwners = true
        accountError = nil
        organizationsError = nil
        defer { if !Task.isCancelled { loadingOwners = false } }

        let previousAccount = account
        let previousOrganization = organization
        account = nil
        organization = nil
        organizations = []

        async let availableOrganizations = service.organizations()
        do {
            account = try await service.accountLogin()
        } catch {
            guard !Task.isCancelled else { return }
            accountError = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
            return
        }

        do {
            organizations = try await availableOrganizations
            if account == previousAccount, let previousOrganization, organizations.contains(previousOrganization) {
                organization = previousOrganization
            }
        } catch {
            guard !Task.isCancelled else { return }
            organizationsError = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
        }
    }

    private func create() async {
        guard canCreate, let account else { return }
        isCreating = true
        createError = nil
        defer { isCreating = false }
        do {
            let repository = try await service.create(
                account: account, organization: organization, name: repositoryName,
                description: description.trimmingCharacters(in: .whitespacesAndNewlines),
                isPrivate: makePrivate, addReadme: addReadme
            )
            onCreated(repository, account)
        } catch {
            createError = error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription)
        }
    }
}
