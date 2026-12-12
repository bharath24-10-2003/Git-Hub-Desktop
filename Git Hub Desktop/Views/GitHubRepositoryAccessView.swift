import SwiftUI

struct GitHubRepositoryAccessView: View {
    private typealias Collaborator = GitHubRepositoryService.Collaborator
    private typealias Invitation = GitHubRepositoryService.Invitation

    private enum Section: String, CaseIterable {
        case collaborators = "Collaborators"
        case invitations = "Invitations"
    }

    let details: GitHubRepositoryService.Details
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool

    @State private var section = Section.collaborators
    @State private var query = ""
    @State private var collaborators: Result<[Collaborator], Error>?
    @State private var invitations: Result<[Invitation], Error>?
    @State private var refreshID = UUID()
    @State private var showingInvitation = false
    @State private var notice: String?

    private var repository: GitHubRepositorySummary { details.summary }
    private var search: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var unavailableInviteeIDs: Set<Int64> {
        let collaboratorIDs = (try? collaborators?.get())?.map(\.id) ?? []
        let inviteeIDs = (try? invitations?.get())?.compactMap { $0.invitee?.id } ?? []
        return Set(collaboratorIDs + inviteeIDs)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        sectionPicker.fixedSize()
                        Spacer(minLength: 4)
                        accessActions.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        sectionPicker
                        accessActions
                    }
                }

                CustomTextField(url: $query, imageName: "magnifyingglass", placeholder: section == .collaborators ? "Filter collaborators" : "Filter invitations")

                if let notice {
                    Label(notice, systemImage: "checkmark.circle.fill")
                        .appFont(.callout)
                        .foregroundStyle(.green)
                }

                Text(section == .collaborators ? "Roles show each collaborator’s highest level of access." : "Recipients can accept invitations on GitHub.")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.bottom, 12)

            Divider()

            switch section {
            case .collaborators:
                results(collaborators, emptyTitle: "No Collaborators", listTitle: "Repository Collaborators") { member in
                    matches(member.login, member.roleTitle)
                } row: { member in
                    HStack(spacing: 10) {
                        Image(systemName: "person.crop.circle").foregroundStyle(.secondary).accessibilityHidden(true)
                        if let profileURL = member.profileURL {
                            Link("@\(member.login)", destination: profileURL)
                        } else {
                            Text("@\(member.login)")
                        }
                        Spacer(minLength: 8)
                        roleBadge(member.roleTitle)
                    }
                    .padding(.vertical, 5)
                }
            case .invitations:
                results(invitations, emptyTitle: "No Pending Invitations", listTitle: "Pending Invitations") { invitation in
                    matches(invitation.recipientName, invitation.roleTitle)
                } row: { invitation in
                    HStack(spacing: 10) {
                        Image(systemName: "envelope").foregroundStyle(.secondary).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(invitation.recipientName).lineLimit(1).truncationMode(.middle)
                            if let sentAt = invitation.createdAt {
                                Text(sentAt.formatted(date: .abbreviated, time: .omitted))
                                    .appFont(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 8)
                        roleBadge(invitation.roleTitle)
                    }
                    .padding(.vertical, 5)
                }
            }
        }
        .frame(maxWidth: 980, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: section) { query = "" }
        .task(id: refreshID) { await load($collaborators) { try await service.collaborators(for: repository) } }
        .task(id: refreshID) { await load($invitations) { try await service.pendingInvitations(for: repository) } }
        .sheet(isPresented: $showingInvitation) {
            if let ownerKind = details.ownerKind {
                RepositoryInvitationForm(
                    repository: repository, ownerKind: ownerKind, service: service,
                    unavailableInviteeIDs: unavailableInviteeIDs, isSaving: $isSaving
                ) { invited, pending in
                    notice = pending ? "Invitation sent to @\(invited)." : "@\(invited) has been added as a collaborator."
                    section = pending ? .invitations : .collaborators
                    query = ""
                    refreshID = UUID()
                }
            }
        }
    }

    private var sectionPicker: some View {
        Picker("Repository Access", selection: $section) {
            ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .workspaceTabPickerStyle()
        .labelsHidden()
    }

    private var accessActions: some View {
        HStack(spacing: 8) {
            Button("Refresh Access", systemImage: "arrow.clockwise") { refreshID = UUID() }
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .help("Refresh Access")
                .disabled(collaborators == nil || invitations == nil)

            if details.canEditGeneralSettings, details.ownerKind != nil {
                Button("Invite Collaborator", systemImage: "person.badge.plus") {
                    notice = nil
                    showingInvitation = true
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private func results<Item: Identifiable, Row: View>(
        _ result: Result<[Item], Error>?, emptyTitle: String, listTitle: String,
        matching: (Item) -> Bool, @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        switch result {
        case nil:
            ProgressView("Loading \(section.rawValue.lowercased())…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failure(let error):
            ContentUnavailableView {
                Label("Couldn’t Load \(section.rawValue)", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error.localizedDescription).textSelection(.enabled)
            } actions: {
                Button("Try Again") { refreshID = UUID() }
                if (error as? GitHubRepositoryError)?.needsSettings == true { SettingsLink { Text("Open App Settings") } }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .success(let items):
            let visible = items.filter(matching)
            if visible.isEmpty {
                ContentUnavailableView(items.isEmpty ? emptyTitle : "No Matches", systemImage: items.isEmpty ? "person.crop.circle" : "magnifyingglass")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(visible) { item in
                    row(item)
                }
                .listStyle(.inset)
                .accessibilityLabel(listTitle)
            }
        }
    }

    private func roleBadge(_ role: String?) -> some View {
        Text(role ?? "Role unavailable")
            .appFont(.caption, weight: .semibold)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }

    private func matches(_ name: String, _ role: String?) -> Bool {
        search.isEmpty || name.localizedStandardContains(search) || role?.localizedStandardContains(search) == true
    }

    private func load<Item>(_ state: Binding<Result<[Item], Error>?>, fetch: () async throws -> [Item]) async {
        state.wrappedValue = nil
        do {
            let items = try await fetch()
            if !Task.isCancelled { state.wrappedValue = .success(items) }
        } catch {
            if !Task.isCancelled { state.wrappedValue = .failure(error) }
        }
    }
}

private struct RepositoryInvitationForm: View {
    private typealias Invitee = GitHubRepositoryService.Invitee
    private typealias Role = GitHubRepositoryService.CollaboratorRole

    private struct Review {
        let invitee: Invitee
        let role: Role
    }

    private struct Lookup {
        let query: String
        let result: Result<[Invitee], Error>
    }

    let repository: GitHubRepositorySummary
    let ownerKind: GitHubRepositoryService.OwnerKind
    let service: GitHubRepositoryService
    let unavailableInviteeIDs: Set<Int64>
    @Binding var isSaving: Bool
    let onInvited: (String, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var role = Role.read
    @State private var reviewing = false
    @State private var review: Review?
    @State private var error: Error?
    @State private var selectedInvitee: Invitee?
    @State private var lookup: Lookup?
    @State private var highlightedInviteeID: Invitee.ID?

    private var login: String {
        let value = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.hasPrefix("@") ? String(value.dropFirst()) : value
    }

    private var suggestionQuery: String? {
        guard !reviewing, !isSaving, review == nil, login.count >= 2, Invitee.isValidLogin(login),
              selectedInvitee?.login.caseInsensitiveCompare(login) != .orderedSame else { return nil }
        return login.lowercased()
    }

    private var visibleSuggestions: [Invitee] {
        guard let lookup, lookup.query == suggestionQuery,
              case .success(let matches) = lookup.result else { return [] }
        return Array(matches.lazy.filter { !unavailableInviteeIDs.contains($0.id) }.prefix(6))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Invite Collaborator").appFont(.title2, weight: .bold).accessibilityAddTraits(.isHeader)
                Text(repository.fullName).appFont(.callout, design: .monospaced).foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("GitHub Username").appFont(.callout, weight: .semibold)
                CustomTextField(url: $username, imageName: "at", placeholder: "username", autofocus: true)
                    .accessibilityLabel("GitHub Username")
                    .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                        moveHighlight(by: press.key == .upArrow ? -1 : 1)
                    }
                    .onSubmit {
                        if let highlighted = visibleSuggestions.first(where: { $0.id == highlightedInviteeID }) {
                            select(highlighted)
                        } else {
                            Task { await reviewInvitation() }
                        }
                    }
                suggestions

                if ownerKind == .organization {
                    Picker("Role", selection: $role) {
                        ForEach(Role.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .workspaceTabPickerStyle()
                } else {
                    Text("Collaborators on personal repositories receive Write access.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .disabled(reviewing || isSaving)

            if let error {
                Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                    .appFont(.callout)
                    .foregroundStyle(.red)
                    .textSelection(.enabled)
            }

            HStack(spacing: 8) {
                Spacer()
                if reviewing || isSaving {
                    ProgressView().controlSize(.small).accessibilityLabel(reviewing ? "Finding GitHub user" : "Inviting collaborator")
                }
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    .disabled(reviewing || isSaving)
                Button("Review Invitation") { Task { await reviewInvitation() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!Invitee.isValidLogin(login) || reviewing || isSaving)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(width: 480)
        .buttonBorderShape(.capsule)
        .interactiveDismissDisabled(reviewing || isSaving)
        .onChange(of: login) {
            highlightedInviteeID = nil
            if selectedInvitee?.login.caseInsensitiveCompare(login) != .orderedSame { selectedInvitee = nil }
            error = nil
        }
        .task(id: suggestionQuery) { [query = suggestionQuery] in await loadSuggestions(for: query) }
        .alert("Grant Repository Access?", isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } }), presenting: review) { review in
            Button("Cancel", role: .cancel) {}
            Button("Confirm Access") { Task { await sendInvitation(review) } }
        } message: { review in
            let login = "@\(review.invitee.login)"
            let recipient = review.invitee.name.map { "\($0) (\(login))" } ?? login
            if ownerKind == .organization {
                Text("Give \(recipient) \(review.role.title) access to \(repository.fullName). GitHub may grant access immediately to an organization member.")
            } else {
                Text("Invite \(recipient) to \(repository.fullName) with \(review.role.title) access.")
            }
        }
    }

    @ViewBuilder
    private var suggestions: some View {
        if let query = suggestionQuery {
            if let lookup, lookup.query == query {
                switch lookup.result {
                case .failure:
                    Text("Couldn’t load suggestions. You can enter the full GitHub username.")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                case .success:
                    let matches = visibleSuggestions
                    if matches.isEmpty {
                        Text("No matching accounts to invite.")
                            .appFont(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(matches) { invitee in
                                Button { select(invitee) } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "person.crop.circle").foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                        Text("@\(invitee.login)")
                                            .appFont(.callout, weight: .medium, design: .monospaced)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(invitee.id == highlightedInviteeID ? Color.accentColor.opacity(0.20) : .clear)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if invitee.id != matches.last?.id { Divider() }
                            }
                        }
                        .background(.primary.opacity(0.05))
                        .clipShape(.rect(cornerRadius: 8))
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("GitHub username suggestions")
                    }
                }
            } else {
                ProgressView("Searching GitHub users…").controlSize(.small)
            }
        }
    }

    private func moveHighlight(by offset: Int) -> KeyPress.Result {
        let matches = visibleSuggestions
        guard !matches.isEmpty else { return .ignored }
        let current = matches.firstIndex { $0.id == highlightedInviteeID }
        let next = current.map { max(0, min(matches.count - 1, $0 + offset)) } ?? (offset > 0 ? 0 : matches.count - 1)
        highlightedInviteeID = matches[next].id
        return .handled
    }

    private func select(_ invitee: Invitee) {
        selectedInvitee = invitee
        username = invitee.login
        highlightedInviteeID = nil
    }

    private func loadSuggestions(for query: String?) async {
        guard let query else { return }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let matches = try await service.searchInvitees(login: query)
            guard !Task.isCancelled, query == suggestionQuery else { return }
            lookup = Lookup(query: query, result: .success(matches))
        } catch {
            guard !Task.isCancelled, query == suggestionQuery else { return }
            lookup = Lookup(query: query, result: .failure(error))
        }
    }

    private func reviewInvitation() async {
        guard Invitee.isValidLogin(login), !reviewing, !isSaving else { return }
        reviewing = true
        error = nil
        defer { reviewing = false }
        do {
            let invitee = try await service.findInvitee(login: login)
            guard selectedInvitee == nil || selectedInvitee?.id == invitee.id else {
                selectedInvitee = nil
                throw GitHubRepositoryError.requestFailed("The account changed on GitHub. Choose the username again.")
            }
            review = Review(invitee: invitee, role: ownerKind == .personal ? .write : role)
        } catch {
            self.error = error
        }
    }

    private func sendInvitation(_ review: Review) async {
        guard !isSaving else { return }
        isSaving = true
        error = nil
        defer { isSaving = false }
        do {
            let invitation = try await service.invite(review.invitee, role: review.role, to: repository, ownerKind: ownerKind)
            onInvited(review.invitee.login, invitation != nil)
            dismiss()
        } catch {
            self.error = error
        }
    }
}
