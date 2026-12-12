import SwiftUI

struct GitHubRepositorySettingsView: View {
    private typealias Details = GitHubRepositoryService.Details

    private enum Section { case about, topics }
    private enum Feedback { case saved, failed(GitHubRepositoryError) }

    let service: GitHubRepositoryService
    @Binding var isSaving: Bool
    let onUpdate: (GitHubRepositoryService.Details) -> Void

    @State private var aboutBaseline: Details
    @State private var topicsBaseline: Details
    @State private var description: String
    @State private var website: String
    @State private var topics: String
    @State private var workingSection: Section?
    @State private var feedback: [Section: Feedback] = [:]

    init(
        details: GitHubRepositoryService.Details, service: GitHubRepositoryService,
        isSaving: Binding<Bool>, onUpdate: @escaping (GitHubRepositoryService.Details) -> Void
    ) {
        self.service = service
        _isSaving = isSaving
        self.onUpdate = onUpdate
        _aboutBaseline = State(initialValue: details)
        _topicsBaseline = State(initialValue: details)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Repository Settings")
                    .appFont(.largeTitle, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text(aboutBaseline.summary.fullName)
                    .appFont(.callout, design: .monospaced)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 980, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)

            Divider()

            ScrollView {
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
                .frame(maxWidth: 980)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .buttonBorderShape(.capsule)
        .onChange(of: description) { clearSaved(.about) }
        .onChange(of: website) { clearSaved(.about) }
        .onChange(of: topics) { clearSaved(.topics) }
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
        if case .saved = feedback[section], section == .about ? aboutIsEdited : topicsAreEdited {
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
            if saving { feedback[section] = .saved }
            onUpdate(updated)
        } catch {
            feedback[section] = .failed(error as? GitHubRepositoryError ?? .requestFailed(error.localizedDescription))
        }
    }
}
