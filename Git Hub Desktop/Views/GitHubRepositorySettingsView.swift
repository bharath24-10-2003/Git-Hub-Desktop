import SwiftUI

struct GitHubRepositorySettingsView: View {
    private typealias Details = GitHubRepositoryService.Details

    private enum SettingsTab: String, CaseIterable {
        case general = "General"
        case access = "Access"
    }

    private enum Section { case about, topics, defaultBranch, archive }
    private enum Feedback { case saved, failed(GitHubRepositoryError) }

    let service: GitHubRepositoryService
    @Binding var isSaving: Bool
    let onUpdate: (GitHubRepositoryService.Details) -> Void
    private let details: Details

    @State private var tab = SettingsTab.general
    @State private var aboutBaseline: Details
    @State private var topicsBaseline: Details
    @State private var branchBaseline: Details
    @State private var branches: RepositoryBranchSelection
    @State private var description: String
    @State private var website: String
    @State private var topics: String
    @State private var workingSection: Section?
    @State private var feedback: [Section: Feedback] = [:]
    @State private var showsArchiveConfirmation = false

    init(
        details: GitHubRepositoryService.Details, service: GitHubRepositoryService,
        isSaving: Binding<Bool>, onUpdate: @escaping (GitHubRepositoryService.Details) -> Void
    ) {
        self.details = details
        self.service = service
        _isSaving = isSaving
        self.onUpdate = onUpdate
        _aboutBaseline = State(initialValue: details)
        _topicsBaseline = State(initialValue: details)
        _branchBaseline = State(initialValue: details)
        _branches = State(initialValue: RepositoryBranchSelection(repository: details.summary, defaultBranch: details.defaultBranch))
        _description = State(initialValue: details.summary.summary ?? "")
        _website = State(initialValue: details.homepage ?? "")
        _topics = State(initialValue: (details.summary.topics ?? []).joined(separator: ", "))
    }

