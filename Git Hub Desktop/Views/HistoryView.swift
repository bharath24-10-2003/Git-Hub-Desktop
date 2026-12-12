//
//  HistoryView.swift
//  Git Hub Desktop
//
//  Created by Bharath on 23/05/26.
//

import SwiftUI

struct HistoryView: View {
    
    let repo: Repo
    let viewModel: MainViewModel
    let coordinator: AppCoordinator
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var headerGeometry
    @State private var selectedCommit: Commit?
    
    var body: some View {
        NavigationStack {
            VStack {
                historyHeader(showsActions: true)
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.commits) { commit in
                            HistoryCommitView(commit: commit, repo: repo, viewModel: viewModel)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedCommit = commit
                                }
                                .padding(-10)
                        }
                        .padding()
                    }
                }
                .padding(.bottom, 14)
            }
            .navigationDestination(item: $selectedCommit) { commit in
                RepositoryDetailLayout(repo: repo, viewModel: viewModel, coordinator: coordinator) {
                    VStack {
                        historyHeader(showsActions: false)
                        CommitDiffDetailView(
                            hash: commit.id,
                            title: commit.message,
                            repo: repo,
                            viewModel: viewModel
                        )
                    }
                }
            }
        }
        .onChange(of: historyBranch) {
            selectedCommit = nil
        }
    }

    private var historyBranch: String {
        viewModel.historyBranch ?? (viewModel.currentBranch.isEmpty ? repo.currentBranch : viewModel.currentBranch)
    }

    private func historyHeader(showsActions: Bool) -> some View {
        let isShowingDiff = selectedCommit != nil
        let isActiveHeader = showsActions != isShowingDiff

        return HStack {
            VStack(alignment: .leading) {
                Text("History")
                    .appFont(size: 24, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                    .matchedGeometryEffect(
                        id: "historyTitle",
                        in: headerGeometry,
                        properties: .position,
                        anchor: .topLeading,
                        isSource: isActiveHeader
                    )
                    .padding(.bottom, 4)

                Text("All commits in \(historyBranch) branch")
                    .appFont(size: 14, weight: .regular)
                    .opacity(0.7)
                    .matchedGeometryEffect(
                        id: "historyBranchContext",
                        in: headerGeometry,
                        properties: .position,
                        anchor: .topLeading,
                        isSource: isActiveHeader
                    )
            }
            .padding(.vertical, 12)
            .padding(.leading, 12)

            Spacer()

            if showsActions {
                HStack {
                    BaseButton(title: "Cherry pick") {
                        coordinator.presentCherryPick(for: repo)
                    }
                    BaseButton(title: "Refresh") {
                        Task {
                            await viewModel.loadRepositoryData(for: repo)
                        }
                    }
                }
                .padding(.trailing, 24)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: isShowingDiff)
    }
}

struct HistoryCommitView: View {
    
    let commit: Commit
    let repo: Repo
    let viewModel: MainViewModel
    @State private var revertError: String?
    @State private var resetError: String?
    @State private var showResetModal: Bool = false
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if let url = commit.gravatarURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                        } else {
                            fallbackAvatar
                        }
                    }
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())
                } else {
                    fallbackAvatar
                }
                VStack(alignment: .leading) {
                    Text(commit.message)
                        .appFont(size: 14, weight: .semibold)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(commit.authorName)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.primary)
                                Text("•")
                                Text(commit.timeAgo)
                            }
                            .appFont(size: 11, weight: .medium)
                            .foregroundStyle(.secondary)
                            HStack(spacing: 4) {
                                Text(commit.displayDate)
                                Text("•")
                                Text(commit.displayTime)
                            }
                            .appFont(size: 10, weight: .regular)
                            .foregroundStyle(.tertiary)
                        }
                        .padding(.trailing, 24)
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(commit.id, forType: .string)
                        } label: {
                            Text (commit.shortHash)
                                .appFont(.caption)
                                .frame(width: 60)
                        }
                    }
                }
                Spacer()
                if !commit.isPushed {
                    Image(systemName: "icloud.slash.fill")
                }
                if isCurrentBranch {
                    Button {
                        self.showResetModal = true
                    } label: {
                        Text("Make Head")
                            .padding(3)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .buttonStyle(.bordered)
                }
                
                Button {
                    self.revertError = nil
                    Task {
                        do {
                            try await viewModel.revertCommit(commit.id, at: repo)
                        } catch {
                            self.revertError = error.localizedDescription
                        }
                    }
                } label: {
                    Text("Revert")
                        .padding(3)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            
            if let revertError {
                ErrorBannerView(message: revertError) {
                    self.revertError = nil
                }
                .padding(.horizontal)
                .padding(.bottom, 4)
            }
            if let resetError {
                ErrorBannerView(message: resetError) {
                    self.resetError = nil
                }
                .padding(.horizontal)
                .padding(.bottom, 4)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.gray, lineWidth: 1)
                .opacity(0.2)
        }
        .sheet(isPresented: $showResetModal) {
            resetModal
        }
    }
    
    private var isCurrentBranch: Bool {
        return (viewModel.historyBranch == nil) || (viewModel.historyBranch == viewModel.currentBranch)
    }
    
    private var resetModal: some View {
        VStack(alignment: .leading, spacing: 20) {
            ModalDescription(title: "Reset Commit", description: "Choose how you want to reset to commit \(commit.shortHash)")
                .padding()
            
            Divider()
            
            HStack(alignment: .bottom) {
                
                Spacer()
                
                BaseButton(title: "Soft Reset") {
                    self.resetError = nil
                    Task {
                        do {
                            try await viewModel.resetCommit(commit.id, hard: false, at: repo)
                            showResetModal = false
                        } catch {
                            self.resetError = error.localizedDescription
                            showResetModal = false
                        }
                    }
                }
                
                BaseButton(title: "Hard Reset") {
                    self.resetError = nil
                    Task {
                        do {
                            try await viewModel.resetCommit(commit.id, hard: true, at: repo)
                            showResetModal = false
                        } catch {
                            self.resetError = error.localizedDescription
                            showResetModal = false
                        }
                    }
                }
                
                BaseButton(title: "Cancel") {
                    showResetModal = false
                    resetError = nil
                }
            }
            .padding()
        }
    }
    
    private var fallbackAvatar: some View {
        Text(authorInitial)
            .frame(width: 44, height: 44)
            .appFont(size: 18, weight: .bold, design: .rounded)
            .background(Circle().opacity(0.15))
            .clipShape(Circle())
    }
    
    private var authorInitial: String {
        let parts = commit.author.split(separator: "<")
        if parts.count > 0, let firstChar = parts[0].trimmingCharacters(in: .whitespaces).first {
            return String(firstChar).uppercased()
        }
        return "?"
    }
}
