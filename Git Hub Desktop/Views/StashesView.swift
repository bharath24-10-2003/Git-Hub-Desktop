//
//  StashesView.swift
//  Git Hub Desktop
//
//  Created by Bharath on 15/06/26.
//

import SwiftUI

struct StashesView: View {
    
    let repo: Repo
    let viewModel: MainViewModel
    let coordinator: AppCoordinator
    
    @State var error: GitFailure? = nil
    @State private var selectedStash: GitStash?
    
    var body: some View {
        RepositoryPageStack(selection: $selectedStash, title: \.message) {
            VStack {
                HStack {
                    TitleView(title: "Stash", desc: "All Stashes in the repository is shown here. Apply, discard or restore the stash to the current branch.")
                }

                if let error {
                    ErrorBannerView(failure: error) {
                        self.error = nil
                    }
                    .padding(.horizontal)
                }

                if !viewModel.stashes.isEmpty {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(viewModel.stashes) { stash in
                                SingleStashView(stash: stash, applyStash: {
                                    error = nil
                                    Task {
                                        do {
                                            try await viewModel.applyStash(at: repo, commit: stash.commit)
                                        } catch {
                                            self.error = GitFailure(error)
                                        }
                                    }
                                }, popStash: {
                                    error = nil
                                    Task {
                                        do {
                                            try await viewModel.popStash(at: repo, commit: stash.commit)
                                        } catch {
                                            self.error = GitFailure(error)
                                        }
                                    }
                                }, deleteStash: {
                                    error = nil
                                    Task {
                                        do {
                                            try await viewModel.dropStash(at: repo, commit: stash.commit)
                                        } catch {
                                            self.error = GitFailure(error)
                                        }
                                    }
                                })
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    selectedStash = stash
                                }
                                .padding(-10)
                            }
                            .padding()
                        }
                    }
                    .pullToReload(enabled: coordinator.canReloadLocalRepository && selectedStash == nil, action: coordinator.reloadLocalRepositoryData)
                    .padding(.bottom, 14)
                } else {
                    NoStashView()
                }
            }
            .reloadCommand(enabled: coordinator.canReloadLocalRepository && selectedStash == nil, action: coordinator.reloadLocalRepository)
        } detail: { stash in
            CommitDiffDetailView(hash: stash.commit, isStash: true, repo: repo, viewModel: viewModel)
        }
    }
}

struct SingleStashView: View {

    enum StashAction: Identifiable {
        case apply
        case pop
        case delete
        
        var id: Self { self }
        
        var title: String {
            switch self {
            case .apply: return "Apply Stash"
            case .pop: return "Pop Stash"
            case .delete: return "Delete Stash"
            }
        }
        
        var message: String {
            switch self {
            case .apply: return "Are you sure you want to apply the changes from this stash to your working directory?"
            case .pop: return "Are you sure you want to pop this stash? This will apply the changes to your working directory and remove the stash permanently from your list."
            case .delete: return "Are you sure you want to delete this stash? This action cannot be undone."
            }
        }
        
        var buttonText: String {
            switch self {
            case .apply: return "Apply"
            case .pop: return "Pop"
            case .delete: return "Delete"
            }
        }
        
        var role: ButtonRole? {
            switch self {
            case .delete: return .destructive
            default: return nil
            }
        }
    }

    let stash: GitStash

    @State var applyStash: () -> Void
    @State var popStash: () -> Void
    @State var deleteStash: () -> Void
    @State private var pendingAction: StashAction? = nil
    @State private var showAlert = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {

                Text(stashIndex)
                    .frame(width: 44, height: 44)
                    .appFont(.title3, weight: .bold, design: .rounded)
                    .background(Circle().opacity(0.15))

                VStack(alignment: .leading, spacing: 4) {

                    Text(stash.message)
                        .appFont(.headline)
                        .lineLimit(2)

                    HStack(spacing: 8) {

                        Text(stash.branch)
                            .appFont(.caption)
                            .foregroundStyle(.secondary)

                        Text("•")
                            .foregroundStyle(.secondary)

                        Text(stash.type)
                            .appFont(.caption)
                            .foregroundStyle(stash.type == "WIP on" ? .orange : .blue)
                    }
                }

                Spacer()

                HStack(spacing: 8) {

                    Button {
                        pendingAction = .apply
                        showAlert = true
                    } label: {
                        Text("Apply")
                            .padding(3)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .buttonStyle(.borderedProminent)

                    Button {
                        pendingAction = .pop
                        showAlert = true
                    } label: {
                        Text("Pop")
                            .padding(3)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .buttonStyle(.bordered)
                    
                    Button {
                        pendingAction = .delete
                        showAlert = true
                    } label: {
                        Text("Delete")
                            .padding(3)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

        }
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.gray, lineWidth: 1)
                .opacity(0.2)
        }
        .alert(
            pendingAction?.title ?? "",
            isPresented: $showAlert,
            presenting: pendingAction
        ) { action in
            Button(action.buttonText, role: action.role) {
                switch action {
                case .apply: applyStash()
                case .pop: popStash()
                case .delete: deleteStash()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { action in
            Text(action.message)
        }
    }

    private var stashIndex: String {
        stash.selector
            .replacingOccurrences(of: "stash@{", with: "")
            .replacingOccurrences(of: "}", with: "")
    }
}

struct NoStashView : View {
    var body: some View {
    
        VStack {
            Image(systemName: "xmark.bin")
                .appFont(.largeTitle)
                .foregroundColor(.secondary)
                .padding(.bottom, 8)
            Text("No stashes found in this Repository")
                .appFont(.headline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        
    }
}

#Preview {
    StashesView(repo: Repo(name: "tvOS-App", path: "/Users/bharath/Documents/Projects/tvOS-App", currentBranch: "develop"), viewModel: MainViewModel(), coordinator: AppCoordinator())
}
