//
//  ContentView.swift
//  Git Hub Desktop
//
//  Created by Bharath on 25/04/26.
//

import SwiftUI
import Combine

struct ContentView: View {

    @Bindable var coordinator: AppCoordinator
    @State private var pullRequestCreation: PullRequestCreation?
    @Environment(\.scenePhase) private var scenePhase
    let backgroundFetchTimer = Timer.publish(every: 300, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            NavigationSplitView {
                Sidebar(
                    selectedRepo: $coordinator.viewModel.selectedRepo,
                    selectedSection: $coordinator.viewModel.activeSection,
                    repos: coordinator.viewModel.store.repos,
                    viewModel: coordinator.viewModel,
                    coordinator: coordinator
                )
            } detail: {
                RepositoryDetailLayout(
                    repo: coordinator.viewModel.selectedRepo,
                    viewModel: coordinator.viewModel,
                    coordinator: coordinator
                ) {
                    BodyView(
                        repo: coordinator.viewModel.selectedRepo,
                        section: $coordinator.viewModel.activeSection,
                        viewModel: coordinator.viewModel,
                        coordinator: coordinator,
                        presentPullRequestCreation: presentPullRequestCreation
                    )
                }
            }
            .opacity(pullRequestCreation == nil ? 1 : 0)
            .allowsHitTesting(pullRequestCreation == nil)
            .disabled(pullRequestCreation != nil)
            .accessibilityHidden(pullRequestCreation != nil)

            if let creation = pullRequestCreation {
                PullRequestForm(
                    mode: .create,
                    repository: creation.service.repository.nameWithOwner,
                    head: creation.head,
                    base: creation.service.repository.defaultBranchRef?.name ?? "",
                    branches: creation.branches,
                    onDismiss: { pullRequestCreation = nil }
                ) { title, description, base, head, draft in
                    let number = try await creation.service.create(title: title, body: description, base: base, head: head, draft: draft)
                    await creation.onCreated(number)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar(removing: .sidebarToggle)
            }
        }
        .sheet(item: $coordinator.activeSheet) { sheet in
            switch sheet {
            case .clone:
                CloneModal(viewModel: coordinator.viewModel, coordinator: coordinator)
            case .addRepo:
                AddRepoModal(viewModel: coordinator.viewModel, coordinator: coordinator)
            case .newBranch(let repo):
                NewBranchModal(repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            case .pullBranch(let repo):
                PullBranchModal(repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            case .deleteBranch(let repo):
                DeleteBranchModal(repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            case .renameBranch(let repo):
                RenameBranchModal(repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            case .rebaseAssistant(let repo):
                RebaseAssistantModal(repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            case .mergeAssistant(let repo):
                MergeAssistantModal(repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            case .stash(let repo):
                StashModal(viewModel: coordinator.viewModel, repo: repo, onDismiss: {
                    coordinator.dismissSheet()
                })
            case .cherryPick(let repo):
                HistoryCherryPickModal(viewModel: coordinator.viewModel, repo: repo, coordinator: coordinator)
            case .branchSwitch(let branch, let repo):
                BranchSwitchConfirmationModal(branch: branch, repo: repo, viewModel: coordinator.viewModel, coordinator: coordinator)
            }
        }
        .sheet(isPresented: $coordinator.viewModel.isLoading) {
            if coordinator.viewModel.useRichLog {
                GitCommandLogView(viewModel: coordinator.viewModel.commandLogViewModel, isPresented: $coordinator.viewModel.isLoading)
            } else {
                LoadingView(loadingMessage: coordinator.viewModel.loadingMessage, isLoading: coordinator.viewModel.isLoading)
            }
        }
        .dialogIcon(Image(.branch))
        .onChange(of: coordinator.viewModel.selectedRepo) {
            coordinator.viewModel.historyBranch = nil
            coordinator.viewModel.activeSection = .changes
            if let repo = coordinator.viewModel.selectedRepo {
                Task {
                    await coordinator.viewModel.loadRepositoryData(for: repo)
                    if coordinator.viewModel.rebaseState.inProgress {
                        coordinator.presentRebaseAssistant(for: repo)
                    } else if coordinator.viewModel.mergeState.inProgress {
                        coordinator.presentMergeAssistant(for: repo)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(
              for: NSApplication.didBecomeActiveNotification
          )) { _ in
              if let repo = coordinator.viewModel.selectedRepo {
                  Task {
                      await coordinator.viewModel.loadRepositoryData(for: repo)
                      _ = await coordinator.viewModel.backgroundFetch(at: repo)
                  }
              }
          }
          .task {
            if let repo = coordinator.viewModel.selectedRepo {
                await coordinator.viewModel.loadRepositoryData(for: repo)
                if coordinator.viewModel.rebaseState.inProgress {
                    coordinator.presentRebaseAssistant(for: repo)
                } else if coordinator.viewModel.mergeState.inProgress {
                    coordinator.presentMergeAssistant(for: repo)
                }
            }
        }
        .onChange(of: coordinator.viewModel.rebaseState.inProgress) { _, newValue in
            if !newValue, let repo = coordinator.viewModel.selectedRepo, coordinator.activeSheet == .rebaseAssistant(repo) {
                coordinator.dismissSheet()
            }
        }
        .onChange(of: coordinator.viewModel.mergeState.inProgress) { _, newValue in
            if !newValue, let repo = coordinator.viewModel.selectedRepo, coordinator.activeSheet == .mergeAssistant(repo) {
                coordinator.dismissSheet()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                if let repo = coordinator.viewModel.selectedRepo {
                    Task {
                        await coordinator.viewModel.loadRepositoryData(for: repo)
                        _ = await coordinator.viewModel.backgroundFetch(at: repo)
                    }
                }
            }
        }
        .onReceive(backgroundFetchTimer) { _ in
            if scenePhase == .active {
                if let repo = coordinator.viewModel.selectedRepo {
                    Task {
                        _ = await coordinator.viewModel.backgroundFetch(at: repo)
                    }
                }
            }
        }
    }

    private func presentPullRequestCreation(_ creation: PullRequestCreation) {
        guard pullRequestCreation == nil else { return }
        pullRequestCreation = creation
    }
}

struct RepositoryDetailLayout<Content: View>: View {
    let repo: Repo?
    let viewModel: MainViewModel
    let coordinator: AppCoordinator
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            TopBar(repo: repo, viewModel: viewModel, coordinator: coordinator)

            Divider()
                .padding(.vertical)

            content
        }
        .padding()
    }
}
