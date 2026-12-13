//
//  MainViewModel.swift
//  Git Hub Desktop
//
//  Created by Bharath on 26/04/26.
//

import Foundation
import AppKit
import SwiftUI

@Observable
class MainViewModel {
    
    var service: GitService
    var store: RepoStore
    private let coreAI = CoreAI()
    var commandLogViewModel = GitCommandLogViewModel()
    var useRichLog: Bool = false
    
    // MARK: - Reactive Repository States
    private var lastLoadedRepoId: UUID? = nil
    private(set) var loadedRepositoryID: Repo.ID?
    
    var selectedRepo: Repo? = nil {
        didSet {
            if oldValue?.id != selectedRepo?.id {
                loadedRepositoryID = nil
                lastFetchFailure = nil
                repositoryFailure = nil
                assistantFailure = nil
                isReverting = false
                revertFailure = nil
                localBranches = []
                recentLocalBranches = []
                remoteBranches = []
                tags = []
                changedFiles = []
                commits = []
                stashes = []
                unPushedCommits = nil
                behindCommits = nil
                hasUpstream = nil
                selectedFileForDiff = nil
                currentDiff = nil
                diffFailure = nil
                changesDiffTask?.cancel()
            }
            if let repo = selectedRepo {
                if repo.id != lastLoadedRepoId {
                    lastLoadedRepoId = repo.id
                    store.markOpened(repo)
                    Task {
                        await loadRepositoryData(for: repo)
                    }
                }
            }
        }
    }
    
    var currentBranch: String = ""
    var changedFiles: [ChangedFile] = []
    var commits: [Commit] = []
    var stashes: [GitStash] = []
    var localBranches: [String] = []
    var recentLocalBranches: [String] = []
    var remoteBranches: [String] = []
    var tags: [String] = []
    
    var isCloning: Bool = false
    private var isChangingStashes = false
    var isLoading: Bool = false
    var loadingMessage: String = "Loading..."
    var isCherryPicking: Bool = false
    var isReverting = false
    var revertFailure: GitFailure?
    var repositoryFailure: GitFailure?
    var assistantFailure: GitFailure?
    var historyBranch: String? = nil
    var unPushedCommits: Int?
    var hasUpstream: Bool?
    var behindCommits: Int?
    var isBackgroundFetching: Bool = false
    var lastFetchFailure: GitFailure?
    var rebaseState = RebaseState(inProgress: false, currentCommitHash: "", currentCommitMessage: "", currentProgress: 0, totalProgress: 0, ontoBranch: "", headName: "")
    var mergeState = MergeState(inProgress: false, sourceBranch: "", targetBranch: "", currentCommitHash: "", defaultCommitMessage: "")
    
    // MARK: - Diff State
    var selectedFileForDiff: ChangedFile? = nil
    var currentDiff: FileDiff? = nil
    var isDiffLoading: Bool = false
    var diffFailure: GitFailure?
    private var changesDiffTask: Task<Void, Never>?
    
    var selectedBranchForAction: String? = nil
    var isRemoteBranchAction: Bool = false
    var activeSection: RepoSection = .changes
    
    init () {
        self.service = GitService()
        self.store = RepoStore()
        if let initialRepo = store.repos.first {
            self.selectedRepo = initialRepo
            self.lastLoadedRepoId = initialRepo.id
        }
    }
    
    func getRepoCollection() -> [Repo] {
        return store.repos
    }
    
    // MARK: - Asynchronous Data Loader
    
    func loadRepositoryData(for repo: Repo) async {
        guard selectedRepo?.id == repo.id else { return }
        do {
            let trackingFailure = try await loadCoreData(for: repo)
            guard selectedRepo?.id == repo.id else { return }
            if let index = store.repos.firstIndex(where: { $0.id == repo.id }) {
                store.repos[index].currentBranch = currentBranch
            }

            switch activeSection {
            case .changes: try await loadChanges(for: repo)
            case .history: try await loadHistory(for: repo)
            case .stashes: try await loadStashes(for: repo)
            case .branches, .pullRequests, .releases, .repositories, .notifications: break
            }
            if selectedRepo?.id == repo.id { repositoryFailure = trackingFailure }
        } catch {
            if selectedRepo?.id == repo.id { repositoryFailure = GitFailure(error) }
        }
    }

