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
    
    @State private var error: String?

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
                                Task {
                                    do {
                                        if try await viewModel.requestBranchSwitch(branch: branch, at: repo) {
                                            coordinator.presentBranchSwitch(branch: branch, for: repo)
                                        }
                                    } catch {
                                        self.error = error.localizedDescription
                                    }
                                }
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
                            Text(viewModel.currentBranch.isEmpty ? repo.currentBranch : viewModel.currentBranch)
                                .appFont(.subheadline)
                        }
                    }
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(
                            viewModel.currentBranch.isEmpty ? repo.currentBranch : viewModel.currentBranch,
                            forType: .string
                        )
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
                        } else if viewModel.lastFetchError != nil {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .onTapGesture {
                                    viewModel.lastDetailedError = viewModel.lastFetchError
                                    self.error = "Background fetch failed."
                                }
                        }
                        
                        BaseButton(title: "Fetch", image: Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90"),imageSize: CGSize(width: 19, height: 16)) {
                            coordinator.sync(.fetch)
                        }
                        .disabled(!coordinator.canSync(.fetch))
                    }
                    
                    BaseButton(title: "Pull" + (viewModel.behindCommits > 0 ? " ↓\(viewModel.behindCommits)" : ""), image: Image(.pull)) {
                        coordinator.sync(.pull)
                    }
                    .disabled(!coordinator.canSync(.pull))
                    ProminentBaseButton(title: (!viewModel.hasUpstream ? "Publish branch" : "Push") + (viewModel.unPushedCommits != 0 ? " (\(viewModel.unPushedCommits))" : ""), image: Image(.push), keyboardShortcut: nil) {
                        coordinator.sync(.push)
                    }
                    .disabled(!coordinator.canSync(.push))
                }
                
                if let error {
                    ErrorBannerView(message: error, detailedError: viewModel.lastDetailedError) {
                        self.error = nil
                    }
                }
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
