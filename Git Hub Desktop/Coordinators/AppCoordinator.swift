//
//  AppCoordinator.swift
//  Git Hub Desktop
//
//  Created by Bharath on 19/06/26.
//

import Foundation
import SwiftUI

enum RepositorySyncOperation {
    case pull, push, fetch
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
    var syncError: String?
    private(set) var failedPush: FailedPush?
    private var syncing = false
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

    func canSync(_ operation: RepositorySyncOperation) -> Bool {
        guard canReloadLocalRepository else { return false }
        switch operation {
        case .pull: return !viewModel.currentBranch.isEmpty && viewModel.hasUpstream
        case .push: return !viewModel.currentBranch.isEmpty
        case .fetch: return !viewModel.isBackgroundFetching
        }
    }

    var canReloadLocalRepository: Bool {
        viewModel.selectedRepo != nil && activeSheet == nil && !syncing && !reloadingLocalRepository && !viewModel.isLoading
    }

    func reloadLocalRepository() {
        guard canReloadLocalRepository, let repo = viewModel.selectedRepo else { return }
        reloadingLocalRepository = true
        Task {
            defer { reloadingLocalRepository = false }
            guard viewModel.selectedRepo?.id == repo.id else { return }
            await viewModel.loadRepositoryData(for: repo)
        }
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
