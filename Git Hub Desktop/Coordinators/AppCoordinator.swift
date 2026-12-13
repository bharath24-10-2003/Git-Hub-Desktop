//
//  AppCoordinator.swift
//  Git Hub Desktop
//
//  Created by Bharath on 19/06/26.
//

import AppKit
import Foundation
import SwiftUI

enum RepositorySyncOperation {
    case pull, push, fetch
}

enum WorkspaceCreationRequest: Equatable {
    case repository
    case pullRequest(Repo.ID)
    case release(Repo.ID)

    var section: RepoSection {
        switch self {
        case .repository: .repositories
        case .pullRequest: .pullRequests
        case .release: .releases
        }
    }

    func applies(to repo: Repo?) -> Bool {
        switch self {
        case .repository: true
        case .pullRequest(let id), .release(let id): repo?.id == id
        }
    }
}

enum AppSheet: Identifiable, Equatable {
    case clone(initialURL: String?)
    case addRepo
    case newBranch(Repo)
    case pullBranch(Repo)
    case deleteBranch(Repo)
    case renameBranch(Repo)
    case rebaseAssistant(Repo)
    case mergeAssistant(Repo)
    case stash(Repo)
    case cherryPick(Repo)
    case branchSwitch(String, Repo)
    
    var id: String {
        switch self {
        case .clone: return "clone"
        case .addRepo: return "addRepo"
        case .newBranch(let repo): return "newBranch-\(repo.id)"
        case .pullBranch(let repo): return "pullBranch-\(repo.id)"
        case .deleteBranch(let repo): return "deleteBranch-\(repo.id)"
        case .renameBranch(let repo): return "renameBranch-\(repo.id)"
        case .rebaseAssistant(let repo): return "rebaseAssistant-\(repo.id)"
        case .mergeAssistant(let repo): return "mergeAssistant-\(repo.id)"
        case .stash(let repo): return "stash-\(repo.id)"
        case .cherryPick(let repo): return "cherryPick-\(repo.id)"
        case .branchSwitch(let branch, let repo): return "branchSwitch-\(repo.id)-\(branch)"
        }
    }
}

@Observable
final class AppCoordinator {
    var activeSheet: AppSheet? = nil
    var repositoryToRemove: Repo?
    private(set) var creationRequest: WorkspaceCreationRequest?
    var syncError: String?
    private(set) var failedPush: FailedPush?
    private var syncing = false
    private(set) var openingRepositoryOnGitHub = false
    private(set) var reloadingLocalRepository = false

    struct FailedPush {
        let repo: Repo
        let branch: String
        let message: String
    }
    
    var viewModel: MainViewModel
    
    init(viewModel: MainViewModel = MainViewModel()) {
        self.viewModel = viewModel
    }
    
    func presentClone(initialURL: String? = nil) {
        activeSheet = .clone(initialURL: initialURL)
    }
    
    func presentAddRepo() {
        activeSheet = .addRepo
    }
    
    func presentNewBranch(for repo: Repo) {
        activeSheet = .newBranch(repo)
    }
    
    func presentPullBranch(for repo: Repo) {
        activeSheet = .pullBranch(repo)
    }
    
    func presentDeleteBranch(for repo: Repo) {
        activeSheet = .deleteBranch(repo)
    }
    
    func renameBranch(for repo: Repo) {
        activeSheet = .renameBranch(repo)
    }
    
    func presentRebaseAssistant(for repo: Repo) {
        activeSheet = .rebaseAssistant(repo)
    }
    
    func presentMergeAssistant(for repo: Repo) {
        activeSheet = .mergeAssistant(repo)
    }
    
    func presentStash(for repo: Repo) {
        activeSheet = .stash(repo)
    }
    
    func presentCherryPick(for repo: Repo) {
        activeSheet = .cherryPick(repo)
    }

    func presentBranchSwitch(branch: String, for repo: Repo) {
        activeSheet = .branchSwitch(branch, repo)
    }
    
