//
//  CommitDiffDetailView.swift
//  Git Hub Desktop
//
//  Created by Bharath on 17/06/26.
//

import SwiftUI

struct CommitDiffDetailView: View {
    let hash: String
    let repo: Repo
    let viewModel: MainViewModel

    private enum DiffState {
        case pending
        case loaded(fileID: ChangedFile.ID, diff: FileDiff, previewURL: URL?)
        case failed(fileID: ChangedFile.ID, message: String)
    }

    @State private var changedFiles: [ChangedFile] = []
    @State private var selectedFileID: ChangedFile.ID?
    @State private var isLoadingFiles = true
    @State private var fileLoadError: String?
    @State private var diffState = DiffState.pending
    @FocusState private var isListFocused: Bool

    private var selectedFile: ChangedFile? {
        changedFiles.first { $0.id == selectedFileID }
    }

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: 20, style: .continuous)

        HSplitView {
            filePane
                .frame(minWidth: 168, idealWidth: 240, maxWidth: 300, maxHeight: .infinity)

            VStack(spacing: 0) {
                paneHeader("Diff", filePath: selectedFile?.path)
                Divider()
                diffContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
            }
            .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(outline)
        .overlay {
            outline.strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .reloadCommand(enabled: !isLoadingFiles, action: reload)
        .task { await loadFiles() }
        .task(id: isLoadingFiles ? nil : selectedFileID) { [file = isLoadingFiles ? nil : selectedFile] in
            await loadDiff(for: file)
        }
        .onDisappear { removeLoadedPreview() }
    }

    private var filePane: some View {
        let nameCounts = Dictionary(grouping: changedFiles) { ($0.path as NSString).lastPathComponent }

        return VStack(spacing: 0) {
            paneHeader("Changed Files", count: isLoadingFiles ? nil : changedFiles.count)
            Divider()

            List(changedFiles, selection: $selectedFileID) { file in
                let path = file.path as NSString
                CommitFileRowView(
                    file: file,
                    showsDirectory: (nameCounts[path.lastPathComponent]?.count ?? 0) > 1,
                    isSelected: selectedFileID == file.id
                )
                .tag(file.id)
                .listRowSeparator(.hidden)
            }
            .listStyle(.inset)
            .alternatingRowBackgrounds(.disabled)
            .scrollContentBackground(.hidden)
            .focused($isListFocused)
            .accessibilityLabel("Changed Files")
            .pullToReload(enabled: !isLoadingFiles, action: reloadFiles)
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private func paneHeader(_ title: String, filePath: String? = nil, count: Int? = nil) -> some View {
        let heading = filePath ?? title

        return HStack(spacing: 8) {
            if let filePath {
                RepositoryFileIcon(path: filePath)
            }
            Text(heading)
                .appFont(.headline)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityAddTraits(.isHeader)
                .help(heading)

            Spacer(minLength: 0)

            if let count {
                Text(count, format: .number)
                    .appFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var diffContent: some View {
        if isLoadingFiles {
            ProgressView("Loading Changed Files…")
        } else if let fileLoadError {
            ContentUnavailableView(
                "Couldn’t Load Changed Files",
                systemImage: "exclamationmark.triangle",
                description: Text(fileLoadError)
            )
        } else if let file = selectedFile {
            switch diffState {
            case .loaded(let fileID, let diff, let previewURL) where fileID == file.id:
                DiffRendererView(diff: diff, file: file, previewURL: previewURL, presentation: .workspace)
                    .id(file.id)
            case .failed(let fileID, let message) where fileID == file.id:
                ContentUnavailableView(
                    "Couldn’t Load Diff",
                    systemImage: "exclamationmark.triangle",
                    description: Text(message)
                )
            default:
                ProgressView("Loading Diff…")
            }
        } else if changedFiles.isEmpty {
            ContentUnavailableView("No Changed Files", systemImage: "doc")
        } else {
            ContentUnavailableView(
                "Select a File",
                systemImage: "doc.text.magnifyingglass",
                description: Text("Choose a changed file to see its diff.")
            )
        }
    }

    private func reload() {
        Task { await reloadFiles() }
    }

    private func reloadFiles() async {
        guard !isLoadingFiles else { return }
        await loadFiles()
    }

    private func loadFiles() async {
        isLoadingFiles = true
        fileLoadError = nil
        defer { isLoadingFiles = false }

        do {
            let files = try await viewModel.getCommitFiles(hash: hash, at: repo)
            try Task.checkCancellation()
            changedFiles = files
            if !files.contains(where: { $0.id == selectedFileID }) { selectedFileID = files.first?.id }
            isListFocused = !files.isEmpty
        } catch {
            guard !Task.isCancelled else { return }
            fileLoadError = error.localizedDescription
        }
    }

    private func loadDiff(for file: ChangedFile?) async {
        guard !Task.isCancelled, selectedFileID == file?.id else { return }
        removeLoadedPreview()
        diffState = .pending
        guard let file else { return }

        do {
            let diff = try await viewModel.loadCommitDiff(hash: hash, file: file.path, at: repo)
            guard !Task.isCancelled, selectedFileID == file.id else { return }

            let previewURL: URL?
            if DiffRendererView.shouldUseQuickLook(diff: diff, file: file) {
                previewURL = try? await viewModel.service.materializeCommitFile(hash: hash, file: file.path, at: repo.path)
            } else {
                previewURL = nil
            }

            guard !Task.isCancelled, selectedFileID == file.id else {
                if let previewURL {
                    try? FileManager.default.removeItem(at: previewURL)
                }
                return
            }
            diffState = .loaded(fileID: file.id, diff: diff, previewURL: previewURL)
        } catch {
            guard !Task.isCancelled, selectedFileID == file.id else { return }
            diffState = .failed(fileID: file.id, message: error.localizedDescription)
        }
    }

    private func removeLoadedPreview() {
        if case .loaded(_, _, let previewURL?) = diffState {
            try? FileManager.default.removeItem(at: previewURL)
        }
    }
}

private struct CommitFileRowView: View {
    let file: ChangedFile
    let showsDirectory: Bool
    let isSelected: Bool

    var body: some View {
        let path = file.path as NSString
        let directory = path.deletingLastPathComponent

        HStack(spacing: 8) {
            RepositoryFileIcon(path: file.path, isSelected: isSelected)

            VStack(alignment: .leading, spacing: 2) {
                Text(path.lastPathComponent)
                    .appFont(.subheadline, weight: .medium)

                if showsDirectory {
                    Text(directory.isEmpty ? "Repository root" : directory)
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .truncationMode(.middle)

            Spacer(minLength: 0)

            Text(file.status)
                .appFont(.caption2, weight: .semibold)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(statusColor.opacity(0.15), in: Capsule())
        }
        .frame(minHeight: 32)
        .padding(.vertical, 2)
        .help(file.path)
    }
    
    private var statusColor: Color {
        switch file.status {
        case "Added", "A": return .green
        case "Modified", "M": return .blue
        case "Deleted", "D": return .red
        case "Renamed", "R": return .purple
        default: return .gray
        }
    }
}
