import Darwin
import Foundation

// MARK: - Result Model
nonisolated struct GitResult {
    let command: String
    let repoPath: String
    let output: String
    let error: String
    let exitCode: Int32
    
    var isSuccess: Bool {
        return exitCode == 0
    }

    func checkSuccess() throws {
        if !isSuccess { throw GitFailure(self) }
    }
}

// MARK: - Errors

enum GitError: Error, LocalizedError {
    case executionFailed(String)

    var errorDescription: String? {
        switch self {
        case .executionFailed(let message): message
        }
    }
}

// MARK: - Git Service

nonisolated final class GitService {
    
    private let gitPath = "/usr/bin/git"
    
    // Core runner
    @discardableResult
    func run(
        _ args: [String],
        at repoPath: String? = nil,
        stdin: Data? = nil,
        onOutput: (@Sendable (String) -> Void)? = nil,
        onError: (@Sendable (String) -> Void)? = nil
    ) async throws -> GitResult {
        var finalArgs = args
        // Force Git to emit progress for long-running commands where appropriate
        let commandsNeedingProgress = ["push", "pull", "fetch", "clone"]
        if let firstArg = args.first, commandsNeedingProgress.contains(firstArg) {
            if !finalArgs.contains("--progress") {
                finalArgs.insert("--progress", at: 1)
            }
        }

        let hideCredentials = ["push", "pull", "fetch", "clone", "ls-remote"].contains(args.first ?? "")
            || (args.first == "-c" && args.contains("clone"))
        let command = "git " + finalArgs.joined(separator: " ")
        let displayCommand = hideCredentials ? Self.redactingRemoteCredentials(in: command) : command
        print("GitService: Running '\(displayCommand)' at path: '\(repoPath ?? "default")'")
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gitPath)
        
        var env = ProcessInfo.processInfo.environment
        env["GIT_TERMINAL_PROMPT"] = "0"
        env["GIT_EDITOR"] = "true"
        
        // Ensure standard PATH is present for pre-commit hooks (like node, python, xcodebuild)
        let defaultPaths = [
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ].joined(separator: ":")
        
        if let currentPath = env["PATH"], !currentPath.isEmpty {
            env["PATH"] = "\(defaultPaths):\(currentPath)"
        } else {
            env["PATH"] = defaultPaths
        }
        
        // Attempt to supply a DEVELOPER_DIR if not present, to fix xcodebuild issues in hooks
        if env["DEVELOPER_DIR"] == nil {
            env["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
        }
        
        process.environment = env
        
        if let repoPath = repoPath {
            process.currentDirectoryURL = URL(fileURLWithPath: repoPath)
        }
        
        process.arguments = finalArgs
        
        let outputPipe = Pipe()
        let errorPipe = Pipe()
        
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        
        let inputPipe = Pipe()
        if stdin != nil {
            process.standardInput = inputPipe
        }
        
        final class DataCollector: @unchecked Sendable {
            private var data = Data()
            private let lock = NSLock()
            
            func append(_ chunk: Data) {
                lock.lock()
                data.append(chunk)
                lock.unlock()
            }
            
            func get() -> Data {
                lock.lock()
                let copy = data
                lock.unlock()
                return copy
            }
        }
        
        let outputDataRef = DataCollector()
        let errorDataRef = DataCollector()
        
        outputPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            outputDataRef.append(chunk)
            if let onOutput = onOutput, let string = String(data: chunk, encoding: .utf8) {
                let display = hideCredentials ? Self.redactingRemoteCredentials(in: string) : string
                Task { @MainActor in onOutput(display) }
            }
        }
        
        errorPipe.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            errorDataRef.append(chunk)
            if let onError = onError, let string = String(data: chunk, encoding: .utf8) {
                let display = hideCredentials ? Self.redactingRemoteCredentials(in: string) : string
                Task { @MainActor in onError(display) }
            }
        }
        
        do {
            try process.run()
            if let stdin = stdin {
                inputPipe.fileHandleForWriting.write(stdin)
                inputPipe.fileHandleForWriting.closeFile()
            }
        } catch {
            print("GitService: Failed to start process: \(error.localizedDescription)")
            outputPipe.fileHandleForReading.readabilityHandler = nil
            errorPipe.fileHandleForReading.readabilityHandler = nil
            throw error
        }
        
        // Wait for process to exit without blocking a thread
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            process.terminationHandler = { _ in
                continuation.resume()
            }
        }
        
        // Clean up readability handlers
        outputPipe.fileHandleForReading.readabilityHandler = nil
        errorPipe.fileHandleForReading.readabilityHandler = nil
        
        // Drain any remaining data
        if let remainingOutput = try? outputPipe.fileHandleForReading.readToEnd(), !remainingOutput.isEmpty {
            outputDataRef.append(remainingOutput)
            if let onOutput = onOutput, let string = String(data: remainingOutput, encoding: .utf8) {
                let display = hideCredentials ? Self.redactingRemoteCredentials(in: string) : string
                Task { @MainActor in onOutput(display) }
            }
        }
        
        if let remainingError = try? errorPipe.fileHandleForReading.readToEnd(), !remainingError.isEmpty {
            errorDataRef.append(remainingError)
            if let onError = onError, let string = String(data: remainingError, encoding: .utf8) {
                let display = hideCredentials ? Self.redactingRemoteCredentials(in: string) : string
                Task { @MainActor in onError(display) }
            }
        }
        
        // Synchronously extract data to ensure all appends are finished
        let finalOutputData = outputDataRef.get()
        let finalErrorData = errorDataRef.get()
        
        let output = String(data: finalOutputData, encoding: .utf8) ?? ""
        let error = String(data: finalErrorData, encoding: .utf8) ?? ""
        
        let result = GitResult(
            command: displayCommand,
            repoPath: repoPath ?? "default",
            output: (hideCredentials ? Self.redactingRemoteCredentials(in: output) : output).trimmingCharacters(in: .newlines),
            error: (hideCredentials ? Self.redactingRemoteCredentials(in: error) : error).trimmingCharacters(in: .newlines),
            exitCode: process.terminationStatus
        )
        
        print("GitService: Finished with exitCode: \(result.exitCode)")
        if !result.isSuccess {
            print("GitService: Error Output: '\(result.error)'")
        }
        
        return result
    }

    private static func redactingRemoteCredentials(in text: String) -> String {
        text.replacingOccurrences(of: #"(https?://)[^\s/]+@"#, with: "$1[redacted]@", options: .regularExpression)
    }
}

