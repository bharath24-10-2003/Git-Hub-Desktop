import SwiftUI

struct GitHubRepositoryIntegrationsView: View {
    private enum Section: String, CaseIterable {
        case webhooks = "Webhooks"
        case deployKeys = "Deploy Keys"
        case apps = "GitHub Apps"

        var settingsPath: String {
            switch self {
            case .webhooks: "settings/hooks"
            case .deployKeys: "settings/keys"
            case .apps: "settings/installations"
            }
        }
    }

    let details: GitHubRepositoryService.Details
    let service: GitHubRepositoryService
    @Binding var isSaving: Bool

    @State private var section = Section.webhooks
    @State private var refresh = UUID()
    @State private var sheet: GitHubRepositoryIntegrationAction?
    @State private var deliveries: GitHubRepositoryWebhook?
    @State private var notice: String?

    private var repository: GitHubRepositorySummary { details.summary }
    private var allowsChanges: Bool { details.canEditGeneralSettings }
    private var canReload: Bool { !isSaving && sheet == nil && deliveries == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        picker.fixedSize()
                        Spacer(minLength: 8)
                        actions.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        picker
                        actions
                    }
                }
                if let notice {
                    Label(notice, systemImage: "checkmark.circle.fill").appFont(.callout).foregroundStyle(.green)
                }
            }
            .padding(.bottom, 12)
            Divider()

            Group {
                switch section {
                case .webhooks: webhooks
                case .deployKeys: deployKeys
                case .apps: apps
                }
            }
            .id(refresh)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: 980, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .reloadCommand(enabled: canReload, action: reload)
        .onChange(of: section) { notice = nil }
        .sheet(item: $sheet) { action in
            GitHubRepositoryIntegrationEditor(action: action, repository: repository, service: service, isSaving: $isSaving) { message in
                notice = message
                sheet = nil
                refresh = UUID()
            }
        }
        .sheet(item: $deliveries) { webhook in
            GitHubRepositoryWebhookDeliveries(webhook: webhook, repository: repository, service: service)
        }
    }

    private var picker: some View {
        Picker("Repository Integrations", selection: $section) {
            ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .workspaceTabPickerStyle()
        .labelsHidden()
        .disabled(isSaving)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Refresh Integrations", systemImage: "arrow.clockwise", action: reload)
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .help("Refresh \(section.rawValue)")
            .disabled(!canReload)
            Link(destination: repository.webURL.appending(path: section.settingsPath)) {
                Label("Manage on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(.bordered)
            if allowsChanges {
                switch section {
                case .webhooks:
                    Button("Add Webhook", systemImage: "plus") { sheet = .addWebhook }.buttonStyle(.borderedProminent)
                case .deployKeys:
                    Button("Add Deploy Key", systemImage: "plus") { sheet = .addKey }.buttonStyle(.borderedProminent)
                case .apps: EmptyView()
                }
            }
        }
        .controlSize(.regular)
        .disabled(isSaving)
    }

    private func reload() {
        notice = nil
        refresh = UUID()
    }

    private var webhooks: some View {
        GitHubRepositoryResourceView(title: "webhooks", allowsPullToReload: true, load: { try await service.webhooks(for: repository) }) { hooks in
            if hooks.isEmpty {
                ContentUnavailableView("No Webhooks", systemImage: "point.3.connected.trianglepath.dotted",
                                       description: Text("Add a webhook to send repository events to an HTTPS endpoint."))
            } else {
                integrationList(hooks, title: "Repository Webhooks") { hook in
                    integrationRow(title: hook.destination, subtitle: hook.events.contains("*") ? "All events" : hook.events.joined(separator: ", "),
                                   badge: hook.active ? "Active" : "Paused", highlighted: hook.active) {
                        Button("Deliveries", systemImage: "clock.arrow.circlepath") { deliveries = hook }
                            .buttonStyle(.bordered)
                            .accessibilityLabel("Deliveries for \(hook.destination)")
                        if allowsChanges {
                            Menu {
                                Button("Edit Webhook", systemImage: "pencil") { sheet = .editWebhook(hook) }
                                Button("Delete Webhook", systemImage: "trash", role: .destructive) { sheet = .deleteWebhook(hook) }
                            } label: {
                                Label("Webhook Actions", systemImage: "ellipsis.circle")
                            }
                            .labelStyle(.iconOnly)
                            .accessibilityLabel("Actions for \(hook.destination)")
                        }
                    }
                }
            }
        }
    }

    private var deployKeys: some View {
        GitHubRepositoryResourceView(title: "deploy keys", allowsPullToReload: true, load: { try await service.deployKeys(for: repository) }) { keys in
            if keys.isEmpty {
                ContentUnavailableView("No Deploy Keys", systemImage: "key",
                                       description: Text("Add an SSH public key to give a deployment access to this repository."))
            } else {
                integrationList(keys, title: "Repository Deploy Keys") { key in
                    integrationRow(title: key.title, subtitle: keyDates(key),
                                   badge: key.enabled == false ? "Disabled" : key.readOnly ? "Read-only" : "Read & write",
                                   highlighted: key.enabled != false && key.readOnly) {
                        if allowsChanges {
                            Button("Remove Deploy Key", systemImage: "trash", role: .destructive) { sheet = .deleteKey(key) }
                                .buttonStyle(.bordered)
                                .labelStyle(.iconOnly)
                                .help("Remove Deploy Key")
                                .accessibilityLabel("Remove Deploy Key \(key.title)")
                        }
                    }
                }
            }
        }
    }

    private var apps: some View {
        GitHubRepositoryResourceView(title: "GitHub Apps", allowsPullToReload: true, load: { try await service.appInstallations(for: details) }) { result in
            if let result {
                if result.installations.isEmpty {
                    ContentUnavailableView(result.incomplete ? "App Access Couldn’t Be Verified" : "No GitHub Apps Visible",
                                           systemImage: "app.connected.to.app.below.fill",
                                           description: Text("Review the repository’s full app access in GitHub settings."))
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        if result.incomplete {
                            Label("Some installations couldn’t be checked for repository access.", systemImage: "info.circle")
                                .appFont(.callout).foregroundStyle(.secondary).padding(10)
                        }
                        integrationList(result.installations, title: "Repository GitHub Apps") { installation in
                            VStack(alignment: .leading, spacing: 8) {
                                integrationRow(title: installation.title,
                                               subtitle: installation.repositorySelection == "all" ? "All repositories" : "Selected repositories",
                                               badge: installation.suspendedAt == nil ? "Installed" : "Suspended",
                                               highlighted: installation.suspendedAt == nil) {
                                    if let url = installation.managementURL {
                                        Link("Configure on GitHub", destination: url).buttonStyle(.bordered)
                                    }
                                }
                                if let permissions = installation.permissions, !permissions.isEmpty {
                                    DisclosureGroup("Permissions") {
                                        ForEach(permissions.keys.sorted(), id: \.self) { permission in
                                            LabeledContent(permission.replacingOccurrences(of: "_", with: " ").capitalized,
                                                           value: permissions[permission, default: ""].capitalized)
                                                .appFont(.callout)
                                        }
                                    }
                                    .appFont(.callout)
                                }
                            }
                            .padding(.vertical, 5)
                        }
                    }
                }
            } else {
                ContentUnavailableView("App Inventory Unavailable", systemImage: "app.connected.to.app.below.fill",
                                       description: Text("GitHub doesn’t provide the installation list with this sign-in. Use Manage on GitHub to review or change app access."))
            }
        }
    }

    private func integrationList<Item: Identifiable, Row: View>(_ items: [Item], title: String,
                                                                @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(items) { item in
                    row(item)
                        .accessibilityElement(children: .contain)
                    if item.id != items.last?.id { Divider() }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
        }
        .accessibilityLabel(title)
    }

    private func keyDates(_ key: GitHubRepositoryDeployKey) -> String {
        [key.createdAt.map { "Added \($0.formatted(date: .abbreviated, time: .omitted))" },
         key.lastUsed.map { "Last used \($0.formatted(date: .abbreviated, time: .omitted))" }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func integrationRow<Actions: View>(title: String, subtitle: String, badge: String, highlighted: Bool,
                                                @ViewBuilder actions: () -> Actions) -> some View {
        let caption = VStack(alignment: .leading, spacing: 4) {
            Text(title).appFont(.headline, weight: .semibold).lineLimit(1).truncationMode(.middle).help(title)
            if !subtitle.isEmpty { Text(subtitle).appFont(.caption).foregroundStyle(.secondary).lineLimit(2) }
        }
        let controls = HStack(spacing: 8) {
            let color: Color = highlighted ? .green : .secondary
            Text(badge).appFont(.caption, weight: .semibold).foregroundStyle(color)
                .padding(.horizontal, 8).padding(.vertical, 4).background(color.opacity(0.1), in: Capsule())
            actions()
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                caption.frame(minWidth: 130, alignment: .leading)
                Spacer(minLength: 4)
                controls.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                caption
                controls
            }
        }
        .padding(.vertical, 5)
    }
}

private struct GitHubRepositoryWebhookDeliveries: View {
    let webhook: GitHubRepositoryWebhook
    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService

    @Environment(\.dismiss) private var dismiss
    @State private var refresh = UUID()
    @State private var filter = GitHubWebhookDelivery.Filter.all

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Webhook Deliveries").appFont(.title2, weight: .semibold).accessibilityAddTraits(.isHeader)
                    Text(webhook.destination).appFont(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Picker("Delivery Status", selection: $filter) {
                    ForEach(GitHubWebhookDelivery.Filter.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                Button("Refresh Deliveries", systemImage: "arrow.clockwise") { refresh = UUID() }.labelStyle(.iconOnly).buttonStyle(.bordered)
                Link("Open on GitHub", destination: repository.webURL.appending(path: "settings/hooks/\(webhook.id)"))
                    .buttonStyle(.bordered)
            }
            .padding(16)
            Divider()

            GitHubRepositoryPagedRows(title: "webhook deliveries", emptyTitle: "No Recent Deliveries", emptyIcon: "clock") { cursor in
                try await service.webhookDeliveries(for: webhook, in: repository, filter: filter, cursor: cursor)
            } row: { delivery in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text([delivery.event, delivery.action].compactMap { $0 }.joined(separator: " · "))
                            .appFont(.headline, weight: .semibold)
                        Text(delivery.deliveredAt.formatted(date: .abbreviated, time: .shortened))
                            .appFont(.caption).foregroundStyle(.secondary)
                        Text(delivery.guid).appFont(.caption2, design: .monospaced).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(delivery.statusCode.map { "\($0) \(delivery.status)" } ?? delivery.status)
                            .appFont(.callout, weight: .semibold).foregroundStyle(delivery.isSuccessful ? .green : .orange)
                        if let duration = delivery.duration {
                            Text("\(duration.formatted(.number.precision(.fractionLength(0...2)))) s")
                                .appFont(.caption).foregroundStyle(.secondary)
                        }
                        if delivery.redelivery { Text("Redelivery").appFont(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            .id(filter)
            .id(refresh)

            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.bordered)
            }
            .padding(12)
        }
        .frame(width: 650, height: 490)
        .buttonBorderShape(.capsule)
    }
}
