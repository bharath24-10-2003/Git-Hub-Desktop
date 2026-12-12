import SwiftUI

@MainActor
@Observable
final class RepositoryBranchSelection {
    typealias Branch = GitHubRepositoryService.Branch

    let repository: GitHubRepositorySummary
    let defaultBranch: String?
    var selected: Branch?
    var options: Result<[Branch], Error>?
    private(set) var checkedDefaultBranch = false
    private(set) var defaultBranchError: String?

    init(repository: GitHubRepositorySummary, defaultBranch: String?) {
        self.repository = repository
        self.defaultBranch = defaultBranch
    }

    func loadDefaultBranch() async {
        guard selected == nil else { return }
        defaultBranchError = nil
        checkedDefaultBranch = false
        defer { if !Task.isCancelled { checkedDefaultBranch = true } }
        guard let defaultBranch, !defaultBranch.isEmpty else { return }
        do {
            let resolved = try await GitHubRepositoryService().branch(named: defaultBranch, in: repository)
            if !Task.isCancelled, selected == nil { selected = resolved }
        } catch {
            if !Task.isCancelled { defaultBranchError = error.localizedDescription }
        }
    }
}

struct RepositoryBranchToolbar<Content: View>: View {
    let branches: RepositoryBranchSelection
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 12) {
            RepositoryBranchButton(branches: branches)
            content
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(Color.primary.opacity(0.035))
    }
}

struct RepositoryBranchButton: View {
    let branches: RepositoryBranchSelection
    var accessibilityTitle = "Branch"
    var helpText = "Switch branch"
    @State private var showsBranches = false

    private var currentBranch: String? { branches.selected?.name ?? branches.defaultBranch }

    var body: some View {
        Button {
            showsBranches.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                Text(currentBranch ?? "Choose Branch")
                    .appFont(.callout, design: .monospaced)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 215)
                Image(systemName: "chevron.down").imageScale(.small)
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(accessibilityTitle)
        .accessibilityValue(currentBranch ?? "None")
        .help(helpText)
        .popover(isPresented: $showsBranches, arrowEdge: .bottom) {
            RepositoryBranchPicker(branches: branches) { chosen in
                showsBranches = false
                branches.selected = chosen
            }
        }
    }
}

private struct RepositoryBranchPicker: View {
    typealias Branch = GitHubRepositoryService.Branch

    let branches: RepositoryBranchSelection
    let choose: (Branch) -> Void

    @State private var search = ""
    @State private var attempt = UUID()

    private var matches: [Branch] {
        let options = (try? branches.options?.get()) ?? []
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? options : options.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            CustomTextField(url: $search, imageName: "magnifyingglass", placeholder: "Search branches", autofocus: true)
                .padding(10)
                .onSubmit { if let first = matches.first { choose(first) } }
            switch branches.options {
            case nil:
                ProgressView("Loading branches…").controlSize(.small).frame(maxHeight: .infinity)
            case .failure(let error):
                ContentUnavailableView {
                    Label("Couldn’t Load Branches", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error.localizedDescription)
                } actions: {
                    Button("Try Again") {
                        branches.options = nil
                        attempt = UUID()
                    }
                }
            case .success(let options) where options.isEmpty:
                ContentUnavailableView("No Branches", systemImage: "arrow.triangle.branch")
            case .success where matches.isEmpty:
                ContentUnavailableView("No Matching Branches", systemImage: "magnifyingglass")
            case .success:
                ScrollView {
                    LazyVStack(spacing: 0) {
                        let visibleBranches = matches
                        ForEach(visibleBranches) { branch in
                            branchButton(branch)
                            if branch.id != visibleBranches.last?.id { Divider() }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                }
                .accessibilityLabel("Branches")
            }
        }
        .frame(width: 365, height: 300)
        .task(id: attempt) {
            guard branches.options == nil else { return }
            do {
                let options = try await GitHubRepositoryService().branches(for: branches.repository)
                if !Task.isCancelled { branches.options = .success(options) }
            } catch {
                if !Task.isCancelled { branches.options = .failure(error) }
            }
        }
    }

    private func branchButton(_ branch: Branch) -> some View {
        Button { choose(branch) } label: {
            HStack {
                Text(branch.name).appFont(.callout, design: .monospaced).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 4)
                if branch.name == branches.defaultBranch {
                    Text("Default").appFont(.caption).foregroundStyle(.secondary)
                }
                if branch.name == (branches.selected?.name ?? branches.defaultBranch) {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(branch.name)
    }
}
