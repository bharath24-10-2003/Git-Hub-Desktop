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
    @Environment(\.scenePhase) private var scenePhase
    @State private var columnVisibility = NavigationSplitViewVisibility.automatic
    let backgroundFetchTimer = Timer.publish(every: 300, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            Sidebar(
                selectedRepo: coordinator.viewModel.selectedRepo,
                selectedSection: coordinator.viewModel.activeSection,
                repos: coordinator.viewModel.store.repos,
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
                    coordinator: coordinator
                )
            }
        }
        .focusedSceneValue(\.workspaceCoordinator, coordinator)
        .focusedSceneValue(\.workspaceSidebar, SidebarMenuAction(isVisible: columnVisibility != .detailOnly) {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
        })
        .sheet(item: $coordinator.activeSheet) { sheet in
            switch sheet {
            case .clone(let initialURL):
                CloneModal(viewModel: coordinator.viewModel, coordinator: coordinator, initialURL: initialURL)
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
        .confirmationDialog(
            "Remove Repository from App?",
            isPresented: Binding(
                get: { coordinator.repositoryToRemove != nil },
                set: { if !$0 { coordinator.repositoryToRemove = nil } }
            ),
            titleVisibility: .visible,
            presenting: coordinator.repositoryToRemove
        ) { repo in
            Button("Remove from App", role: .destructive) { coordinator.viewModel.removeRepository(repo) }
            Button("Cancel", role: .cancel) {}
        } message: { repo in
            Text("Remove \(repo.name) from your local repository list?")
        }
        .dialogIcon(Image(.branch))
        .onChange(of: coordinator.viewModel.selectedRepo) {
            coordinator.clearFailedPush()
            coordinator.syncError = nil
            coordinator.viewModel.historyBranch = nil
            coordinator.viewModel.activeSection = .changes
            coordinator.discardStaleCreationRequest()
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
        .onChange(of: coordinator.viewModel.activeSection) { coordinator.discardStaleCreationRequest() }
        .onReceive(NotificationCenter.default.publisher(
              for: NSApplication.didBecomeActiveNotification
          )) { _ in
              if let repo = coordinator.viewModel.selectedRepo {
                  Task {
                      await coordinator.viewModel.loadRepositoryData(for: repo)
                      await coordinator.viewModel.backgroundFetch(at: repo)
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
                        await coordinator.viewModel.backgroundFetch(at: repo)
                    }
                }
            }
        }
        .onReceive(backgroundFetchTimer) { _ in
            if scenePhase == .active, coordinator.canSync(.fetch) {
                if let repo = coordinator.viewModel.selectedRepo {
                    Task {
                        await coordinator.viewModel.backgroundFetch(at: repo)
                    }
                }
            }
        }
    }
}

struct RepositoryDetailLayout<Content: View>: View {
    let repo: Repo?
    let viewModel: MainViewModel
    let coordinator: AppCoordinator
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.activeSection.requiresLocalRepository {
                TopBar(repo: repo, viewModel: viewModel, coordinator: coordinator)
                Divider().padding(.vertical)
            }

            if let failedPush = coordinator.failedPush, failedPush.repositoryID == repo?.id {
                let failure = failedPush.failure
                ErrorBannerView(
                    message: failure.localizedDescription,
                    detailedError: failure.result,
                    recovery: failure.remoteToFetch.map { _ in
                        ("Fetch Remote", coordinator.canSync(.fetch), coordinator.fetchAfterFailedPush)
                    }
                ) {
                    coordinator.clearFailedPush()
                }
                .padding(.bottom, 8)
            } else if let failure = coordinator.syncError {
                ErrorBannerView(failure: failure) {
                    coordinator.syncError = nil
                }
                .padding(.bottom, 8)
            }
            if let failure = viewModel.repositoryFailure, viewModel.activeSection.requiresLocalRepository {
                ErrorBannerView(failure: failure, recovery: (
                    "Reload", coordinator.canReloadLocalRepository, coordinator.reloadLocalRepository
                ))
                .padding(.bottom, 8)
            }

            content
        }
        .padding()
    }
}
