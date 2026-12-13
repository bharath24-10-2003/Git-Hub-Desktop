//
//  BodyView.swift
//  Git Hub Desktop
//
//  Created by Bharath on 26/04/26.
//

import SwiftUI

struct BodyView: View {
    
    let repo: Repo?
    @Binding var section: RepoSection
    let viewModel: MainViewModel
    let coordinator: AppCoordinator
    
    var body: some View {
        Group {
            switch (section, repo) {
            case (.repositories, _):
                GitHubRepositoriesView(coordinator: coordinator)
            case (.notifications, _):
                GitHubNotificationsView()
            case (.changes, let repo?):
                ChangesView(repo: repo, viewModel: viewModel, coordinator: coordinator)
                    .id(repo.id)
                    .reloadCommand(enabled: coordinator.canReloadLocalRepository, action: coordinator.reloadLocalRepository)
            case (.history, let repo?):
                HistoryView(repo: repo, viewModel: viewModel, coordinator: coordinator)
                    .id(repo.id)
            case (.branches, let repo?):
                BranchesView(repo: repo, viewModel: viewModel, selectedSection: $section, coordinator: coordinator)
                    .id(repo.id)
                    .reloadCommand(enabled: coordinator.canReloadLocalRepository, action: coordinator.reloadLocalRepository)
            case (.stashes, let repo?):
                StashesView(repo: repo, viewModel: viewModel, coordinator: coordinator)
                    .id(repo.id)
            case (.releases, let repo?):
                GitHubReleasesView(repo: repo, coordinator: coordinator)
                    .id(repo.id)
            case (.pullRequests, let repo?):
                GitHubPullRequestsView(
                    repo: repo,
                    currentBranch: viewModel.loadedRepositoryID == repo.id ? viewModel.currentBranch : repo.currentBranch,
                    remoteBranches: viewModel.loadedRepositoryID == repo.id ? viewModel.remoteBranches : [],
                    coordinator: coordinator
                )
                .id(repo.path)
            case (_, nil):
                VStack(spacing: 20) {
                    Image(systemName: "folder.badge.questionmark")
                        .appFont(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Select or Add a Repository")
                        .appFont(.title2)
                        .bold()
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