    private func loadCoreData(for repo: Repo) async throws -> GitFailure? {
        let path = repo.path
        let branch: String
        let local: [String]
        let recent: [String]
        let remote: [String]
        let tags: [String]
        let gitDirectory: URL
        do {
            branch = try await service.getCurrentBranch(at: path)
            local = try await service.getLocalBranches(at: path)
            recent = try await service.getRecentLocalBranches(at: path)
            remote = try await service.getRemoteBranches(at: path)
            tags = try await service.listTags(at: path)
            gitDirectory = try await service.gitDirectory(at: path)
        } catch {
            if selectedRepo?.id == repo.id {
                loadedRepositoryID = nil
                hasUpstream = nil
                behindCommits = nil
                unPushedCommits = nil
            }
            throw error
        }

        let cherryPickPath = gitDirectory.appendingPathComponent("CHERRY_PICK_HEAD").path
        let isCherryPickInProgress = FileManager.default.fileExists(atPath: cherryPickPath)
        let isRevertInProgress = FileManager.default.fileExists(atPath: gitDirectory.appendingPathComponent("REVERT_HEAD").path)
        let rebase = await service.getRebaseState(at: path)
        let merge = await service.getMergeState(at: path)

        var trackingFailure: GitFailure?
        var tracking: Bool?
        var behind: Int?
        var unpushed: Int?
        do {
            tracking = try await service.hasUpstream(branch: branch, at: path)
            if tracking == true { behind = try await service.getBehindCommits(branch: branch, at: path) }
        } catch {
            trackingFailure = GitFailure(error)
        }
        do {
            unpushed = try await service.getUnpushedCommits(branch: branch, at: path).count
        } catch {
            if trackingFailure == nil { trackingFailure = GitFailure(error) }
        }

        guard selectedRepo?.id == repo.id else { return nil }
        func branchNames(_ rows: [String]) -> [String] {
            rows.compactMap { row in
                let name = row.trimmingCharacters(in: .whitespacesAndNewlines)
                if name.isEmpty || name.hasPrefix("* (") { return nil }
                return (name.hasPrefix("* ") || name.hasPrefix("+ ")) ? String(name.dropFirst(2)) : name
            }
        }
        localBranches = branchNames(local)
        recentLocalBranches = branchNames(recent)
        remoteBranches = branchNames(remote)
        self.tags = tags.filter { !$0.isEmpty }.sorted()
        currentBranch = branch
        isCherryPicking = isCherryPickInProgress
        isReverting = isRevertInProgress
        if !isReverting { revertFailure = nil }
        rebaseState = rebase
        mergeState = merge
        hasUpstream = tracking
        behindCommits = behind
        unPushedCommits = unpushed
        loadedRepositoryID = repo.id
        return trackingFailure
    }

    private func loadChanges(for repo: Repo) async throws {
        let path = repo.path
        let files = try await service.status(at: path)
        guard selectedRepo == nil || selectedRepo?.id == repo.id else { return }
        self.changedFiles = files
        
        // Keep a conflicted file selected during a merge so Changes can immediately show
        // its conflict diff after the merge assistant is dismissed.
        let defaultFile = mergeState.inProgress
            ? (files.first(where: { $0.status == "Conflicted" }) ?? files.first)
            : files.first

        let selectedFile = files.first { $0.id == selectedFileForDiff?.id } ?? defaultFile
        updateChangesDiff(for: selectedFile, at: repo)
    }
    
    private func loadHistory(for repo: Repo) async throws {
        let path = repo.path
        let branchForLog = self.historyBranch ?? self.currentBranch
        var commitHistory = try await service.log(branch: branchForLog, at: path)
        let unpushedCommits = try await service.getUnpushedCommits(branch: branchForLog, at: path)
        guard selectedRepo?.id == repo.id, (historyBranch ?? currentBranch) == branchForLog else { return }
        for i in 0..<commitHistory.count {
            if unpushedCommits.contains(commitHistory[i].id) {
                commitHistory[i].isPushed = false
            }
        }
        self.commits = commitHistory
    }
    