    private var editedDescription: String? {
        let value = description.trimmingCharacters(in: .whitespacesAndNewlines)
        let original = (aboutBaseline.summary.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value == original ? nil : value
    }

    private var editedWebsite: String? {
        let value = website.trimmingCharacters(in: .whitespacesAndNewlines)
        let original = (aboutBaseline.homepage ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value == original ? nil : value
    }

    private var websiteIsValid: Bool {
        guard let value = editedWebsite, !value.isEmpty else { return true }
        guard let url = URLComponents(string: value), let scheme = url.scheme?.lowercased(),
              let host = url.host, !host.isEmpty else { return false }
        return (scheme == "https" || scheme == "http") && value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
    }

    private var topicNames: [String] {
        var seen = Set<String>()
        return topics.split(whereSeparator: { $0 == "," || $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private var topicError: String? {
        if topicNames.count > 20 { return "GitHub allows up to 20 topics." }
        if topicNames.contains(where: {
            $0.count > 50 || $0.range(of: #"[^a-z0-9-]"#, options: .regularExpression) != nil
        }) {
            return "Use letters, numbers, or hyphens, with up to 50 characters per topic."
        }
        return nil
    }

    private var aboutIsEdited: Bool { editedDescription != nil || editedWebsite != nil }
    private var topicsAreEdited: Bool { Set(topicNames) != Set(topicsBaseline.summary.topics ?? []) }

    private var proposedDefaultBranch: String? {
        guard let selected = branches.selected?.name, selected != branchBaseline.defaultBranch else { return nil }
        return selected
    }

    private var hasTooFewBranches: Bool {
        if case .success(let options) = branches.options { return options.count < 2 }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Repository Settings")
                    .appFont(.largeTitle, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text(details.summary.fullName)
                    .appFont(.callout, design: .monospaced)
                    .foregroundStyle(.secondary)
                if details.canAdminister {
                    Picker("Settings Section", selection: $tab) {
                        ForEach(SettingsTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .workspaceTabPickerStyle()
                    .labelsHidden()
                    .padding(.top, 8)
                    .disabled(isSaving)
                }
            }
            .frame(maxWidth: 980, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)

            Divider()

            if details.canAdminister {
                switch tab {
                case .general: generalSettings
                case .access: GitHubRepositoryAccessView(details: details, service: service, isSaving: $isSaving)
                }
            } else {
                ContentUnavailableView(
                    "Repository Settings Unavailable", systemImage: "lock",
                    description: Text("These settings require repository administrator access.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .onChange(of: description) { clearSaved(.about) }
        .onChange(of: website) { clearSaved(.about) }
        .onChange(of: topics) { clearSaved(.topics) }
        .onChange(of: branches.selected?.name) { clearSaved(.defaultBranch) }
        .alert(
            details.summary.archived ? "Restore Repository?" : "Archive Repository?",
            isPresented: $showsArchiveConfirmation, presenting: details.summary
        ) { repository in
            Button("Cancel", role: .cancel) {}
            Button(
                repository.archived ? "Restore Repository" : "Archive Repository",
                role: repository.archived ? nil : .destructive
            ) {
                Task {
                    await perform(.archive, saving: true) {
                        try await service.setArchived(!repository.archived, for: repository)
                    }
                }
            }
        } message: { repository in
            if repository.archived {
                Text("Restore \(repository.fullName) so people with write access can make changes again.")
            } else {
                Text("Archiving \(repository.fullName) makes its code, issues, and pull requests read-only on GitHub. You can restore it from Repository Settings.")
            }
        }
    }

    private var generalSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if details.canEditGeneralSettings {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 16) {
                            about.frame(minWidth: 385, idealWidth: 520, maxWidth: .infinity)
                            topicSettings.frame(width: 350)
                        }
                        VStack(alignment: .leading, spacing: 16) {
                            about
                            topicSettings
                        }
                    }
                    defaultBranchSettings
                }
                archiveSettings
            }
            .frame(maxWidth: 980)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private var about: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Description").appFont(.callout, weight: .semibold)
                    CustomTextField(url: $description, imageName: "text.alignleft", placeholder: "A short description")
                        .accessibilityLabel("Description")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Website").appFont(.callout, weight: .semibold)
                    CustomTextField(url: $website, imageName: "link", placeholder: "https://example.com")
                        .accessibilityLabel("Website")
                    if !websiteIsValid {
                        Text("Enter a full URL starting with https:// or http://.")
                            .appFont(.caption)
                            .foregroundStyle(.red)
                    }
                }

                sectionFeedback(.about)
                saveButton("Save About", section: .about, enabled: aboutIsEdited && websiteIsValid) {
                    await perform(.about, saving: true) {
                        try await service.updateAbout(description: editedDescription, website: editedWebsite, from: aboutBaseline)
                    }
                }
            }
            .padding(12)
            .disabled(isSaving)
        } label: {
            Label("About", systemImage: "info.circle").appFont(.headline)
        }
    }

    private var topicSettings: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                TextField("swift, macos, developer-tools", text: $topics, axis: .vertical)
                    .textFieldStyle(.plain)
                    .appFont(.body, design: .monospaced)
                    .lineLimit(3...6)
                    .padding(10)
                    .background {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(Color.gray.opacity(0.5))
                    }
                    .accessibilityLabel("Topics")

                if let topicError {
                    Text(topicError).appFont(.caption).foregroundStyle(.red)
                } else {
                    Text("Separate topics with commas or new lines.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }

                sectionFeedback(.topics)
                saveButton("Save Topics", section: .topics, enabled: topicsAreEdited && topicError == nil) {
                    await perform(.topics, saving: true) {
                        try await service.replaceTopics(topicNames, from: topicsBaseline)
                    }
                }
            }
            .padding(12)
            .disabled(isSaving)
        } label: {
            Label("Topics", systemImage: "tag").appFont(.headline)
        }
    }

    private var defaultBranchSettings: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                RepositoryBranchButton(
                    branches: branches, accessibilityTitle: "Default Branch", helpText: "Choose a default branch"
                )

                if hasTooFewBranches {
                    Text("A repository needs at least two branches to change its default branch.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                } else if proposedDefaultBranch != nil, let current = branchBaseline.defaultBranch {
                    Text("Current default on GitHub: \(current)")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("New pull requests use this branch as their base by default.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }

                sectionFeedback(.defaultBranch)
                saveButton("Save Default Branch", section: .defaultBranch, enabled: proposedDefaultBranch != nil && !hasTooFewBranches) {
                    guard let name = proposedDefaultBranch, !hasTooFewBranches else { return }
                    await perform(.defaultBranch, saving: true) {
                        try await service.updateDefaultBranch(name, from: branchBaseline)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .disabled(isSaving)
        } label: {
            Label("Default Branch", systemImage: "arrow.triangle.branch").appFont(.headline)
        }
    }

    private var archiveSettings: some View {
        let archived = details.summary.archived

        return GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 16) {
                        archiveStatus(archived).fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        archiveButton(archived).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        archiveStatus(archived)
                        archiveButton(archived)
                    }
                }

                sectionFeedback(.archive)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .disabled(isSaving)
        } label: {
            Label("Repository Status", systemImage: "archivebox").appFont(.headline)
        }
    }

    private func archiveStatus(_ archived: Bool) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(archived ? "Archived" : "Active")
                .appFont(.callout, weight: .semibold)
                .foregroundStyle(archived ? Color.orange : Color.primary)
            Text(archived ? "This repository is read-only on GitHub." : "Archiving makes this repository read-only on GitHub.")
                .appFont(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func archiveButton(_ archived: Bool) -> some View {
        HStack(spacing: 8) {
            if workingSection == .archive {
                ProgressView().controlSize(.small).accessibilityLabel("Updating repository status")
            }
            Button(
                archived ? "Restore Repository" : "Archive Repository",
                systemImage: archived ? "arrow.uturn.backward" : "archivebox",
                role: archived ? nil : .destructive
            ) {
                showsArchiveConfirmation = true
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    private func sectionFeedback(_ section: Section) -> some View {
        switch feedback[section] {
        case .saved:
            Label("Saved", systemImage: "checkmark.circle.fill")
                .appFont(.callout)
                .foregroundStyle(.green)
        case .failed(let error):
            VStack(alignment: .leading, spacing: 8) {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                    .appFont(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
                if case .settingsChanged = error {
                    Button("Reload from GitHub") {
                        Task { await perform(section, saving: false) { try await service.details(for: aboutBaseline.summary) } }
                    }
                }
                if error.needsSettings { SettingsLink { Text("Open App Settings") } }
            }
        case nil:
            EmptyView()
        }
    }

    private func saveButton(
        _ title: String, section: Section, enabled: Bool, action: @escaping () async -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            if workingSection == section {
                ProgressView().controlSize(.small).accessibilityLabel("Updating repository settings")
            }
            Button(title) { Task { await action() } }
                .buttonStyle(.borderedProminent)
                .disabled(!enabled)
        }
    }

    private func clearSaved(_ section: Section) {
        let edited = switch section {
        case .about: aboutIsEdited
        case .topics: topicsAreEdited
        case .defaultBranch: proposedDefaultBranch != nil
        case .archive: false
        }
        if case .saved = feedback[section], edited {
            feedback[section] = nil
        }
    }

    private func perform(_ section: Section, saving: Bool, operation: () async throws -> Details) async {
        guard !isSaving else { return }
        isSaving = true
        workingSection = section
        feedback[section] = nil
        defer {
            workingSection = nil
            isSaving = false
        }

        do {
            let updated = try await operation()
            guard updated.summary.id == aboutBaseline.summary.id else { throw GitHubRepositoryError.notFound }
            if section == .about || !aboutIsEdited {
                aboutBaseline = updated
                description = updated.summary.summary ?? ""
                website = updated.homepage ?? ""
            }
            if section == .topics || !topicsAreEdited {
                topicsBaseline = updated
                topics = (updated.summary.topics ?? []).joined(separator: ", ")
            }
            if section == .defaultBranch || proposedDefaultBranch == nil {
                if section == .defaultBranch || branches.defaultBranch != updated.defaultBranch ||
                    branches.repository.fullName != updated.summary.fullName {
                    branches = RepositoryBranchSelection(repository: updated.summary, defaultBranch: updated.defaultBranch)
                }
                branchBaseline = updated
            }
            if saving { feedback[section] = .saved }
            onUpdate(updated)
        } catch {
            if section == .defaultBranch { branches.options = nil }
            feedback[section] = .failed(error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription))
        }
    }
}
