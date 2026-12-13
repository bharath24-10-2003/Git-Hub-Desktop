import SwiftUI

struct GitHubRepositoryLoadError: View {
    let title: String
    let error: Error
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(error.localizedDescription).textSelection(.enabled)
        } actions: {
            Button("Try Again", action: retry)
            if (error as? GitHubRepositoryError)?.needsSettings == true {
                SettingsLink { Text("Open App Settings") }
            }
        }
    }
}

struct GitHubRepositoryResourceView<Value, Content: View>: View {
    let title: String
    var allowsPullToReload = false
    let load: () async throws -> Value
    @ViewBuilder let content: (Value) -> Content

    @State private var result: Result<Value, Error>?
    @State private var request = UUID()
    @State private var reloading = false

    var body: some View {
        Group {
            if allowsPullToReload {
                resource.pullToReload(enabled: !reloading) { await reload() }
            } else {
                resource
            }
        }
        .task(id: request) { await fetch() }
    }

    private var resource: some View {
        Group {
            switch result {
            case nil: ProgressView("Loading \(title)…").controlSize(.small).padding(16)
            case .success(let value): content(value)
            case .failure(let error):
                GitHubRepositoryLoadError(title: "Couldn’t Load \(title.capitalized)", error: error) { request = UUID() }
            }
        }
    }

    private func reload() async {
        guard !reloading else { return }
        await fetch(keepingContent: true)
    }

    private func fetch(keepingContent: Bool = false) async {
        reloading = true
        defer { reloading = false }
        if !keepingContent { result = nil }
        do {
            let value = try await load()
            if !Task.isCancelled { result = .success(value) }
        } catch {
            if !Task.isCancelled { result = .failure(error) }
        }
    }
}

struct GitHubRepositoryPagedRows<Item: Identifiable & Sendable, Row: View>: View {
    let title: String
    let emptyTitle: String
    let emptyIcon: String
    let load: (GitHubRepositoryService.Cursor?) async throws -> GitHubRepositoryService.Page<Item>
    @ViewBuilder let row: (Item) -> Row

    @State private var items: [Item] = []
    @State private var next: GitHubRepositoryService.Cursor?
    @State private var error: Error?
    @State private var request = UUID()
    @State private var requestedCursor: GitHubRepositoryService.Cursor?
    @State private var loading = true

    var body: some View {
        Group {
            if items.isEmpty && next == nil {
                if loading {
                    ProgressView("Loading \(title)…").controlSize(.small)
                } else if let error {
                    GitHubRepositoryLoadError(title: "Couldn’t Load \(title.capitalized)", error: error) { request = UUID() }
                } else {
                    ContentUnavailableView(emptyTitle, systemImage: emptyIcon)
                }
            } else {
                VStack(spacing: 0) {
                    List(items) { item in row(item).padding(.vertical, 5) }
                        .listStyle(.inset)
                        .accessibilityLabel(title.capitalized)
                        .pullToReload(enabled: !loading) {
                            guard !loading else { return }
                            await loadPage(after: nil)
                        }
                    if loading || next != nil || error != nil {
                        Divider()
                        HStack(spacing: 10) {
                            if let error {
                                Text(error.localizedDescription).appFont(.callout).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if loading {
                                ProgressView().controlSize(.small).accessibilityLabel("Loading \(title)")
                            } else {
                                Button(error == nil ? "Load More" : "Try Again") {
                                    if error == nil { requestedCursor = next }
                                    request = UUID()
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: request) { await loadPage(after: requestedCursor) }
    }

    private func loadPage(after cursor: GitHubRepositoryService.Cursor?) async {
        loading = true
        defer { loading = false }
        error = nil
        requestedCursor = cursor
        do {
            let page = try await load(cursor)
            guard !Task.isCancelled else { return }
            if cursor == nil { items = [] }
            var seen = Set(items.map(\.id))
            items += page.items.filter { seen.insert($0.id).inserted }
            next = page.next
        } catch {
            if !Task.isCancelled { self.error = error }
        }
    }
}
