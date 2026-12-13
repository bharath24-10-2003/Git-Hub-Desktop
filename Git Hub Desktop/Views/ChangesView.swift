//
//  ChangesView.swift
//  Git Hub Desktop
//
//  Created by Bharath on 23/05/26.
//

import SwiftUI

struct ChangesView: View {

    let repo: Repo
    let viewModel: MainViewModel
    let coordinator: AppCoordinator

    private static let commitGradientColors = (0...6).map { step in
        Color(hue: Double(step % 6) / 6, saturation: 0.8, brightness: 1)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var commitMessage: String = ""
    @State private var commitMessageRequest: UUID?
    @State private var selectedFiles = Set<String>()
    @State private var error: GitFailure?
    @State private var stashMessage: String?
    @FocusState private var isListFocused: Bool

    var body: some View {
        VStack(spacing: 16) {
            if viewModel.rebaseState.inProgress {
                rebaseWarningSection
                    .padding(.top, 16)
            }
            if viewModel.mergeState.inProgress {
                mergeWarningSection
                    .padding(.top, 16)
            }
            if viewModel.isCherryPicking {
                if let error {
                    ErrorBannerView(failure: error) {
                        self.error = nil
                    }
                    .padding(.horizontal)
                    .padding(.top)
                }
                cherryPickSection
                    .padding(.top, error == nil ? 16 : 0)
            }
            if viewModel.isReverting {
                revertSection.padding(.top, 16)
            }
            if let failure = viewModel.revertFailure {
                ErrorBannerView(failure: failure) { viewModel.revertFailure = nil }
                    .padding(.horizontal)
            }
            
            if viewModel.changedFiles.isEmpty {
                if !viewModel.isCherryPicking, let error {
                    ErrorBannerView(failure: error) {
                        self.error = nil
                    }
                    .padding(.horizontal)
                }
                NoChangesView(viewModel: viewModel, repo: repo)
            } else {
                VStack {
                    if !viewModel.isReverting { commitSection }
                    if !viewModel.isCherryPicking, let error {
                        ErrorBannerView(failure: error) {
                            self.error = nil
                        }
                        .padding(.horizontal)
                    }
                    modifiedSection
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .task {
            await viewModel.loadRepositoryData(for: repo)
            isListFocused = true
        }
        .task(id: commitMessageRequest) { [commitMessageRequest] in
            if let commitMessageRequest {
                await generateCommitMessage(for: commitMessageRequest)
            }
        }
        .onChange(of: repo.id) { commitMessageRequest = nil }
    }
    
    private var diffSelection: Binding<ChangedFile.ID?> {
        Binding {
            viewModel.selectedFileForDiff?.id
        } set: { fileID in
            viewModel.selectChangedFileForDiff(fileID, at: repo)
        }
    }
    
    var cherryPickSection: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("Cherry Pick in Progress")
                    .appFont(.headline)
                    .foregroundStyle(.orange)
                Text("Resolve conflicts and stage files to continue, or abort/skip.")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            SmallButton(title: "Abort", tint: .red) {
                self.error = nil
                Task {
                    do {
                        _ = try await viewModel.cherryPickAbort(at: repo)
                    } catch {
                        self.error = GitFailure(error)
                    }
                }
            }
            SmallButton(title: "Skip", tint: .orange) {
                self.error = nil
                Task {
                    do {
                        _ = try await viewModel.cherryPickSkip(at: repo)
                    } catch {
                        self.error = GitFailure(error)
                    }
                }
            }
            SmallProminentButton(title: "Continue") {
                self.error = nil
                Task {
                    do {
                        _ = try await viewModel.cherryPickContinue(at: repo)
                    } catch {
                        self.error = GitFailure(error)
                    }
                }
            }
        }
        .padding()
        .background(Color.orange.opacity(0.1))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.5), lineWidth: 1)
        )
        .padding(.horizontal)
    }
    
    private var revertSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Revert in Progress")
                    .appFont(.headline)
                    .foregroundStyle(.orange)
                Text("Resolve and stage conflicted files, then continue or abort the revert.")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            SmallButton(title: "Abort Revert", tint: .red) {
                Task { await viewModel.finishRevert(abort: true, at: repo) }
            }
            SmallProminentButton(title: "Continue Revert") {
                Task { await viewModel.finishRevert(abort: false, at: repo) }
            }
            .disabled(viewModel.changedFiles.contains { $0.status == "Conflicted" })
        }
        .padding()
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
    }

    var rebaseWarningSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Rebase in Progress")
                        .appFont(.headline)
                }
                Text("This repository is currently in a rebasing state. Click the assistant button to resolve conflicts and continue.")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            SmallProminentButton(title: "Open Rebase Assistant") {
                coordinator.presentRebaseAssistant(for: repo)
            }
        }
        .padding()
        .background(Color.orange.opacity(0.1))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.5), lineWidth: 1)
        )
        .padding(.horizontal)
    }
    
    var mergeWarningSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Merge in Progress")
                        .appFont(.headline)
                }
                Text("This repository is currently in a merging state. Click the assistant button to resolve conflicts and continue.")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            SmallProminentButton(title: "Open Merge Assistant") {
                coordinator.presentMergeAssistant(for: repo)
            }
        }
        .padding()
        .background(Color.orange.opacity(0.1))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.orange.opacity(0.5), lineWidth: 1)
        )
        .padding(.horizontal)
    }
    
    var commitSection: some View {
        HStack {
            TitleView(title: "Uncommitted Changes", desc: "You have \(viewModel.changedFiles.count) modified files in your working directory.")
            HStack {
                TextField("Enter commit message", text: $commitMessage)
                    .textFieldStyle(.plain)
                    .appFont(size: 14, weight: .regular)
                    .padding(.leading)
                    .onSubmit {
                        performCommit()
                    }
                Group {
                    Button("Generate Commit Message", systemImage: "sparkles") {
                        error = nil
                        commitMessageRequest = UUID()
                    }
                    .symbolEffect(.bounce.up.byLayer, options: .repeat(.continuous).speed(0.5))
                    .scaleEffect(commitMessageRequest != nil ? 2 : 1)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Generate a commit message from staged changes with Apple Intelligence")
                    .animation(.bouncy(duration: 1.5), value: commitMessageRequest)
                }
                .frame(width: 24)
                SmallProminentButton(title: "Commit") {
                    performCommit()
                }
            }
            .frame(maxWidth: 500)
            .padding(6)
            .overlay {
                let border = RoundedRectangle(cornerRadius: 24)
                Group {
                    if commitMessageRequest != nil {
                        TimelineView(.animation(paused: reduceMotion)) { context in
                            let rotationDuration = 1.0
                            let elapsed = context.date.timeIntervalSinceReferenceDate
                            let progress = elapsed.truncatingRemainder(dividingBy: rotationDuration) / rotationDuration
                            border.strokeBorder(
                                AngularGradient(
                                    colors: Self.commitGradientColors,
                                    center: .center,
                                    angle: .degrees(reduceMotion ? 0 : progress * 360)
                                ),
                                lineWidth: 3
                            )
                        }
                    } else {
                        border.strokeBorder(Color.primary, lineWidth: 1)
                    }
                }
                .opacity(0.3)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }

    private func generateCommitMessage(for request: UUID) async {
        guard !Task.isCancelled, commitMessageRequest == request else { return }
        let previousMessage = commitMessage
        defer {
            if commitMessageRequest == request {
                commitMessageRequest = nil
            }
        }
        do {
            let message = try await viewModel.generateCommitMessage(at: repo)
            try Task.checkCancellation()
            guard commitMessageRequest == request, viewModel.selectedRepo?.id == repo.id,
                  commitMessage == previousMessage else { return }
            commitMessage = message
        } catch {
            guard !Task.isCancelled, commitMessageRequest == request, viewModel.selectedRepo?.id == repo.id else { return }
            self.error = GitFailure(error)
        }
    }

    private func performCommit() {
        guard !commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        commitMessageRequest = nil
        self.error = nil
        Task {
            do {
                try await viewModel.commitChanges(message: commitMessage, at: repo)
                commitMessage = ""
                selectedFiles.removeAll()
            } catch {
                self.error = GitFailure(error)
            }
        }
    }
    
    var modifiedSection: some View {
        
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Modified Changes")
                        .appFont(.title2)
                        .padding(.leading, 8)
                    Spacer()
                    SmallButton(title: "Stash") {
                        coordinator.presentStash(for: repo)
                    }
                    SmallButton(title: "Stage All") {
                        self.error = nil
                        Task {
                            do {
                                _ = try await viewModel.stageAll(at: repo)
                            } catch {
                                self.error = GitFailure(error)
                            }
                        }
                    }
                    SmallButton(title: "Stage Selected ") {
                        self.error = nil
                        Task {
                            do {
                                _ = try await viewModel.stageSelected(files: Array(selectedFiles), at: repo)
                                selectedFiles.removeAll()
                            } catch {
                                self.error = GitFailure(error)
                            }
                        }
                    }
                    if viewModel.changedFiles.contains(where: { $0.isStaged }) {
                        SmallButton(title: "Unstage All") {
                            self.error = nil
                            Task {
                                do {
                                    _ = try await viewModel.unstageAll(at: repo)
                                    selectedFiles.removeAll()
                                } catch {
                                    self.error = GitFailure(error)
                                }
                            }
                        }
                    }
                    if selectedFiles.contains(where: { path in viewModel.changedFiles.first(where: { $0.path == path })?.isStaged == true }) {
                        SmallButton(title: "Unstage Selected") {
                            self.error = nil
                            Task {
                                do {
                                    _ = try await viewModel.unstageSelected(files: Array(selectedFiles), at: repo)
                                    selectedFiles.removeAll()
                                } catch {
                                    self.error = GitFailure(error)
                                }
                            }
                        }
                    }
                    SmallButton(title: "Discard All", tint: .red) {
                        self.error = nil
                        Task {
                            do {
                                _ = try await viewModel.discardAllChanges(at: repo)
                                selectedFiles.removeAll()
                            } catch {
                                self.error = GitFailure(error)
                            }
                        }
                    }
                    SmallButton(title: "Refresh") {
                        Task {
                            await viewModel.loadRepositoryData(for: repo)
                        }
                    }
                }
                .padding(10)
                
                Divider()
                HSplitView {
                    List(viewModel.changedFiles, selection: diffSelection) { file in
                        ChangedFileRowView(
                            file: file,
                            repo: repo,
                            viewModel: viewModel,
                            isMarkedForBatchAction: Binding {
                                selectedFiles.contains(file.path)
                            } set: { isMarked in
                                if isMarked {
                                    selectedFiles.insert(file.path)
                                } else {
                                    selectedFiles.remove(file.path)
                                }
                            },
                            error: $error
                        )
                        .tag(file.id)
                        .listRowSeparator(.hidden)
                    }
                    .listStyle(.inset)
                    .alternatingRowBackgrounds(.disabled)
                    .scrollContentBackground(.hidden)
                    .focused($isListFocused)
                    .accessibilityLabel("Changed Files")
                    .pullToReload(enabled: coordinator.canReloadLocalRepository, action: coordinator.reloadLocalRepositoryData)
                    .frame(minWidth: 350, maxWidth: 500)
                    .frame(maxHeight: .infinity)
                    
                    if let selectedFile = viewModel.selectedFileForDiff {
                        // Right: Diff View
                        VStack {
                            ZStack {
                                if let failure = viewModel.diffFailure {
                                    ErrorBannerView(failure: failure)
                                        .padding()
                                        .frame(maxHeight: .infinity, alignment: .top)
                                } else if let diff = viewModel.currentDiff {
                                    DiffRendererView(
                                        diff: diff,
                                        file: selectedFile,
                                        previewURL: URL(fileURLWithPath: repo.path).appendingPathComponent(selectedFile.path)
                                    )
                                        .padding()
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                        .opacity(viewModel.isDiffLoading ? 0.45 : 1.0)
                                        .blur(radius: viewModel.isDiffLoading ? 0.8 : 0)
                                        .animation(.easeInOut, value: viewModel.isDiffLoading)
                                        .id(selectedFile.id)
                                        .transition(.asymmetric(
                                            insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)
                                        ))
                                }

                                if viewModel.isDiffLoading {
                                    ProgressView()
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .transition(.opacity)
                                }
                            }
                        }
                        .frame(minWidth: 500, maxHeight: .infinity)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else if viewModel.mergeState.inProgress {
                        ContentUnavailableView(
                            "Select a File",
                            systemImage: "doc.text.magnifyingglass",
                            description: Text("Choose a conflicted file or another changed file to view its diff.")
                        )
                        .frame(minWidth: 500, maxHeight: .infinity)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.gray.opacity(0.5), lineWidth: 1)
        }
    }
    
    private func statusColor(for status: String) -> Color {
        switch status {
        case "Untracked", "Added":
            return .green
        case "Deleted":
            return .red
        case "Renamed":
            return .purple
        default:
            return .orange
        }
    }
}