// MARK: - High-Level APIs

extension GitService {
    
    // Global Config
    func getGlobalConfig(key: String) async throws -> String? {
        let result = try await run(["config", "--global", "--get", key])
        if result.exitCode == 1, result.error.isEmpty { return nil }
        try result.checkSuccess()
        return result.output
    }
    
    func setGlobalConfig(key: String, value: String) async throws {
        if value.isEmpty {
            let result = try await run(["config", "--global", "--unset-all", key])
            if result.exitCode != 5 || !result.error.isEmpty { try result.checkSuccess() }
        } else {
            let result = try await run(["config", "--global", key, value])
            try result.checkSuccess()
        }
    }
    
    // Authentication
    @discardableResult
    func registerPAT(username: String, token: String) async throws -> GitResult {
        // Ensure credential helper is osxkeychain globally
        try await setGlobalConfig(key: "credential.helper", value: "osxkeychain")
        
        let inputString = "protocol=https\nhost=github.com\nusername=\(username)\npassword=\(token)\n\n"
        if let data = inputString.data(using: .utf8) {
            let result = try await run(["credential", "approve"], stdin: data)
            try result.checkSuccess()
            return result
        }
        throw GitError.executionFailed("Failed to encode credentials")
    }

    // Clone
    @discardableResult
    func clone(
        url: String, to path: String, useGitHubCLIAuthentication: Bool = false,
        onOutput: (@Sendable (String) -> Void)? = nil, onError: (@Sendable (String) -> Void)? = nil
    ) async throws -> GitResult {
        let clone = ["clone", "--progress", "--", url, path]
        let source = URL(string: url)
        guard useGitHubCLIAuthentication, source?.scheme == "https", source?.host?.lowercased() == "github.com" else {
            return try await run(clone, onOutput: onOutput, onError: onError)
        }

        let credentials = ["-c", "credential.https://github.com.helper=", "-c", "credential.https://github.com.helper=!gh auth git-credential"]
        return try await run(credentials + clone, onOutput: onOutput, onError: onError)
    }
    