    private func loadStashes(for repo: Repo) async throws {
        let path = repo.path
        let result = try await service.showStashList(at: path)
        if selectedRepo?.id == repo.id { stashes = result }
    }
    
    // MARK: - Diff
    
    func selectChangedFileForDiff(_ fileID: ChangedFile.ID?, at repo: Repo) {
        let file = changedFiles.first { $0.id == fileID }
        guard file?.id == fileID, fileID != selectedFileForDiff?.id else { return }
        updateChangesDiff(for: file, at: repo)
    }

    private func updateChangesDiff(for file: ChangedFile?, at repo: Repo) {
        guard selectedRepo == nil || selectedRepo?.id == repo.id else { return }
        changesDiffTask?.cancel()
        diffFailure = nil
        if file == nil || selectedFileForDiff?.id != file?.id || selectedFileForDiff?.isStaged != file?.isStaged {
            currentDiff = nil
        }
        selectedFileForDiff = file
        isDiffLoading = file != nil
        changesDiffTask = file.map { file in
            Task { [weak self] in
                try? await self?.loadDiff(for: file, at: repo)
            }
        }
    }

    func loadDiff(for file: ChangedFile, at repo: Repo) async throws {
        guard !Task.isCancelled else { return }
        self.isDiffLoading = true
        
        do {
            let diff = try await service.getDiff(for: file.path, isStaged: file.isStaged, at: repo.path)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                self.selectedFileForDiff = file
                self.currentDiff = diff
                self.isDiffLoading = false
            }
        } catch {
            guard !Task.isCancelled else { return }
            currentDiff = nil
            isDiffLoading = false
            diffFailure = GitFailure(error)
            throw error
        }
    }
    
    func getCommitFiles(hash: String, isStash: Bool = false, at repo: Repo) async throws -> [ChangedFile] {
        return try await service.getCommitFiles(hash: hash, isStash: isStash, at: repo.path)
    }
    
    func loadCommitDiff(hash: String, file: String, isStash: Bool = false, at repo: Repo) async throws -> FileDiff {
        return try await service.getCommitDiff(hash: hash, file: file, isStash: isStash, at: repo.path)
    }
    
    // MARK: - Asynchronous Git Actions
    
    @discardableResult
    func cloneRepo(url: String, destinationPath: String, useGitHubCLIAuthentication: Bool = false) async throws -> GitResult {
        isCloning = true
        defer { isCloning = false }

        let repoName = extractRepoName(from: url)
        let parent = URL(fileURLWithPath: destinationPath)
        let target = parent.lastPathComponent == repoName ? parent : parent.appendingPathComponent(repoName)
        let result = try await service.clone(url: url, to: target.path, useGitHubCLIAuthentication: useGitHubCLIAuthentication)
        try result.checkSuccess()
        store.addRepo(name: repoName, path: target.path)
        selectedRepo = store.repos.first(where: { $0.path == target.path })
        return result
    }

    func addExistingRepo(path: String) async throws {
        let root = try await service.worktreeRoot(at: path)
        let name = URL(fileURLWithPath: root).lastPathComponent
        store.addRepo(name: name, path: root)
        selectedRepo = store.repos.first(where: { $0.path == root })
    }
    
    func removeRepository(_ repo: Repo) {
        store.removeRepo(repo)
        if selectedRepo?.id == repo.id {
            selectedRepo = store.repos.first
        }
    }
    
    @discardableResult
    func stageAll(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Staging all changes..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.addAll(at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func stage(file: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Staging file..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.add(file: file, at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func unstage(file: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Unstaging file..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.restoreStaged(file: file, at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func stageSelected(files: [String], at repo: Repo) async throws -> GitResult {
        guard !files.isEmpty else { return GitResult(command: "", repoPath: repo.path, output: "", error: "", exitCode: 0) }
        self.loadingMessage = "Staging selected changes..."
        self.isLoading = true
        defer { self.isLoading = false }
        var lastResult: GitResult? = nil
        for file in files {
            let result = try await service.add(file: file, at: repo.path)
            lastResult = result
            if !result.isSuccess {
                await loadRepositoryData(for: repo)
                throw GitFailure(result)
            }
        }
        await loadRepositoryData(for: repo)
        return lastResult!
    }
    
    @discardableResult
    func unstageSelected(files: [String], at repo: Repo) async throws -> GitResult {
        guard !files.isEmpty else { return GitResult(command: "", repoPath: repo.path, output: "", error: "", exitCode: 0) }
        self.loadingMessage = "Unstaging selected changes..."
        self.isLoading = true
        defer { self.isLoading = false }
        var lastResult: GitResult? = nil
        for file in files {
            let result = try await service.restoreStaged(file: file, at: repo.path)
            lastResult = result
            if !result.isSuccess {
                await loadRepositoryData(for: repo)
                throw GitFailure(result)
            }
        }
        await loadRepositoryData(for: repo)
        return lastResult!
    }
    
    @discardableResult
    func unstageAll(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Unstaging all changes..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.restoreStaged(at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func discardAllChanges(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Discarding all changes..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.discardChanges(at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func discardChange(for file: ChangedFile, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Discarding change..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result: GitResult
        do {
            result = try await service.discardChange(for: file, at: repo.path)
        } catch {
            await loadRepositoryData(for: repo)
            throw error
        }
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    func generateCommitMessage(at repo: Repo) async throws -> String {
        let branch = try await service.getCurrentBranch(at: repo.path)
        let diff = try await service.getStagedDiff(at: repo.path)
        try Task.checkCancellation()
        let message = try await coreAI.generateCommitMessage(from: diff, branch: branch)
        try Task.checkCancellation()

        let currentDiff = try await service.getStagedDiff(at: repo.path)
        let currentBranch = try await service.getCurrentBranch(at: repo.path)
        guard branch == currentBranch, diff == currentDiff else {
            throw GitError.executionFailed("The branch or staged changes changed. Generate a new commit message.")
        }
        return message
    }

    @discardableResult
    func commitChanges(message: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Committing changes..."
        self.commandLogViewModel.start(title: "Committing changes...")
        self.useRichLog = true
        self.isLoading = true
        
        do {
            let result = try await service.commit(message: message, at: repo.path, onOutput: progressHandler, onError: progressHandler)
            try result.checkSuccess()
            await loadRepositoryData(for: repo)
            self.commandLogViewModel.finish()
            self.isLoading = false
            self.useRichLog = false
            return result
        } catch {
            self.commandLogViewModel.finish()
            self.commandLogViewModel.failure = GitFailure(error)
            throw error
        }
    }
    
    @discardableResult
    func fetch(at repo: Repo, remote: String? = nil) async throws -> GitResult {
        self.loadingMessage = "Fetching updates..."
        self.commandLogViewModel.start(title: "Fetch")
        self.useRichLog = false
        self.isLoading = true
        defer { 
            self.isLoading = false
            self.commandLogViewModel.finish()
        }
        let result: GitResult
        do {
            result = try await service.fetch(
                at: repo.path, remote: remote, onOutput: progressHandler, onError: progressHandler, cancellable: true
            )
        } catch {
            await loadRepositoryData(for: repo)
            throw error
        }
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        if selectedRepo?.id == repo.id { lastFetchFailure = nil }
        return result
    }
    
    func backgroundFetch(at repo: Repo) async {
        guard !isBackgroundFetching else { return }
        isBackgroundFetching = true
        defer { isBackgroundFetching = false }
        do {
            let result = try await service.fetch(at: repo.path)
            try result.checkSuccess()
            guard selectedRepo?.id == repo.id else { return }
            lastFetchFailure = nil
            await loadRepositoryData(for: repo)
        } catch {
            if selectedRepo?.id == repo.id { lastFetchFailure = GitFailure(error) }
        }
    }

    @discardableResult
    func pull(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Pulling changes..."
        self.commandLogViewModel.start(title: "Pull")
        self.useRichLog = false
        self.isLoading = true
        defer { 
            self.isLoading = false
            self.commandLogViewModel.finish()
        }
        let result = try await service.pull(at: repo.path, onOutput: progressHandler, onError: progressHandler)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func pull(name: String, rebase: Bool = false, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Pulling changes..."
        self.commandLogViewModel.start(title: "Pull")
        self.useRichLog = false
        self.isLoading = true
        defer { 
            self.isLoading = false
            self.commandLogViewModel.finish()
        }
        let result = try await service.pull(branch: name, rebase: rebase, at: repo.path, onOutput: progressHandler, onError: progressHandler)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func mergeBranch(name: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Merging branch..."
        self.useRichLog = false
        self.isLoading = true
        defer { self.isLoading = false }
        let alreadyInProgress = mergeState.inProgress || rebaseState.inProgress
        let result = try await service.merge(branch: name, at: repo.path)
        await loadRepositoryData(for: repo)
        if alreadyInProgress || (!mergeState.inProgress && !rebaseState.inProgress) {
            try result.checkSuccess()
        }
        return result
    }
    
    @discardableResult
    func rebaseBranch(name: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Rebasing branch..."
        self.useRichLog = false
        self.isLoading = true
        defer { self.isLoading = false }
        let alreadyInProgress = mergeState.inProgress || rebaseState.inProgress
        let result = try await service.rebase(branch: name, at: repo.path)
        await loadRepositoryData(for: repo)
        if alreadyInProgress || (!mergeState.inProgress && !rebaseState.inProgress) {
            try result.checkSuccess()
        }
        return result
    }
    
    @discardableResult
    func push(branch: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Pushing commits..."
        self.commandLogViewModel.start(title: "Pushing commits...")
        self.useRichLog = true
        self.isLoading = true
        defer {
            self.commandLogViewModel.finish()
            self.isLoading = false
            self.useRichLog = false
        }
        let result = try await service.push(at: repo.path, branch: branch, setUpstream: hasUpstream == false, onOutput: progressHandler, onError: progressHandler)
        await loadRepositoryData(for: repo)
        return result
    }

    @discardableResult
    func checkout(branch: String, at repo: Repo, discardingChanges: Bool = false) async throws -> GitResult {
        loadingMessage = "Checking out branch..."
        useRichLog = false
        isLoading = true
        defer { isLoading = false }

        let destination: String
        let trackRemote: Bool
        if remoteBranches.contains(branch) {
            let localName = branch.split(separator: "/", maxSplits: 1).dropFirst().joined(separator: "/")
            trackRemote = !localBranches.contains(localName)
            destination = trackRemote ? branch : localName
        } else {
            destination = branch
            trackRemote = false
        }

        do {
            let result = try await service.switchBranch(
                destination, trackRemote: trackRemote, discardingChanges: discardingChanges, at: repo.path
            )
            await loadRepositoryData(for: repo)
            return result
        } catch {
            await loadRepositoryData(for: repo)
            throw error
        }
    }

    func requestBranchSwitch(branch: String, at repo: Repo) async throws -> Bool {
        let currentChanges = try await service.status(at: repo.path)
        changedFiles = currentChanges
        guard !currentChanges.isEmpty else {
            _ = try await checkout(branch: branch, at: repo)
            return false
        }
        return true
    }

    func finishBranchSwitch(
        stashingChanges: Bool,
        applyStashAfterSwitch: Bool = false,
        branch: String,
        at repo: Repo
    ) async throws {
        if !stashingChanges {
            try await checkout(branch: branch, at: repo, discardingChanges: true)
            return
        }

        try await changeStashes(at: repo) {
            let previousStash = try await service.latestStashCommit(at: repo.path)
            try await service.stash(at: repo.path, includeUntracked: true).checkSuccess()
            let currentStash = try await service.latestStashCommit(at: repo.path)
            let savedStash = currentStash != previousStash ? currentStash : nil

            do {
                try await checkout(branch: branch, at: repo)
            } catch {
                let failure = GitFailure(error)
                if savedStash != nil {
                    throw GitFailure("Switch failed. Your changes are saved in Stashes. \(failure.message)", result: failure.result)
                }
                throw failure
            }

            if applyStashAfterSwitch, let savedStash {
                do {
                    try await service.popStash(at: repo.path, commit: savedStash).checkSuccess()
                } catch {
                    let failure = GitFailure(error)
                    throw GitFailure("The branch switched. \(failure.message)", result: failure.result)
                }
            }
        }
    }

    @discardableResult
    func createBranch(name: String, from sourceBranch: String? = nil, at repo: Repo) async throws -> GitResult {
        let result = try await service.createBranch(branch: name, from: sourceBranch, at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    func showStash(at repo: Repo) async throws -> [GitStash] {
        let result = try await service.showStashList(at: repo.path)
        await loadRepositoryData(for: repo)
        return result
    }
    
    func stash(at repo: Repo, message: String? = nil) async throws -> GitResult {
        try await changeStashes(at: repo) {
            let result = try await service.stash(at: repo.path, message: message)
            try result.checkSuccess()
            return result
        }
    }

    func applyStash(at repo: Repo, commit: String) async throws {
        try await changeStashes(at: repo) {
            try await service.applyStash(at: repo.path, commit: commit).checkSuccess()
        }
    }

    func popStash(at repo: Repo, commit: String) async throws {
        try await changeStashes(at: repo) {
            try await service.popStash(at: repo.path, commit: commit).checkSuccess()
        }
    }

    func dropStash(at repo: Repo, commit: String) async throws {
        try await changeStashes(at: repo) {
            try await service.dropStash(at: repo.path, commit: commit).checkSuccess()
        }
    }

    private func changeStashes<Value>(at repo: Repo, action: () async throws -> Value) async throws -> Value {
        guard !isChangingStashes else { throw GitFailure("Another stash operation is still running. Wait for it to finish and try again.") }
        isChangingStashes = true
        defer { isChangingStashes = false }
        do {
            let value = try await action()
            await loadRepositoryData(for: repo)
            return value
        } catch {
            await loadRepositoryData(for: repo)
            throw error
        }
    }

    @discardableResult
    func revertCommit(_ hash: String, at repo: Repo) async throws -> GitResult {
        let result = try await service.revert(commit: hash, at: repo.path)
        await loadRepositoryData(for: repo)
        if !result.isSuccess, selectedRepo?.id == repo.id, isReverting {
            revertFailure = GitFailure(result)
            activeSection = .changes
        }
        try result.checkSuccess()
        return result
    }

    func finishRevert(abort: Bool, at repo: Repo) async {
        guard isReverting, !isLoading else { return }
        loadingMessage = abort ? "Aborting revert..." : "Continuing revert..."
        useRichLog = false
        isLoading = true
        revertFailure = nil
        defer { isLoading = false }
        do {
            let result = try await service.finishRevert(abort: abort, at: repo.path)
            await loadRepositoryData(for: repo)
            try result.checkSuccess()
        } catch {
            if selectedRepo?.id == repo.id { revertFailure = GitFailure(error) }
        }
    }
    
    @discardableResult
    func resetCommit(_ hash: String, hard: Bool = false, at repo: Repo) async throws -> GitResult {
        let result = try await service.reset(commit: hash, hard: hard, at: repo.path)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func cherryPickCommit(_ hash: String, at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPick(commit: hash, at: repo.path)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func cherryPickContinue(at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPickContinue(at: repo.path)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func cherryPickAbort(at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPickAbort(at: repo.path)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func cherryPickSkip(at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPickSkip(at: repo.path)
        await loadRepositoryData(for: repo)
        try result.checkSuccess()
        return result
    }
    
    @discardableResult
    func deleteBranch(branch: String, force: Bool = false, isRemote: Bool = false, at repo: Repo) async throws -> GitResult {
        let result = try await service.deleteBranch(branch: branch, force: force, isRemote: isRemote, at: repo.path)
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func renameBranch(oldName: String, newName: String, isRemote: Bool = false, at repo: Repo) async throws -> GitResult {
        let result = try await service.renameBranch(oldName: oldName, newName: newName, isRemote: isRemote, at: repo.path)
        if !result.isSuccess, isRemote {
            if result.error.localizedCaseInsensitiveContains("does not support --atomic push") {
                throw GitFailure(result, message: "This remote does not support updating both branches together. Rename the branch on the remote host.")
            }
            if result.output.localizedCaseInsensitiveContains("(stale info)") {
                throw GitFailure(result, message: "A branch changed on the remote during the rename. Fetch and review the remote branches before trying again.")
            }
        }
        try result.checkSuccess()
        await loadRepositoryData(for: repo)
        return result
    }
    
    // MARK: - Helper Methods
    
    func selectFolder() -> String? {
        let panel = NSOpenPanel()
        panel.title = "Select Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        
        let response = panel.runModal()
        
        if response == .OK {
            return panel.url?.path
        }
        
        return nil
    }
    
    func extractRepoName(from url: String) -> String {
        var urlString = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if urlString.hasSuffix(".git") {
            urlString = String(urlString.dropLast(4))
        }
        
        if let lastSlash = urlString.lastIndex(of: "/") {
            let nextIndex = urlString.index(after: lastSlash)
            return String(urlString[nextIndex...])
        }
        
        if let lastColon = urlString.lastIndex(of: ":") {
            let nextIndex = urlString.index(after: lastColon)
            return String(urlString[nextIndex...])
        }
        
        return urlString
    }
    
    // MARK: - Rebase Actions
    
    func continueRebase(at repo: Repo) async {
        await runAssistantAction("Continuing rebase...", at: repo) {
            try await service.continueRebase(at: repo.path)
        }
    }
    
    func skipRebase(at repo: Repo) async {
        await runAssistantAction("Skipping commit...", at: repo) {
            try await service.skipRebase(at: repo.path)
        }
    }
    
    func abortRebase(at repo: Repo) async {
        await runAssistantAction("Aborting rebase...", at: repo) {
            try await service.abortRebase(at: repo.path)
        }
    }
    
    func setRebaseMessage(_ message: String, at repo: Repo) {
        do {
            try service.setRebaseMessage(message, at: repo.path)
            // Refresh rebaseState details locally
            self.rebaseState.currentCommitMessage = message
        } catch {
            assistantFailure = GitFailure(error)
        }
    }
    
    func isConflictResolved(file: String, at repo: Repo) -> Bool {
        return service.isConflictResolved(file: file, at: repo.path)
    }
    
    // MARK: - Merge Actions
    
    func continueMerge(at repo: Repo) async {
        await runAssistantAction("Continuing merge...", at: repo) {
            try await service.continueMerge(at: repo.path)
        }
    }
    
    func abortMerge(at repo: Repo) async {
        await runAssistantAction("Aborting merge...", at: repo) {
            try await service.abortMerge(at: repo.path)
        }
    }
    
    func setMergeMessage(_ message: String, at repo: Repo) {
        do {
            try service.setMergeMessage(message, at: repo.path)
            self.mergeState.defaultCommitMessage = message
        } catch {
            assistantFailure = GitFailure(error)
        }
    }
    
    private func runAssistantAction(
        _ title: String,
        at repo: Repo,
        action: () async throws -> GitResult
    ) async {
        loadingMessage = title
        assistantFailure = nil
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await action()
            await loadRepositoryData(for: repo)
            try result.checkSuccess()
        } catch {
            if selectedRepo?.id == repo.id { assistantFailure = GitFailure(error) }
        }
    }

    // MARK: - Progress Handler
    
    private var progressHandler: @Sendable (String) -> Void {
        return { [weak self] output in
            Task { @MainActor in
                self?.commandLogViewModel.parseAndAppend(output)
            }
        }
    }
}
