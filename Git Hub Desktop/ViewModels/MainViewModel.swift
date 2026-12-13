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
    var isLoading: Bool = false
    var loadingMessage: String = "Loading..."
    var isCherryPicking: Bool = false
    var errorMessage: String? = nil
    var historyBranch: String? = nil
    var unPushedCommits: Int = 0
    var hasUpstream: Bool = true
    var behindCommits: Int = 0
    var isBackgroundFetching: Bool = false
    var lastFetchError: GitResult?
    var lastDetailedError: GitResult?
    var rebaseState = RebaseState(inProgress: false, currentCommitHash: "", currentCommitMessage: "", currentProgress: 0, totalProgress: 0, ontoBranch: "", headName: "")
    var mergeState = MergeState(inProgress: false, sourceBranch: "", targetBranch: "", currentCommitHash: "", defaultCommitMessage: "")
    
    // MARK: - Diff State
    var selectedFileForDiff: ChangedFile? = nil
    var currentDiff: FileDiff? = nil
    var isDiffLoading: Bool = false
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
        self.loadingMessage = "Loading repository data..."
        self.errorMessage = nil
        
        defer {
            self.isLoading = false
        }
        
        do {
            await loadCoreData(for: repo)
            guard selectedRepo == nil || selectedRepo?.id == repo.id else { return }
            
            switch activeSection {
            case .changes:
                try await loadChanges(for: repo)
            case .history:
                try await loadHistory(for: repo)
            case .branches:
                break // core data handles branches
            case .stashes:
                try await loadStashes(for: repo)
            case .pullRequests, .releases, .repositories, .notifications:
                break
            }
            
            // Update active branch name in RepoStore so it persists
            if let index = store.repos.firstIndex(where: { $0.id == repo.id }) {
                store.repos[index].currentBranch = self.currentBranch
            }
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
    
    private func loadCoreData(for repo: Repo) async {
        let path = repo.path
        do {
            let rawLocalBranches = try await service.getLocalBranches(at: path)
            let rawRecentLocalBranches = try await service.getRecentLocalBranches(at: path)
            var cleanLocal: [String] = []
            var detectedCurrentBranch = "main"
            
            for raw in rawLocalBranches {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("* ") {
                    let branchName = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespacesAndNewlines)
                    detectedCurrentBranch = branchName
                    cleanLocal.append(branchName)
                } else {
                    let clean = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !clean.isEmpty {
                        cleanLocal.append(clean)
                    }
                }
            }
            
            let rawRemoteBranches = try await service.getRemoteBranches(at: path)
            let cleanRemote = rawRemoteBranches.map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }
            
            let rawTags = (try? await service.listTags(at: path)) ?? []
            let cleanTags = rawTags.map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }.filter { !$0.isEmpty }.sorted()
            
            let cherryPickPath = URL(fileURLWithPath: path).appendingPathComponent(".git/CHERRY_PICK_HEAD").path
            let isCherryPickInProgress = FileManager.default.fileExists(atPath: cherryPickPath)
            
            let rebaseState = await service.getRebaseState(at: path)
            let mergeState = await service.getMergeState(at: path)
            
            let unpushedCount = await service.getUnpushedCommits(branch: detectedCurrentBranch, at: path).count
            let hasUpstream = await service.hasUpstream(branch: detectedCurrentBranch, at: path)
            let behindCount = await service.getBehindCommits(branch: detectedCurrentBranch, at: path)

            guard selectedRepo == nil || selectedRepo?.id == repo.id else { return }
            
            self.localBranches = cleanLocal
            self.recentLocalBranches = rawRecentLocalBranches.map {
                let branch = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                return branch.hasPrefix("* ") ? String(branch.dropFirst(2)) : branch
            }
            self.remoteBranches = cleanRemote
            self.tags = cleanTags
            self.currentBranch = detectedCurrentBranch
            self.isCherryPicking = isCherryPickInProgress
            self.rebaseState = rebaseState
            self.mergeState = mergeState
            self.unPushedCommits = unpushedCount
            self.hasUpstream = hasUpstream
            self.behindCommits = behindCount
            loadedRepositoryID = repo.id
        } catch {
            guard selectedRepo == nil || selectedRepo?.id == repo.id else { return }
            loadedRepositoryID = nil
            self.errorMessage = error.localizedDescription
            print("Failed to load repo core data:", error)
        }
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
        let unpushedCommits = await service.getUnpushedCommits(branch: branchForLog, at: path)
        self.unPushedCommits = unpushedCommits.count
        for i in 0..<commitHistory.count {
            if unpushedCommits.contains(commitHistory[i].id) {
                commitHistory[i].isPushed = false
            }
        }
        self.commits = commitHistory
    }
    
    private func loadStashes(for repo: Repo) async throws {
        let path = repo.path
        self.stashes = try await service.showStashList(at: path)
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
            self.isDiffLoading = false
            self.errorMessage = error.localizedDescription
            throw error
        }
    }
    
    func getCommitFiles(hash: String, at repo: Repo) async throws -> [ChangedFile] {
        return try await service.getCommitFiles(hash: hash, at: repo.path)
    }
    
    func loadCommitDiff(hash: String, file: String, at repo: Repo) async throws -> FileDiff {
        return try await service.getCommitDiff(hash: hash, file: file, at: repo.path)
    }
    
    // MARK: - Asynchronous Git Actions
    
    private func extractErrorMessage(from result: GitResult) -> String {
        self.lastDetailedError = result
        if !result.error.isEmpty { return result.error }
        if !result.output.isEmpty { return result.output }
        return "Unknown Git error"
    }
    
    @discardableResult
    func cloneRepo(url: String, destinationPath: String, useGitHubCLIAuthentication: Bool = false) async -> GitResult? {
        self.isCloning = true
        self.errorMessage = nil
        
        defer {
            self.isCloning = false
        }
        
        do {
            let repoName = extractRepoName(from: url)
            var finalPath = destinationPath
            let pathURL = URL(fileURLWithPath: destinationPath)
            if pathURL.lastPathComponent != repoName {
                finalPath = pathURL.appendingPathComponent(repoName).path
            }
            
            let result = try await service.clone(url: url, to: finalPath, useGitHubCLIAuthentication: useGitHubCLIAuthentication)
            
            if !result.isSuccess {
                self.errorMessage = extractErrorMessage(from: result)
                return result
            }
            
            store.addRepo(name: repoName, path: finalPath)
            self.selectedRepo = store.repos.first(where: { $0.path == finalPath })
            return result
        } catch {
            self.errorMessage = error.localizedDescription
            return nil
        }
    }
    
    func addExistingRepo(name: String, path: String) {
        let name = URL(fileURLWithPath: path).lastPathComponent
        store.addRepo(name: name, path: path)
        self.selectedRepo = store.repos.first(where: { $0.path == path })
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
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func stage(file: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Staging file..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.add(file: file, at: repo.path)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func unstage(file: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Unstaging file..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.restoreStaged(file: file, at: repo.path)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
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
                throw GitError.executionFailed(extractErrorMessage(from: result))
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
                throw GitError.executionFailed(extractErrorMessage(from: result))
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
        let result = try await service.run(["restore", "--staged", "."], at: repo.path)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func discardAllChanges(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Discarding all changes..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.discardChanges(at: repo.path)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func discardChange(for file: ChangedFile, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Discarding change..."
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.discardChange(for: file, at: repo.path)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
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
            if !result.isSuccess {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
            await loadRepositoryData(for: repo)
            self.commandLogViewModel.finish()
            self.isLoading = false
            self.useRichLog = false
            return result
        } catch {
            self.commandLogViewModel.finish()
            self.commandLogViewModel.hasFailed = true
            throw error
        }
    }
    
    @discardableResult
    func fetch(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Fetching updates..."
        self.commandLogViewModel.start(title: "Fetch")
        self.useRichLog = false
        self.isLoading = true
        defer { 
            self.isLoading = false
            self.commandLogViewModel.finish()
        }
        let result = try await service.fetch(at: repo.path, onOutput: progressHandler, onError: progressHandler)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func backgroundFetch(at repo: Repo) async -> GitResult {
        self.isBackgroundFetching = true
        defer { self.isBackgroundFetching = false }
        do {
            let result = try await service.fetch(at: repo.path)
            if !result.isSuccess {
                self.lastFetchError = result
            } else {
                self.lastFetchError = nil
            }
            await loadRepositoryData(for: repo)
            return result
        } catch {
            if let gitError = error as? GitError, case let .detailedError(res) = gitError {
                self.lastFetchError = res
                return res
            }
            let res = GitResult(command: "fetch", repoPath: repo.path, output: "", error: error.localizedDescription, exitCode: 1)
            self.lastFetchError = res
            return res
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
        let result: GitResult
        if !currentBranch.isEmpty {
            result = try await service.pull(branch: currentBranch, at: repo.path, onOutput: progressHandler, onError: progressHandler)
        } else {
            result = try await service.pull(at: repo.path, onOutput: progressHandler, onError: progressHandler)
        }
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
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
        let result: GitResult
        if rebase {
            result = try await service.pull(branch: name, rebase: true, at: repo.path, onOutput: progressHandler, onError: progressHandler)
        } else {
            result = try await service.pull(branch: name, at: repo.path, onOutput: progressHandler, onError: progressHandler)
        }
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func mergeBranch(name: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Merging branch..."
        self.useRichLog = false
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.merge(branch: name, at: repo.path)
        await loadRepositoryData(for: repo)
        if !result.isSuccess {
            if mergeState.inProgress || rebaseState.inProgress {
                return result
            }
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        return result
    }
    
    @discardableResult
    func rebaseBranch(name: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Rebasing branch..."
        self.useRichLog = false
        self.isLoading = true
        defer { self.isLoading = false }
        let result = try await service.rebase(branch: name, at: repo.path)
        await loadRepositoryData(for: repo)
        if !result.isSuccess {
            if rebaseState.inProgress || mergeState.inProgress {
                return result
            }
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        return result
    }
    
    @discardableResult
    func push(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Pushing commits..."
        self.commandLogViewModel.start(title: "Pushing commits...")
        self.useRichLog = true
        self.isLoading = true
        
        do {
            let result: GitResult
            if !currentBranch.isEmpty {
                result = try await service.push(at: repo.path, branch: currentBranch, setUpstream: !hasUpstream, onOutput: progressHandler, onError: progressHandler)
            } else {
                result = try await service.push(at: repo.path, onOutput: progressHandler, onError: progressHandler)
            }
            if !result.isSuccess {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
            await loadRepositoryData(for: repo)
            self.commandLogViewModel.finish()
            self.isLoading = false
            self.useRichLog = false
            return result
        } catch {
            self.commandLogViewModel.finish()
            self.commandLogViewModel.hasFailed = true
            throw error
        }
    }
    
    @discardableResult
    func forcePush(at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Force pushing commits..."
        self.commandLogViewModel.start(title: "Force Push")
        self.useRichLog = true
        self.isLoading = true
        
        do {
            let result = try await service.forcePush(at: repo.path)
            if !result.isSuccess {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
            await loadRepositoryData(for: repo)
            self.commandLogViewModel.finish()
            self.isLoading = false
            self.useRichLog = false
            return result
        } catch {
            self.commandLogViewModel.finish()
            self.commandLogViewModel.hasFailed = true
            throw error
        }
    }
    
    @discardableResult
    func checkout(branch: String, at repo: Repo) async throws -> GitResult {
        self.loadingMessage = "Checking out branch..."
        self.useRichLog = false
        self.isLoading = true
        defer { self.isLoading = false }
        let result: GitResult
        if remoteBranches.contains(branch) {
            let localBranchName = branch.split(separator: "/", maxSplits: 1).dropFirst().joined(separator: "/")
            if localBranches.contains(localBranchName) {
                result = try await service.checkout(branch: localBranchName, at: repo.path)
            } else {
                result = try await service.checkout(branch: branch, trackRemote: true, at: repo.path)
            }
        } else {
            result = try await service.checkout(branch: branch, at: repo.path)
        }
        
        if !result.isSuccess {
            throw GitError.executionFailed(result.error)
        }
        
        await loadRepositoryData(for: repo)
        return result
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
        if stashingChanges {
            let result = try await service.stash(at: repo.path, includeUntracked: true)
            guard result.isSuccess else {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
        } else {
            let result = try await service.discardAllChangesForBranchSwitch(at: repo.path)
            guard result.isSuccess else {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
        }
        _ = try await checkout(branch: branch, at: repo)
        if stashingChanges && applyStashAfterSwitch {
            let result = try await service.popStash(at: repo.path)
            guard result.isSuccess else {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
        }
    }
    
    @discardableResult
    func createBranch(name: String, from sourceBranch: String? = nil, at repo: Repo) async throws -> GitResult {
        let result = try await service.createBranch(branch: name, from: sourceBranch, at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
            await loadRepositoryData(for: repo)
            return result
    }
    
    func showStash(at repo: Repo) async throws -> [GitStash] {
        let result = try await service.showStashList(at: repo.path)
        await loadRepositoryData(for: repo)
        return result
    }
    
    func stash(at repo: Repo, message: String? = nil) async throws -> GitResult {
        let result = try await service.stash(at: repo.path, message: message)
        await loadRepositoryData(for: repo)
        return result
    }
    
    func applyStash(at repo: Repo, id: String? = nil) async throws -> GitResult {
        let result = try await service.applyStash(at: repo.path, id: id)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    func popStash(at repo: Repo, id: String? = nil) async throws -> GitResult {
        let result = try await service.popStash(at: repo.path, id: id)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    func dropStash(at repo: Repo, id: String? = nil) async throws -> GitResult {
        let result = try await service.dropStash(at: repo.path, id: id)
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func revertCommit(_ hash: String, at repo: Repo) async throws -> GitResult {
        let result = try await service.revert(commit: hash, at: repo.path)
            if !result.isSuccess {
                throw GitError.executionFailed(extractErrorMessage(from: result))
            }
            await loadRepositoryData(for: repo)
            return result
    }
    
    @discardableResult
    func resetCommit(_ hash: String, hard: Bool = false, at repo: Repo) async throws -> GitResult {
        let result = try await service.reset(commit: hash, hard: hard, at: repo.path)
        if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
        await loadRepositoryData(for: repo)
        return result
    }
    
    @discardableResult
    func cherryPickCommit(_ hash: String, at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPick(commit: hash, at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
            await loadRepositoryData(for: repo)
            return result
    }
    
    @discardableResult
    func cherryPickContinue(at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPickContinue(at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
            await loadRepositoryData(for: repo)
            return result
    }
    
    @discardableResult
    func cherryPickAbort(at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPickAbort(at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
            await loadRepositoryData(for: repo)
            return result
    }
    
    @discardableResult
    func cherryPickSkip(at repo: Repo) async throws -> GitResult {
        let result = try await service.cherryPickSkip(at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
            await loadRepositoryData(for: repo)
            return result
    }
    
    @discardableResult
    func deleteBranch(branch: String, force: Bool = false, isRemote: Bool = false, at repo: Repo) async throws -> GitResult {
        let result = try await service.deleteBranch(branch: branch, force: force, isRemote: isRemote, at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
            await loadRepositoryData(for: repo)
            return result
    }
    
    @discardableResult
    func renameBranch(oldName: String, newName: String, isRemote: Bool = false, at repo: Repo) async throws -> GitResult {
        let result = try await service.renameBranch(oldName: oldName, newName: newName, isRemote: isRemote, at: repo.path)
            if !result.isSuccess {
            throw GitError.executionFailed(extractErrorMessage(from: result))
        }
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
        self.loadingMessage = "Continuing rebase..."
        self.isLoading = true
        self.errorMessage = nil
        do {
            let result = try await service.continueRebase(at: repo.path)
            if !result.isSuccess {
                self.errorMessage = extractErrorMessage(from: result)
            }
            await loadRepositoryData(for: repo)
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    func skipRebase(at repo: Repo) async {
        self.loadingMessage = "Skipping commit..."
        self.isLoading = true
        self.errorMessage = nil
        do {
            let result = try await service.skipRebase(at: repo.path)
            if !result.isSuccess {
                self.errorMessage = extractErrorMessage(from: result)
            }
            await loadRepositoryData(for: repo)
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    func abortRebase(at repo: Repo) async {
        self.loadingMessage = "Aborting rebase..."
        self.isLoading = true
        self.errorMessage = nil
        do {
            let result = try await service.abortRebase(at: repo.path)
            if !result.isSuccess {
                self.errorMessage = extractErrorMessage(from: result)
            }
            await loadRepositoryData(for: repo)
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    func setRebaseMessage(_ message: String, at repo: Repo) {
        do {
            try service.setRebaseMessage(message, at: repo.path)
            // Refresh rebaseState details locally
            self.rebaseState.currentCommitMessage = message
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
    
    func isConflictResolved(file: String, at repo: Repo) -> Bool {
        return service.isConflictResolved(file: file, at: repo.path)
    }
    
    // MARK: - Merge Actions
    
    func continueMerge(at repo: Repo) async {
        self.loadingMessage = "Continuing merge..."
        self.isLoading = true
        self.errorMessage = nil
        do {
            let result = try await service.continueMerge(at: repo.path)
            if !result.isSuccess {
                self.errorMessage = extractErrorMessage(from: result)
            }
            await loadRepositoryData(for: repo)
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    func abortMerge(at repo: Repo) async {
        self.loadingMessage = "Aborting merge..."
        self.isLoading = true
        self.errorMessage = nil
        do {
            let result = try await service.abortMerge(at: repo.path)
            if !result.isSuccess {
                self.errorMessage = extractErrorMessage(from: result)
            }
            await loadRepositoryData(for: repo)
        } catch {
            self.errorMessage = error.localizedDescription
            self.isLoading = false
        }
    }
    
    func setMergeMessage(_ message: String, at repo: Repo) {
        do {
            try service.setMergeMessage(message, at: repo.path)
            self.mergeState.defaultCommitMessage = message
        } catch {
            self.errorMessage = error.localizedDescription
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
