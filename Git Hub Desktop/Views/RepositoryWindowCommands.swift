import SwiftUI

extension FocusedValues {
    @Entry var workspaceCoordinator: AppCoordinator?
    @Entry var workspaceSidebar: SidebarMenuAction?
    @Entry var workspaceCommandsBlocked: Bool?
    @Entry fileprivate var reloadPage: PageReloadCommand?
}

struct SidebarMenuAction {
    let isVisible: Bool
    let toggle: () -> Void
}

private struct PageReloadCommand {
    let perform: () -> Void
}

struct RepositoryWindowCommands: Commands {
    @FocusedValue(\.workspaceCoordinator) private var coordinator
    @FocusedValue(\.workspaceSidebar) private var sidebar
    @FocusedValue(\.workspaceCommandsBlocked) private var commandsBlocked
    @FocusedValue(\.reloadPage) private var reloadPage
    @AppStorage("appTheme") private var theme = AppTheme.system

    private var repository: Repo? { coordinator?.viewModel.selectedRepo }
    private var canUseWorkspace: Bool { coordinator?.canUseWindowCommands == true && commandsBlocked != true }
    private var canUseRepository: Bool { canUseWorkspace && repository != nil }
    private var canUseBranches: Bool { canUseWorkspace && coordinator?.canUseBranchCommands == true }
    private var localBranches: [String] { coordinator?.viewModel.localBranches ?? [] }
    private var currentBranch: String { coordinator?.viewModel.currentBranch ?? "" }

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New GitHub Repository…") { coordinator?.requestCreation(.repository) }
                .disabled(!canUseWorkspace)
            Button("Clone Repository…") { coordinator?.presentClone() }
                .disabled(!canUseWorkspace)
            Button("Add Local Repository…") { coordinator?.presentAddRepo() }
                .disabled(!canUseWorkspace)
        }

        CommandGroup(replacing: .printItem) {}

        CommandGroup(after: .sidebar) {
            Button(sidebar?.isVisible == false ? "Show Sidebar" : "Hide Sidebar") { sidebar?.toggle() }
                .disabled(sidebar == nil)
            Picker("Appearance", selection: $theme) {
                ForEach(AppTheme.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)

            Divider()

            ForEach(RepoSection.allCases.filter { $0.group == .git }) { section in
                sectionCommand(section, shortcut: pageShortcut(for: section))
            }

            Divider()

            ForEach(RepoSection.allCases.filter { $0.group == .github }) { section in
                sectionCommand(section, shortcut: pageShortcut(for: section))
            }

            Divider()

            Button("Reload") { reloadPage?.perform() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!canUseWorkspace || reloadPage == nil)
        }

        CommandMenu("Repository") {
            repositoriesMenu

            Button("Show in Finder") {
                if let repository { coordinator?.showInFinder(repository) }
            }
            .disabled(!canUseRepository)
            Button("Open on GitHub") { coordinator?.openRepositoryOnGitHub() }
                .disabled(!canUseRepository || coordinator?.openingRepositoryOnGitHub == true)
            Button("Remove from App…", role: .destructive) {
                if let repository { coordinator?.confirmRepositoryRemoval(repository) }
            }
            .disabled(!canUseRepository)

            Divider()

            Button("Pull") { coordinator?.sync(.pull) }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(!canUseWorkspace || coordinator?.canSync(.pull) != true)
            Button("Push") { coordinator?.sync(.push) }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(!canUseWorkspace || coordinator?.canSync(.push) != true)
            Button("Fetch") { coordinator?.sync(.fetch) }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(!canUseWorkspace || coordinator?.canSync(.fetch) != true)

            Divider()

            branchCommands

            Divider()

            Button("Stash Changes…") {
                if let repository { coordinator?.presentStash(for: repository) }
            }
            .disabled(!canUseBranches)

            Button("Cherry-Pick Commit…") {
                if let repository { coordinator?.presentCherryPick(for: repository) }
            }
            .disabled(!canUseBranches)

            Button("Open Rebase Assistant") {
                if let repository { coordinator?.presentRebaseAssistant(for: repository) }
            }
            .disabled(!canUseRepository || coordinator?.viewModel.loadedRepositoryID != repository?.id || coordinator?.viewModel.rebaseState.inProgress != true)

            Button("Open Merge Assistant") {
                if let repository { coordinator?.presentMergeAssistant(for: repository) }
            }
            .disabled(!canUseRepository || coordinator?.viewModel.loadedRepositoryID != repository?.id || coordinator?.viewModel.mergeState.inProgress != true)

            Divider()

            Button("New Release…") {
                if let repository { coordinator?.requestCreation(.release(repository.id)) }
            }
            .disabled(!canUseRepository)
        }

        CommandMenu("Pull Requests") {
            Button("New Pull Request…") {
                if let repository { coordinator?.requestCreation(.pullRequest(repository.id)) }
            }
            .disabled(!canUseRepository || coordinator?.creationRequest?.section == .pullRequests)

            sectionCommand(.pullRequests)
        }
    }

    private func sectionCommand(_ section: RepoSection, shortcut: KeyboardShortcut? = nil) -> some View {
        Button("Show \(section.title)") { coordinator?.showSection(section) }
            .keyboardShortcut(shortcut)
            .disabled(!canUseWorkspace || (section.requiresLocalRepository && repository == nil))
    }

    private func pageShortcut(for section: RepoSection) -> KeyboardShortcut {
        let key: KeyEquivalent = switch section {
        case .changes, .pullRequests: "1"
        case .history, .releases: "2"
        case .branches, .repositories: "3"
        case .stashes, .notifications: "4"
        }
        return KeyboardShortcut(key, modifiers: section.group == .git ? .command : [.command, .shift])
    }

    private var repositoriesMenu: some View {
        let repositories = coordinator?.viewModel.store.repos.sorted { $0.lastOpened > $1.lastOpened } ?? []
        return Menu("Switch Repository") {
            ForEach(repositories) { repo in
                Button { coordinator?.selectRepository(repo) } label: {
                    Text(repo.id == repository?.id ? "\(repo.name) (Current)" : repo.name)
                        .help(repo.path)
                }
            }
        }
        .disabled(!canUseWorkspace || repositories.isEmpty)
    }

    @ViewBuilder
    private var branchCommands: some View {
        Button("New Branch…") { coordinator?.createBranchFromCurrent() }
            .keyboardShortcut("d", modifiers: .command)
            .disabled(!canUseBranches)
        Button("Rename Current Branch…") { coordinator?.renameCurrentBranch() }
            .disabled(!canUseBranches)

        let otherBranches = localBranches.filter { $0 != currentBranch }
        Menu("Switch Branch") {
            ForEach(otherBranches, id: \.self) { branch in
                Button(branch) { coordinator?.switchLocalBranch(to: branch) }
            }
        }
        .disabled(!canUseBranches || otherBranches.isEmpty)

        Menu("Merge or Rebase From") {
            ForEach(otherBranches, id: \.self) { branch in
                Button("\(branch)…") { coordinator?.mergeOrRebase(from: branch) }
            }
        }
        .disabled(!canUseBranches || otherBranches.isEmpty)

        Button("Copy Branch Name") {
            if let repository { coordinator?.copyBranchName(for: repository) }
        }
        .disabled(!canUseRepository || coordinator?.viewModel.loadedRepositoryID != repository?.id || currentBranch.isEmpty)
    }
}

extension View {
    func reloadCommand(enabled: Bool = true, action: @escaping () -> Void) -> some View {
        focusedSceneValue(\.reloadPage, enabled ? PageReloadCommand(perform: action) : nil)
    }

    func blocksWorkspaceCommands(_ blocked: Bool) -> some View {
        focusedSceneValue(\.workspaceCommandsBlocked, blocked ? true : nil)
    }
}