    func dismissSheet() {
        activeSheet = nil
    }

    var canUseWindowCommands: Bool {
        canInteractWithWorkspace && failedPush == nil && repositoryToRemove == nil
    }

    private var canInteractWithWorkspace: Bool {
        activeSheet == nil && !syncing && !reloadingLocalRepository && !viewModel.isLoading
    }

    var canUseBranchCommands: Bool {
        guard canUseWindowCommands, let repo = viewModel.selectedRepo, viewModel.loadedRepositoryID == repo.id else { return false }
        return !viewModel.currentBranch.isEmpty && !viewModel.rebaseState.inProgress && !viewModel.mergeState.inProgress && !viewModel.isCherryPicking
    }

    func showSection(_ section: RepoSection) {
        creationRequest = nil
        viewModel.activeSection = section
        if section == .history { viewModel.historyBranch = nil }
        if section.group == .git, let repo = viewModel.selectedRepo {
            Task {
                guard viewModel.selectedRepo?.id == repo.id, viewModel.activeSection == section else { return }
                await viewModel.loadRepositoryData(for: repo)
            }
        }
    }

    func selectRepository(_ repo: Repo) {
        guard viewModel.store.repos.contains(repo) else { return }
        creationRequest = nil
        viewModel.selectedRepo = repo
        if !viewModel.activeSection.requiresLocalRepository { showSection(.changes) }
    }

    func requestCreation(_ request: WorkspaceCreationRequest) {
        guard canUseWindowCommands, request.applies(to: viewModel.selectedRepo), creationRequest != request else { return }
        if viewModel.activeSection != request.section { showSection(request.section) }
        creationRequest = request
    }

    func clearCreationRequest(_ request: WorkspaceCreationRequest) {
        if creationRequest == request { creationRequest = nil }
    }

    func discardStaleCreationRequest() {
        guard let request = creationRequest else { return }
        if request.section != viewModel.activeSection || !request.applies(to: viewModel.selectedRepo) { creationRequest = nil }
    }

    func showInFinder(_ repo: Repo) {
        NSWorkspace.shared.open(URL(fileURLWithPath: repo.path, isDirectory: true))
    }

    func confirmRepositoryRemoval(_ repo: Repo) {
        guard canUseWindowCommands, viewModel.store.repos.contains(repo) else { return }
        repositoryToRemove = repo
    }

    func openRepositoryOnGitHub() {
        guard canUseWindowCommands, !openingRepositoryOnGitHub, let repo = viewModel.selectedRepo else { return }
        openingRepositoryOnGitHub = true
        syncError = nil

        Task {
            defer { openingRepositoryOnGitHub = false }
            do {
                let repository = try await GitHubCLIService().pullRequestRepository(in: repo.path)
                guard viewModel.selectedRepo?.id == repo.id else { return }
                guard let scheme = repository.url.scheme, ["https", "http"].contains(scheme),
                      NSWorkspace.shared.open(repository.url) else {
                    syncError = "Couldn’t open the repository on GitHub."
                    return
                }
            } catch {
                if viewModel.selectedRepo?.id == repo.id { syncError = error.localizedDescription }
            }
        }
    }

    func copyBranchName(for repo: Repo) {
        let branch = viewModel.loadedRepositoryID == repo.id ? viewModel.currentBranch : repo.currentBranch
        guard !branch.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(branch, forType: .string)
    }

    func createBranchFromCurrent() {
        guard canUseBranchCommands, let repo = viewModel.selectedRepo else { return }
        viewModel.selectedBranchForAction = nil
        viewModel.isRemoteBranchAction = false
        presentNewBranch(for: repo)
    }

    func renameCurrentBranch() {
        guard canUseBranchCommands, let repo = viewModel.selectedRepo else { return }
        viewModel.selectedBranchForAction = viewModel.currentBranch
        viewModel.isRemoteBranchAction = false
        renameBranch(for: repo)
    }

