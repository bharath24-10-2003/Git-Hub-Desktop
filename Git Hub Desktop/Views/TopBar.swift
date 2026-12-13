//
//  TopBar.swift
//  Git Hub Desktop
//
//  Created by Bharath on 26/04/26.
//

import AppKit
import SwiftUI

struct TopBar: View {

    let repo: Repo?
    let viewModel: MainViewModel
    let coordinator: AppCoordinator
    
    @State private var showingBackgroundFetchFailure = false

    var body: some View {
        if let repo = repo {
            VStack(spacing: 8) {
                HStack (alignment: .center){
                    Text(repo.name)
                        .appFont(size: 18, weight: .semibold)
                    Text("/")
                        .appFont(size: 14, weight: .light)
                        .opacity(0.5)
                    Menu {
                        ForEach(viewModel.recentLocalBranches, id: \.self) { branch in
                            Button {
                                coordinator.switchLocalBranch(to: branch)
                            } label: {
                                HStack {
                                    Text(branch)
                                        .appFont(.subheadline)
                                    if branch == (viewModel.currentBranch.isEmpty ? repo.currentBranch : viewModel.currentBranch) {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Image(systemName: "arrow.trianglehead.branch")
                            Text(viewModel.loadedRepositoryID == repo.id
                                ? (viewModel.currentBranch.isEmpty ? "Detached HEAD" : viewModel.currentBranch)
                                : repo.currentBranch)
                                .appFont(.subheadline)
                        }
                    }
                    .disabled(!coordinator.canUseBranchCommands)
                    Button {
                        coordinator.copyBranchName(for: repo)
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .buttonStyle(.plain)
                    .help("Copy branch name")
                    .accessibilityLabel("Copy branch name")
                    Spacer()
                    
                    HStack(spacing: 4) {
                        if viewModel.isBackgroundFetching || coordinator.reloadingLocalRepository {
                            ProgressView()
                                .controlSize(.small)
                        } else if viewModel.lastFetchFailure != nil {
                            Button {
                                showingBackgroundFetchFailure = true
                            } label: {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                            .help("Background fetch failed")
                            .accessibilityLabel("Background fetch error")
                        }
                        
                        BaseButton(title: "Fetch", image: Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90"),imageSize: CGSize(width: 19, height: 16)) {
                            coordinator.sync(.fetch)
                        }
                        .disabled(!coordinator.canSync(.fetch))
                    }
                    
                    BaseButton(title: "Pull" + (viewModel.behindCommits.flatMap { $0 > 0 ? " ↓\($0)" : nil } ?? ""), image: Image(.pull)) {
                        coordinator.sync(.pull)
                    }
                    .disabled(!coordinator.canSync(.pull))
                    ProminentBaseButton(title: (viewModel.hasUpstream == false ? "Publish branch" : "Push") + (viewModel.unPushedCommits.flatMap { $0 > 0 ? " (\($0))" : nil } ?? ""), image: Image(.push), keyboardShortcut: nil) {
                        coordinator.sync(.push)
                    }
                    .disabled(!coordinator.canSync(.push))
                }
                
                if showingBackgroundFetchFailure, let failure = viewModel.lastFetchFailure {
                    ErrorBannerView(failure: failure) {
                        showingBackgroundFetchFailure = false
                    }
                }
            }
            .onChange(of: repo.id) { showingBackgroundFetchFailure = false }
            .onChange(of: viewModel.lastFetchFailure == nil) { _, cleared in
                if cleared { showingBackgroundFetchFailure = false }
            }
        } else {
            HStack (alignment: .center){
                Text("Clone or Choose a repository")
                    .appFont(size: 18, weight: .semibold)
                Spacer()
                BaseButton(title: "Clone a Repo") {
                    coordinator.presentClone()
                }
                BaseButton(title: "Add Local Repo") {
                    coordinator.presentAddRepo()
                }
            }
        }
    }
}