struct NoChangesView : View {
    let viewModel: MainViewModel
    let repo: Repo
    
    var body: some View {
    
        VStack {
            Image(systemName: "book.pages")
                .appFont(.largeTitle)
                .foregroundColor(.secondary)
                .padding(.bottom, 8)
            Text("No changes done yet for commit")
                .appFont(.headline)
                .foregroundColor(.secondary)
                
            SmallButton(title: "Refresh") {
                Task {
                    await viewModel.loadRepositoryData(for: repo)
                }
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        
    }
}
    
struct SmallProminentButton : View {
    
    let title: String
    let action: () -> Void
    
    var body: some View {
        Button {
            action()
        } label: {
            Text(title)
                .padding(.vertical, 3)
                .padding(.horizontal, 6)
                .appFont(size: 12, weight: .regular)
        }
        .buttonStyle(.borderedProminent)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

struct SmallButton : View {
    
    let title: String
    var tint: Color = .primary
    let action: () -> Void

    
    var body: some View {
        Button {
            action()
        } label: {
            Text(title)
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .appFont(size: 14, weight: .regular)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .tint(tint)
    }
}

struct TitleView: View {
    
    let title: String
    let desc: String
    
    var body: some View {
        VStack(alignment: .leading) {
            Text(title)
                .appFont(size: 24, weight: .semibold)
                .padding(.bottom,4)
            Text(desc)
                .appFont(size: 14, weight: .regular)
                .opacity(0.7)
        }
        .padding(.vertical, 12)
        .padding(.leading, 12)
        Spacer()
    }
}
#Preview {
    let repo = Repo.init(name: "tvOS-Beacon", path: "test", currentBranch: "main")
    ChangesView(repo: repo, viewModel: MainViewModel(), coordinator: AppCoordinator())
        .frame(width: 500)
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.gray.opacity(0.5), lineWidth: 1)
        }
        .padding()
}

struct ChangedFileRowView: View {
    let file: ChangedFile
    let repo: Repo
    let viewModel: MainViewModel
    @Binding var isMarkedForBatchAction: Bool
    @Binding var error: GitFailure?
    
    var body: some View {
        HStack(spacing: 0) {
            // Left Accent Strip
            RoundedRectangle(cornerRadius: 2)
                .fill(file.isStaged ? Color.green : Color.red)
                .frame(width: 4)
                .padding(.vertical, 6)
                .padding(.leading, 6)
            
            HStack(spacing: 12) {
                RepositoryFileIcon(path: file.path, isSelected: viewModel.selectedFileForDiff?.id == file.id)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.path.split(separator: "/").last.map(String.init) ?? file.path)
                        .appFont(.subheadline)
                        .fontWeight(.medium)
                    HStack(spacing: 6) {
                        Text(file.status)
                            .appFont(.caption)
                            .foregroundStyle(statusColor(for: file.status).opacity(0.8))
                        
                        Text(file.isStaged ? "● Staged" : "○ Unstaged")
                            .appFont(.caption2)
                            .fontWeight(.bold)
                            .foregroundStyle(file.isStaged ? Color.green : Color.red)
                    }
                }
                Spacer()
                
                if file.isStaged {
                    SmallButton(title: "Unstage") {
                        Task {
                            do {
                                _ = try await viewModel.unstage(file: file.path, at: repo)
                            } catch {
                                self.error = GitFailure(error)
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                } else {
                    SmallButton(title: "Stage", tint: .blue) {
                        Task {
                            do {
                                _ = try await viewModel.stage(file: file.path, at: repo)
                            } catch {
                                self.error = GitFailure(error)
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                }
                
                SmallButton(title: "Discard", tint: .red) {
                    self.error = nil
                    Task {
                        do {
                            _ = try await viewModel.discardChange(for: file, at: repo)
                        } catch {
                            self.error = GitFailure(error)
                        }
                    }
                }
                .buttonStyle(.bordered)

                Toggle("Include \(file.path) in batch actions", isOn: $isMarkedForBatchAction)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
        }
    }
    
    private func statusColor(for status: String) -> Color {
        switch status {
        case "Untracked", "Added":
            return .green
        case "Deleted":
            return .red
        case "Renamed":
            return .purple
        default:
            return .orange
        }
    }
}