    func mergeOrRebase(from branch: String) {
        guard canChooseLocalBranch(branch), let repo = viewModel.selectedRepo else { return }
        viewModel.selectedBranchForAction = branch
        viewModel.isRemoteBranchAction = false
        presentPullBranch(for: repo)
    }

    func switchLocalBranch(to branch: String) {
        guard canChooseLocalBranch(branch), let repo = viewModel.selectedRepo else { return }
        syncing = true
        syncError = nil
        Task {
            defer { syncing = false }
            guard viewModel.selectedRepo?.id == repo.id else { return }
            do {
                let needsConfirmation = try await viewModel.requestBranchSwitch(branch: branch, at: repo)
                if needsConfirmation, viewModel.selectedRepo?.id == repo.id { presentBranchSwitch(branch: branch, for: repo) }
            } catch {
                if viewModel.selectedRepo?.id == repo.id { syncError = error.localizedDescription }
            }
        }
    }

    private func canChooseLocalBranch(_ branch: String) -> Bool {
        canUseBranchCommands && branch != viewModel.currentBranch && viewModel.localBranches.contains(branch)
    }

    func canSync(_ operation: RepositorySyncOperation) -> Bool {
        guard canReloadLocalRepository else { return false }
        switch operation {
        case .pull: return viewModel.loadedRepositoryID == viewModel.selectedRepo?.id && !viewModel.currentBranch.isEmpty && viewModel.hasUpstream
        case .push: return viewModel.loadedRepositoryID == viewModel.selectedRepo?.id && !viewModel.currentBranch.isEmpty
        case .fetch: return !viewModel.isBackgroundFetching
        }
    }

    var canReloadLocalRepository: Bool {
        viewModel.selectedRepo != nil && canInteractWithWorkspace
    }

    func reloadLocalRepository() {
        Task { await reloadLocalRepositoryData() }
    }

    func reloadLocalRepositoryData() async {
        guard canReloadLocalRepository, let repo = viewModel.selectedRepo else { return }
        reloadingLocalRepository = true
        defer { reloadingLocalRepository = false }
        await viewModel.loadRepositoryData(for: repo)
    }

    func sync(_ operation: RepositorySyncOperation) {
        guard canSync(operation), let repo = viewModel.selectedRepo else { return }
        let branch = viewModel.currentBranch
        syncing = true
        syncError = nil

        Task {
            defer { syncing = false }
            guard viewModel.selectedRepo?.id == repo.id else { return }
            if operation != .fetch, !(await confirmBranch(branch, at: repo)) { return }
            do {
                switch operation {
                case .pull: try await viewModel.pull(at: repo)
                case .push: try await viewModel.push(at: repo)
                case .fetch: try await viewModel.fetch(at: repo)
                }
            } catch {
                if operation == .push, viewModel.selectedRepo?.id == repo.id {
                    failedPush = FailedPush(repo: repo, branch: branch, message: error.localizedDescription)
                } else {
                    syncError = error.localizedDescription
                }
            }
        }
    }

    func clearFailedPush() { failedPush = nil }

    func forcePush(_ failure: FailedPush) {
        guard canSync(.push), viewModel.selectedRepo?.id == failure.repo.id, viewModel.currentBranch == failure.branch else {
            syncError = failure.message
            return
        }
        syncing = true
        Task {
            defer { syncing = false }
            guard await confirmBranch(failure.branch, at: failure.repo) else { return }
            do {
                try await viewModel.forcePush(at: failure.repo)
            } catch {
                syncError = error.localizedDescription
            }
        }
    }

    private func confirmBranch(_ expectedBranch: String, at repo: Repo) async -> Bool {
        let current = try? await viewModel.service.getCurrentBranch(at: repo.path)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard viewModel.selectedRepo?.id == repo.id else { return false }
        guard current == expectedBranch, viewModel.currentBranch == expectedBranch else {
            syncError = "The current branch couldn’t be confirmed. Reload the repository and try again."
            return false
        }
        return true
    }
}