    // Status
    func worktreeRoot(at path: String) async throws -> String {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw GitFailure("Git couldn’t find the repository folder. Check its path or choose it again.")
        }
        let result = try await run(["rev-parse", "--show-toplevel"], at: path)
        try result.checkSuccess()
        return result.output
    }

    func status(at repo: String) async throws -> [ChangedFile] {
        let result = try await run(["status", "--porcelain", "-z", "--untracked-files=all"], at: repo)
        try result.checkSuccess()
        return parseStatus(result.output)
    }
    
    // Add
    @discardableResult
    func addAll(at repo: String) async throws -> GitResult {
        try await run(["add", "--all"], at: repo)
    }
    
    @discardableResult
    func add(file: String, at repo: String) async throws -> GitResult {
        try await run(["add", "--", ":(literal)\(file)"], at: repo)
    }
    
    // Commit
    @discardableResult
    func commit(message: String, at repo: String, onOutput: (@Sendable (String) -> Void)? = nil, onError: (@Sendable (String) -> Void)? = nil) async throws -> GitResult {
        try await run(["commit", "-m", message], at: repo, onOutput: onOutput, onError: onError)
    }
    
    // Push / Pull
    @discardableResult
    func push(at repo: String, branch: String, setUpstream: Bool = false, onOutput: (@Sendable (String) -> Void)? = nil, onError: (@Sendable (String) -> Void)? = nil) async throws -> GitResult {
        let remote = "origin"
        let ref = "refs/heads/\(branch)"
        var args = ["push", "--porcelain"]
        if setUpstream { args.append("--set-upstream") }
        args += ["--", remote, "\(ref):\(ref)"]
        let result = try await run(args, at: repo, onOutput: onOutput, onError: onError)
        guard result.isSuccess else { throw GitPushFailure(result: result, remote: remote) }
        return result
    }
    
    @discardableResult
    func pull(at repo: String, onOutput: (@Sendable (String) -> Void)? = nil, onError: (@Sendable (String) -> Void)? = nil) async throws -> GitResult {
        try await run(["pull"], at: repo, onOutput: onOutput, onError: onError)
    }
    
    @discardableResult
    func pull(branch: String, rebase: Bool = false, at repo: String, onOutput: (@Sendable (String) -> Void)? = nil, onError: (@Sendable (String) -> Void)? = nil) async throws -> GitResult {
        if rebase {
            return try await run(["pull", "--rebase", "origin", branch], at: repo, onOutput: onOutput, onError: onError)
        } else {
            return try await run(["pull", "origin", branch], at: repo, onOutput: onOutput, onError: onError)
        }
    }
    
    @discardableResult
    func merge(branch: String, at repo: String) async throws -> GitResult {
        try await run(["merge", branch], at: repo)
    }
    
    @discardableResult
    func rebase(branch: String, at repo: String) async throws -> GitResult {
        try await run(["pull", "--rebase", "origin", branch], at: repo)
    }
    // Log
    func log(branch: String? = nil, at repo: String) async throws -> [Commit] {
        var args = [
            "log",
            "--pretty=format:%H|%h|%an <%ae>|%ad|%s",
            "--date=format:%a %b %d %H:%M:%S %Y %z"
        ]
        if let branch, !branch.isEmpty { args.append(branch) }
        args.append("--")
        let result = try await run(args, at: repo)
        if !result.isSuccess, try await isUnbornBranch(branch, at: repo) { return [] }
        try result.checkSuccess()
        return parseLog(result.output)
    }

    func hasUpstream(branch: String, at repo: String) async throws -> Bool {
        guard !branch.isEmpty else { return false }
        let ref = "refs/heads/\(branch)"
        let result = try await run(["for-each-ref", "--format=%(refname)%09%(upstream)", ref], at: repo)
        try result.checkSuccess()
        return result.output.split(separator: "\n").contains { $0.hasPrefix("\(ref)\t") && $0.count > ref.count + 1 }
    }

    func getBehindCommits(branch: String, at repo: String) async throws -> Int {
        let result = try await run(["rev-list", "--count", "\(branch)@{upstream}", "^refs/heads/\(branch)", "--"], at: repo)
        try result.checkSuccess()
        guard let count = Int(result.output) else {
            throw GitFailure(result, message: "Git couldn’t report the number of commits on the upstream branch.")
        }
        return count
    }

    func getUnpushedCommits(branch: String, at repo: String) async throws -> Set<String> {
        let ref = branch.isEmpty ? "HEAD" : branch
        let result = try await run(["log", "--format=%H", ref, "--not", "--remotes", "--"], at: repo)
        if !result.isSuccess, try await isUnbornBranch(branch, at: repo) { return [] }
        try result.checkSuccess()
        return Set(result.output.split(separator: "\n").map(String.init))
    }

    private func isUnbornBranch(_ branch: String?, at repo: String) async throws -> Bool {
        let state = try await run(["status", "--porcelain=v2", "--branch", "--untracked-files=no"], at: repo)
        try state.checkSuccess()
        let lines = state.output.split(separator: "\n")
        guard lines.contains("# branch.oid (initial)") else { return false }
        guard let branch, !branch.isEmpty, branch != "HEAD" else { return true }
        return lines.contains("# branch.head \(branch)"[...])
    }

    // Commit Diff Files
    func getCommitFiles(hash: String, at repo: String) async throws -> [ChangedFile] {
        let args: [String]
        if hash.hasPrefix("stash@{") {
            args = ["diff", "--name-status", "\(hash)^1", hash]
        } else {
            args = ["diff-tree", "--no-commit-id", "--name-status", "-r", hash]
        }
        let result = try await run(args, at: repo)
        try result.checkSuccess()
        return parseCommitFiles(result.output)
    }
    
    // Commit Diff
    func getCommitDiff(hash: String, file: String, at repo: String) async throws -> FileDiff {
        let args: [String]
        if hash.hasPrefix("stash@{") {
            args = ["diff", "\(hash)^1", hash, "--", file]
        } else {
            args = ["show", "--format=", hash, "--", file]
        }
        let result = try await run(args, at: repo)
        try result.checkSuccess()
        return parseDiff(result.output)
    }

    func materializeCommitFile(hash: String, file: String, at repo: String) async throws -> URL {
        let previewFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("GitHubDesktopPreviews", isDirectory: true)
        try FileManager.default.createDirectory(at: previewFolder, withIntermediateDirectories: true)

        let fileExtension = (file as NSString).pathExtension
        let previewURL = previewFolder
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(fileExtension)
        guard FileManager.default.createFile(atPath: previewURL.path, contents: nil) else {
            throw GitError.executionFailed("Could not create a temporary file preview.")
        }

        let outputHandle: FileHandle
        do {
            outputHandle = try FileHandle(forWritingTo: previewURL)
        } catch {
            try? FileManager.default.removeItem(at: previewURL)
            throw error
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: gitPath)
        process.arguments = ["show", "\(hash):\(file)"]
        process.currentDirectoryURL = URL(fileURLWithPath: repo)
        process.standardOutput = outputHandle
        process.standardError = FileHandle.nullDevice

        return try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { process in
                try? outputHandle.close()
                if process.terminationStatus == 0 {
                    continuation.resume(returning: previewURL)
                } else {
                    try? FileManager.default.removeItem(at: previewURL)
                    continuation.resume(throwing: GitError.executionFailed("Could not load this file from the selected commit."))
                }
            }

            do {
                try process.run()
            } catch {
                try? outputHandle.close()
                try? FileManager.default.removeItem(at: previewURL)
                continuation.resume(throwing: error)
            }
        }
    }
    
    // Diff
    func getStagedDiff(at repo: String) async throws -> String {
        let result = try await run([
            "diff", "--cached", "--no-ext-diff", "--no-textconv", "--no-color",
            "--ignore-submodules=none", "--submodule=short", "--stat=100,70,12",
            "--compact-summary", "--patch", "--unified=1", "--"
        ], at: repo)
        try result.checkSuccess()
        return result.output
    }

    func getDiff(for file: String, isStaged: Bool, at repo: String) async throws -> FileDiff {
        var args = ["diff"]
        if isStaged {
            args.append("--cached")
        }
        args += ["--", ":(literal)\(file)"]
        let result = try await run(args, at: repo)
        
        try result.checkSuccess()
        
        return parseDiff(result.output)
    }
    
    private func parseDiff(_ output: String) -> FileDiff {
        let lines = output.components(separatedBy: .newlines)
        var diffLines: [DiffLine] = []
        var oldLine: Int? = nil
        var newLine: Int? = nil
        var isNewFile = false
        var isDeletedFile = false
        let isBinary = output.contains("Binary files ") || output.contains("GIT binary patch")
        
        for line in lines {
            if line.hasPrefix("diff --git") {
                diffLines.append(DiffLine(text: line, type: .fileHeader, oldLineNumber: nil, newLineNumber: nil))
            } else if line.hasPrefix("new file mode") {
                isNewFile = true
                diffLines.append(DiffLine(text: line, type: .fileHeader, oldLineNumber: nil, newLineNumber: nil))
            } else if line.hasPrefix("deleted file mode") {
                isDeletedFile = true
                diffLines.append(DiffLine(text: line, type: .fileHeader, oldLineNumber: nil, newLineNumber: nil))
            } else if line.hasPrefix("index") || line.hasPrefix("---") || line.hasPrefix("+++") {
                diffLines.append(DiffLine(text: line, type: .fileHeader, oldLineNumber: nil, newLineNumber: nil))
            } else if line.hasPrefix("@@") {
                // Parse hunk header
                // @@ -oldStart,oldLines +newStart,newLines @@
                diffLines.append(DiffLine(text: line, type: .hunkHeader, oldLineNumber: nil, newLineNumber: nil))
                
                // Extract line numbers using regex
                if let regex = try? NSRegularExpression(pattern: #"@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@"#),
                   let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) {
                    if let oldRange = Range(match.range(at: 1), in: line), let oldStart = Int(line[oldRange]) {
                        oldLine = oldStart
                    }
                    if let newRange = Range(match.range(at: 2), in: line), let newStart = Int(line[newRange]) {
                        newLine = newStart
                    }
                }
            } else if line.hasPrefix("+") {
                diffLines.append(DiffLine(text: String(line.dropFirst()), type: .added, oldLineNumber: nil, newLineNumber: newLine))
                if newLine != nil { newLine! += 1 }
            } else if line.hasPrefix("-") {
                diffLines.append(DiffLine(text: String(line.dropFirst()), type: .removed, oldLineNumber: oldLine, newLineNumber: nil))
                if oldLine != nil { oldLine! += 1 }
            } else if line.hasPrefix(" ") {
                diffLines.append(DiffLine(text: String(line.dropFirst()), type: .context, oldLineNumber: oldLine, newLineNumber: newLine))
                if oldLine != nil { oldLine! += 1 }
                if newLine != nil { newLine! += 1 }
            } else if line.hasPrefix("\\ No newline at end of file") {
                diffLines.append(DiffLine(text: line, type: .context, oldLineNumber: nil, newLineNumber: nil))
            }
        }
        
        return FileDiff(lines: diffLines, isNewFile: isNewFile, isDeletedFile: isDeletedFile, isBinary: isBinary)
    }
    
    @discardableResult
    func fetch(at repo: String, remote: String? = nil, onOutput: (@Sendable (String) -> Void)? = nil, onError: (@Sendable (String) -> Void)? = nil) async throws -> GitResult {
        let args = remote.map { ["fetch", "--", $0] } ?? ["fetch"]
        return try await run(args, at: repo, onOutput: onOutput, onError: onError)
    }
    @discardableResult
    func checkout(branch: String, trackRemote: Bool = false, at repo: String) async throws -> GitResult {
        if trackRemote {
            return try await run(["checkout", "-t", branch], at: repo)
        } else {
            return try await run(["checkout", branch], at: repo)
        }
    }
    
    @discardableResult
    func createBranch(branch: String, from sourceBranch: String? = nil, at repo: String) async throws -> GitResult {
        if let sourceBranch = sourceBranch, !sourceBranch.isEmpty {
            return try await run(["checkout", "-b", branch, sourceBranch], at: repo)
        } else {
            return try await run(["checkout", "-b", branch], at: repo)
        }
    }
    
    @discardableResult
    func deleteBranch(branch: String, force: Bool = false, isRemote: Bool = false, at repo: String) async throws -> GitResult {
        if isRemote {
            let parts = branch.split(separator: "/", maxSplits: 1)
            guard parts.count == 2 else { throw GitError.executionFailed("Invalid remote branch name") }
            let remote = String(parts[0])
            let remoteBranch = String(parts[1])
            return try await run(["push", remote, "--delete", remoteBranch], at: repo)
        } else {
            if force {
                return try await run(["branch", "-D", branch], at: repo)
            } else {
                return try await run(["branch", "-d", branch], at: repo)
            }
        }
    }
    
    @discardableResult
    func renameBranch(oldName: String, newName: String, isRemote: Bool = false, at repo: String) async throws -> GitResult {
        guard isRemote else { return try await run(["branch", "-m", "--", oldName, newName], at: repo) }
        let parts = oldName.split(separator: "/", maxSplits: 1)
        guard parts.count == 2 else { throw GitError.executionFailed("Choose a remote branch to rename.") }
        let remote = String(parts[0])
        let oldRef = "refs/heads/\(parts[1])"
        let newRef = "refs/heads/\(newName)"
        let validation = try await run(["check-ref-format", newRef], at: repo)
        guard validation.isSuccess, !newName.hasPrefix("-"), oldRef != newRef else {
            throw GitError.executionFailed("Enter a different, valid branch name.")
        }

        let destinations = try await run(["remote", "get-url", "--push", "--all", "--", remote], at: repo)
        guard destinations.isSuccess else { return destinations }
        let urls = destinations.output.split(separator: "\n")
        guard urls.count == 1, let url = urls.first else {
            throw GitError.executionFailed("This remote needs a single push destination to rename a branch safely.")
        }
        let tip = try await run(["rev-parse", "--verify", "--end-of-options", "refs/remotes/\(oldName)^{commit}"], at: repo)
        guard tip.isSuccess else { throw GitError.executionFailed("Fetch from \(remote) and select the remote branch again.") }

        let refs = try await run(["ls-remote", "--refs", "--", String(url), oldRef, newRef], at: repo)
        guard refs.isSuccess else { return refs }
        let advertised = refs.output.split(separator: "\n")
        guard advertised.contains("\(tip.output)\t\(oldRef)"[...]) else {
            throw GitError.executionFailed("The original branch moved or was removed on \(remote). Fetch and review it before renaming.")
        }
        guard !advertised.contains(where: { $0.hasSuffix("\t\(newRef)") }) else {
            throw GitError.executionFailed("A branch named \(newName) already exists on \(remote). Choose a different name.")
        }

        return try await run([
            "push", "--atomic", "--porcelain", "--no-follow-tags",
            "--force-with-lease=\(oldRef):\(tip.output)", "--force-with-lease=\(newRef):",
            "--", remote, "\(tip.output):\(newRef)", ":\(oldRef)"
        ], at: repo)
    }
    
    func getCurrentBranch(at repo: String) async throws -> String {
        let result = try await run(["branch", "--show-current"], at: repo)
        try result.checkSuccess()
        return result.output
    }

    func getLocalBranches(at repo: String) async throws -> [String] {
        let result = try await run(["branch", "-l"], at: repo)
        try result.checkSuccess()
        return result.output.split(separator: "\n").map(String.init)
    }

    func getRecentLocalBranches(at repo: String) async throws -> [String] {
        let result = try await run(["branch", "--sort=-committerdate", "-l"], at: repo)
        try result.checkSuccess()
        return result.output.split(separator: "\n").map(String.init)
    }
    
    func getRemoteBranches(at repo: String) async throws -> [String] {
        let result = try await run(["branch", "-r"], at: repo)
        try result.checkSuccess()
        return result.output.split(separator: "\n")
            .map(String.init)
            .filter { !$0.contains("->") }
    }
    // MARK: - Rebase
    
    @discardableResult
    func rebaseContinue(at repo: String) async throws -> GitResult {
        try await run(["rebase", "--continue"], at: repo)
    }
    
    @discardableResult
    func rebaseAbort(at repo: String) async throws -> GitResult {
        try await run(["rebase", "--abort"], at: repo)
    }
    
    @discardableResult
    func rebaseSkip(at repo: String) async throws -> GitResult {
        try await run(["rebase", "--skip"], at: repo)
    }
    // MARK: - Cherry-pick
    
    func cherryPick(commit: String, at repo: String) async throws -> GitResult {
        try await run(["cherry-pick", commit], at: repo)
    }
    
    @discardableResult
    func cherryPickContinue(at repo: String) async throws -> GitResult {
        try await run(["cherry-pick", "--continue"], at: repo)
    }
    
    @discardableResult
    func cherryPickAbort(at repo: String) async throws -> GitResult {
        try await run(["cherry-pick", "--abort"], at: repo)
    }
    
    @discardableResult
    func cherryPickSkip(at repo: String) async throws -> GitResult {
        try await run(["cherry-pick", "--skip"], at: repo)
    }
    
    func stash(at repo: String, message: String? = nil, includeUntracked: Bool = false) async throws -> GitResult {
        var args = ["stash", "push"]
        if includeUntracked {
            args.append("--include-untracked")
        }
        if let message {
            args.append(contentsOf: ["-m", message])
        }
        return try await run(args, at: repo)
    }
    
    func popStash(at repo: String,  id: String? = nil) async throws -> GitResult {
        if let id {
            return try await run(["stash", "pop", id], at: repo)
        } else {
            return try await run(["stash", "pop"], at: repo)
        }
    }
    
    func applyStash(at repo: String,  id: String? = nil) async throws -> GitResult {
        if let id {
            return try await run(["stash", "apply", id], at: repo)
        } else {
            return try await run(["stash", "apply"], at: repo)
        }
    }
    
    func dropStash(at repo: String, id: String? = nil) async throws -> GitResult {
        if let id {
            print(id)
            return try await run(["stash", "drop", id], at: repo)
        } else {
            return try await run(["stash", "drop"], at: repo)
        }
    }

    func showStashList(at repo: String) async throws -> [GitStash] {
        let result = try await run(["stash", "list"], at: repo)
        try result.checkSuccess()
        
        let results = result.output
            .split(separator: "\n")
            .compactMap { parseStash(String($0)) }
        return results
    }

    func latestStashCommit(at repo: String) async throws -> String? {
        let result = try await run(["for-each-ref", "--format=%(objectname)", "refs/stash"], at: repo)
        try result.checkSuccess()
        return result.output.isEmpty ? nil : result.output
    }

    private func parseStash(_ line: String) -> GitStash? {
        let pattern = #"^(stash@\{\d+\}):\s+(WIP on|On)\s+(.+?):\s*(.*)$"#

        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                  in: line,
                  range: NSRange(line.startIndex..., in: line)
              ) else {
            return nil
        }

        func value(at index: Int) -> String {
            guard let range = Range(match.range(at: index), in: line) else {
                return ""
            }
            return String(line[range])
        }

        return GitStash(
            id: value(at: 1),
            type: value(at: 2),
            branch: value(at: 3),
            message: value(at: 4)
        )
    }
    
    // MARK: - Tags
    
    @discardableResult
    func createTag(name: String, at repo: String) async throws -> GitResult {
        try await run(["tag", name], at: repo)
    }
    
    @discardableResult
    func pushTag(name: String, at repo: String) async throws -> GitResult {
        try await run(["push", "origin", name], at: repo)
    }
    
    func listTags(at repo: String) async throws -> [String] {
        let result = try await run(["tag"], at: repo)
        try result.checkSuccess()
        return result.output.components(separatedBy: "\n")
    }
    
    // MARK: - Parsers

    private func parseCommitFiles(_ output: String) -> [ChangedFile] {
        var files: [ChangedFile] = []
        let lines = output.components(separatedBy: "\n")
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            
            var parts = trimmed.components(separatedBy: "\t")
            if parts.count < 2 {
                parts = trimmed.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            }
            guard parts.count >= 2 else { continue }
            
            let statusCode = parts[0]
            let filePath = parts.count > 2 && statusCode.hasPrefix("R") ? parts[2] : parts[1]
            
            var cleanPath = filePath.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleanPath.hasPrefix("\"") && cleanPath.hasSuffix("\"") {
                cleanPath = String(cleanPath.dropFirst().dropLast())
            }
            
            var status = "Modified"
            let firstChar = statusCode.first.map(String.init) ?? "M"
            switch firstChar.uppercased() {
            case "A":
                status = "Added"
            case "D":
                status = "Deleted"
            case "M":
                status = "Modified"
            case "R":
                status = "Renamed"
            default:
                status = "Modified"
            }
            
            files.append(ChangedFile(path: cleanPath, status: status, isStaged: false))
        }
        return files
    }
    
    private func parseStatus(_ output: String) -> [ChangedFile] {
        var files: [ChangedFile] = []
        var records = output.split(separator: "\0").makeIterator()
        while let line = records.next() {
            guard line.count >= 4 else { continue }
            
            let indexStatus = line[line.startIndex]
            let worktreeStatus = line[line.index(line.startIndex, offsetBy: 1)]
            let filePath = String(line.dropFirst(3))
            if indexStatus == "R" || indexStatus == "C" || worktreeStatus == "R" || worktreeStatus == "C" {
                _ = records.next()
            }
            
            var status = "Modified"
            var isStaged = false
            
            if indexStatus != " " && indexStatus != "?" {
                isStaged = true
            }
            
            switch (indexStatus, worktreeStatus) {
            case ("U", _), (_, "U"), ("A", "A"), ("D", "D"):
                status = "Conflicted"
                isStaged = false
            case ("?", "?"):
                status = "Untracked"
            case ("A", _):
                status = "Added"
            case ("D", _), (_, "D"):
                status = "Deleted"
            case ("M", _), (_, "M"):
                status = "Modified"
            case ("R", _):
                status = "Renamed"
            default:
                status = "Modified"
            }
            
            files.append(ChangedFile(path: filePath, status: status, isStaged: isStaged))
        }
        return files
    }
    
    private func parseLog(_ output: String) -> [Commit] {
        var commits: [Commit] = []
        let lines = output.components(separatedBy: "\n")
        for line in lines {
            let fields = line.components(separatedBy: "|")
            guard fields.count >= 5 else { continue }
            
            let id = fields[0]
            let shortHash = fields[1]
            let author = fields[2]
            let date = fields[3]
            
            // Reconstruct the message in case it contains '|' characters
            let message = fields[4...].joined(separator: "|")
            
            commits.append(Commit(
                id: id,
                shortHash: shortHash,
                author: author,
                date: date,
                message: message
            ))
        }
        return commits
    }
    
    // MARK: - Revert & Reset
    
    @discardableResult
    func revert(commit: String, at repo: String) async throws -> GitResult {
        try await run(["revert", "--no-edit", commit], at: repo)
    }
    
    @discardableResult
    func reset(commit: String, hard: Bool = false, at repo: String) async throws -> GitResult {
        if hard {
            return try await run(["reset", "--hard", commit], at: repo)
        } else {
            return try await run(["reset", "--soft", commit], at: repo)
        }
    }
    
    // MARK: - Discard and Unstage
    
    @discardableResult
    func restoreStaged(file: String? = nil, at repo: String) async throws -> GitResult {
        let pathspec = file.map { ":(literal)\($0)" } ?? "."
        let result = try await run(["restore", "--staged", "--", pathspec], at: repo)
        if !result.isSuccess, try await isUnbornBranch(nil, at: repo) {
            return try await run(["rm", "--cached", "-r", "--", pathspec], at: repo)
        }
        return result
    }
    
    @discardableResult
    func discardChanges(at repo: String) async throws -> GitResult {
        let restoreResult = try await run(["restore", "."], at: repo)
        guard restoreResult.isSuccess else { return restoreResult }
        return try await run(["clean", "-df"], at: repo)
    }

    func discardAllChangesForBranchSwitch(at repo: String) async throws -> GitResult {
        let resetResult = try await run(["reset", "--hard", "HEAD"], at: repo)
        guard resetResult.isSuccess else { return resetResult }
        return try await run(["clean", "-df"], at: repo)
    }
    
    @discardableResult
    func discardChange(for file: ChangedFile, at repo: String) async throws -> GitResult {
        if file.status == "Untracked" {
            return try await discardUntrackedFile(file.path, at: repo)
        }
        if file.isStaged {
            let unstageResult = try await restoreStaged(file: file.path, at: repo)
            guard unstageResult.isSuccess else { return unstageResult }
        }
        return try await run(["restore", "--", ":(literal)\(file.path)"], at: repo)
    }

    private func discardUntrackedFile(_ path: String, at repo: String) async throws -> GitResult {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard components.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }), !path.contains("\0") else {
            throw GitError.executionFailed("Select an individual untracked file to discard.")
        }

        let status = try await run(["status", "--porcelain", "-z", "--untracked-files=all", "--", ":(literal)\(path)"], at: repo)
        guard status.isSuccess else { return status }
        guard parseStatus(status.output).contains(where: { $0.path == path && $0.status == "Untracked" }) else {
            throw GitError.executionFailed("\(path) is no longer an untracked file. Review the updated changes before discarding again.")
        }

        let root = URL(fileURLWithPath: repo, isDirectory: true).resolvingSymlinksInPath()
        let file = root.appendingPathComponent(path, isDirectory: false)
        let parent = file.deletingLastPathComponent()
        guard parent.resolvingSymlinksInPath().path == parent.path else {
            throw GitError.executionFailed("The folder for \(path) changed. Review the updated changes before discarding again.")
        }
        // unlink removes a link itself and refuses to remove directories.
        let errorCode = file.withUnsafeFileSystemRepresentation { filePath -> Int32 in
            guard let filePath else { return EINVAL }
            return unlink(filePath) == 0 ? 0 : errno
        }
        guard errorCode == 0 else {
            let reason = NSError(domain: NSPOSIXErrorDomain, code: Int(errorCode)).localizedDescription
            throw GitError.executionFailed("Couldn’t discard \(path). \(reason)")
        }
        return GitResult(command: "unlink \(path)", repoPath: repo, output: "", error: "", exitCode: 0)
    }
    
    // MARK: - Rebase Assistant helpers
    
    func getRebaseState(at repo: String) async -> RebaseState {
        let fileManager = FileManager.default
        let gitDir = (repo as NSString).appendingPathComponent(".git")
        
        let rebaseMergeDir = (gitDir as NSString).appendingPathComponent("rebase-merge")
        let rebaseApplyDir = (gitDir as NSString).appendingPathComponent("rebase-apply")
        
        let isMerge = fileManager.fileExists(atPath: rebaseMergeDir)
        let isApply = fileManager.fileExists(atPath: rebaseApplyDir)
        
        guard isMerge || isApply else {
            return RebaseState(
                inProgress: false,
                currentCommitHash: "",
                currentCommitMessage: "",
                currentProgress: 0,
                totalProgress: 0,
                ontoBranch: "",
                headName: ""
            )
        }
        
        let rebaseDir = isMerge ? rebaseMergeDir : rebaseApplyDir
        
        func readFile(_ name: String) -> String {
            let path = (rebaseDir as NSString).appendingPathComponent(name)
            guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
                return ""
            }
            return content.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        let msgnum = Int(readFile("msgnum")) ?? 0
        let end = Int(readFile("end")) ?? 0
        let onto = readFile("onto")
        let headName = readFile("head-name")
        let stoppedSha = readFile("stopped-sha")
        
        var commitMsg = ""
        if !stoppedSha.isEmpty {
            let result = try? await run(["log", "--format=%s", "-n", "1", stoppedSha], at: repo)
            if let output = result?.output, !output.isEmpty {
                commitMsg = output.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        
        return RebaseState(
            inProgress: true,
            currentCommitHash: stoppedSha,
            currentCommitMessage: commitMsg,
            currentProgress: msgnum,
            totalProgress: end,
            ontoBranch: onto,
            headName: headName
        )
    }
    
    func setRebaseMessage(_ message: String, at repo: String) throws {
        let fileManager = FileManager.default
        let gitDir = (repo as NSString).appendingPathComponent(".git")
        
        let rebaseMergeDir = (gitDir as NSString).appendingPathComponent("rebase-merge")
        let rebaseApplyDir = (gitDir as NSString).appendingPathComponent("rebase-apply")
        
        let isMerge = fileManager.fileExists(atPath: rebaseMergeDir)
        let rebaseDir = isMerge ? rebaseMergeDir : rebaseApplyDir
        
        let path = (rebaseDir as NSString).appendingPathComponent("message")
        try message.write(toFile: path, atomically: true, encoding: .utf8)
    }
    
    func isConflictResolved(file: String, at repo: String) -> Bool {
        let filePath = (repo as NSString).appendingPathComponent(file)
        guard let content = try? String(contentsOfFile: filePath, encoding: .utf8) else {
            return true
        }
        return !content.contains("<<<<<<<") && !content.contains("=======") && !content.contains(">>>>>>>")
    }
    
    @discardableResult
    func continueRebase(at repo: String) async throws -> GitResult {
        try await run(["rebase", "--continue"], at: repo)
    }
    
    @discardableResult
    func skipRebase(at repo: String) async throws -> GitResult {
        try await run(["rebase", "--skip"], at: repo)
    }
    
    @discardableResult
    func abortRebase(at repo: String) async throws -> GitResult {
        try await run(["rebase", "--abort"], at: repo)
    }
    
    // MARK: - Merge Assistant helpers
    
    func getMergeState(at repo: String) async -> MergeState {
        let fileManager = FileManager.default
        let gitDir = (repo as NSString).appendingPathComponent(".git")
        let mergeHeadPath = (gitDir as NSString).appendingPathComponent("MERGE_HEAD")
        
        guard fileManager.fileExists(atPath: mergeHeadPath) else {
            return MergeState(
                inProgress: false,
                sourceBranch: "",
                targetBranch: "",
                currentCommitHash: "",
                defaultCommitMessage: ""
            )
        }
        
        let mergeHead = (try? String(contentsOfFile: mergeHeadPath, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        
        let mergeMsgPath = (gitDir as NSString).appendingPathComponent("MERGE_MSG")
        let mergeMsg = (try? String(contentsOfFile: mergeMsgPath, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        
        var targetBranch = ""
        if let result = try? await run(["rev-parse", "--abbrev-ref", "HEAD"], at: repo), result.isSuccess {
            targetBranch = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        var sourceBranch = ""
        if let result = try? await run(["name-rev", "--name-only", mergeHead], at: repo), result.isSuccess {
            let name = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            sourceBranch = name.components(separatedBy: "/").last ?? name
        }
        
        if sourceBranch.isEmpty || sourceBranch.hasPrefix("undefined") {
            if let firstLine = mergeMsg.components(separatedBy: .newlines).first {
                let pattern = "'([^']+)'"
                if let regex = try? NSRegularExpression(pattern: pattern),
                   let match = regex.firstMatch(in: firstLine, range: NSRange(firstLine.startIndex..., in: firstLine)),
                   let range = Range(match.range(at: 1), in: firstLine) {
                    sourceBranch = String(firstLine[range])
                }
            }
        }
        
        if sourceBranch.isEmpty {
            sourceBranch = String(mergeHead.prefix(7))
        }
        
        return MergeState(
            inProgress: true,
            sourceBranch: sourceBranch,
            targetBranch: targetBranch,
            currentCommitHash: mergeHead,
            defaultCommitMessage: mergeMsg
        )
    }
    
    func setMergeMessage(_ message: String, at repo: String) throws {
        let gitDir = (repo as NSString).appendingPathComponent(".git")
        let path = (gitDir as NSString).appendingPathComponent("MERGE_MSG")
        try message.write(toFile: path, atomically: true, encoding: .utf8)
    }
    
    @discardableResult
    func continueMerge(at repo: String) async throws -> GitResult {
        try await run(["merge", "--continue"], at: repo)
    }
    
    @discardableResult
    func abortMerge(at repo: String) async throws -> GitResult {
        try await run(["merge", "--abort"], at: repo)
    }
}
