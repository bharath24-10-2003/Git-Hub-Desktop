import Foundation

nonisolated struct GitFailure: LocalizedError {
    let message: String
    let result: GitResult?

    var errorDescription: String? { message }

    init(_ message: String, result: GitResult? = nil) {
        self.message = message
        self.result = result
    }

    init(_ error: Error) {
        self = (error as? GitFailure) ?? GitFailure(error.localizedDescription)
    }

    init(_ result: GitResult, message: String? = nil) {
        self.init(message ?? Self.explain(result), result: result)
    }

    private static func explain(_ result: GitResult) -> String {
        let diagnostic = (result.error + "\n" + result.output).lowercased()
        func has(_ phrases: String...) -> Bool { phrases.contains { diagnostic.contains($0) } }

        if has("fatal: not a git repository") {
            return "This folder is no longer a Git repository. Check its location and reopen it."
        }
        if has("dubious ownership", "unsafe repository") {
            return "Git flagged the repository’s ownership as unsafe. Verify the folder and its ownership."
        }
        if has("no space left on device", "disk quota exceeded") {
            return "Git ran out of disk space. Free some space and try again."
        }
        if has("bad config line", "invalid key", "malformed config") {
            return "Git couldn’t read its configuration. Check the file and line reported in Details."
        }
        if has("another git process seems to be running", "unable to create") && has(".lock") && has("file exists", "another git process") {
            return "A Git lock is blocking this operation. Wait for any other Git operation to finish, then try again."
        }
        if has("permission denied (publickey") {
            return "The remote rejected your SSH credentials. Check the SSH key Git uses for this repository."
        }
        if has("saml sso", "saml single sign-on") {
            return "Authorize your Git credential for the organization’s single sign-on and try again."
        }
        if has("authentication failed", "terminal prompts disabled", "could not read username", "returned error: 401") {
            return "Git couldn’t sign in to the remote. Check your Git credentials and try again."
        }
        if has("write access to repository", "returned error: 403", "repository not found", "does not appear to be a git repository", "no such remote") {
            return "Git couldn’t access the remote repository. Check its URL and your repository permissions."
        }
        if has("certificate problem", "ssl certificate", "host key verification failed") {
            return "Git couldn’t verify the remote’s identity. Check the remote URL and the certificate or SSH host key in Details."
        }
        if has("could not resolve host", "could not resolve hostname", "failed to connect", "network is unreachable", "connection refused") {
            return "Git couldn’t connect to the remote. Check your connection and the remote address."
        }
        if has("timed out", "http 408", "returned error: 408", "unexpected disconnect", "remote end hung up", "connection reset") {
            return "The connection to the remote was interrupted. Check your connection before trying again."
        }
        if has("permission denied", "operation not permitted", "read-only file system") {
            return "Git couldn’t access or update a file. Check the path and its permissions in Details."
        }
        if has("author identity unknown", "unable to auto-detect email address", "empty ident name") {
            return "Git needs an author name and email. Set both in Settings, then try again."
        }
        if has("must be run in a work tree", "must be run in a worktree") {
            return "This operation needs a checked-out working folder. Choose a local repository with files."
        }
        if has("failed to sign the data", "failed to write commit object") && has("sign", "gpg", "ssh-keygen") {
            return "Git couldn’t sign the commit. Check the configured signing key and unlock it if needed."
        }
        if result.command.hasPrefix("git commit "), has("nothing to commit", "no changes added to commit", "nothing added to commit") {
            return "There are no staged changes to commit. Stage the files you want to include and try again."
        }
        if result.command.hasPrefix("git commit "), has("pre-commit", "commit-msg", "hook") {
            return "A commit hook blocked the commit. Review the failing check in the command log."
        }
        if has("would be overwritten by", "please commit your changes or stash them", "you have unstaged changes", "index contains uncommitted changes", "cannot pull with rebase: you have unstaged") {
            return "Local changes are blocking this operation. Commit or stash them, then try again."
        }
        if has("have divergent branches", "need to specify how to reconcile", "not possible to fast-forward") {
            return "Local and remote have different commits. Review both histories, then choose how to integrate them."
        }
        if has("there is no tracking information", "no upstream configured", "upstream branch of your current branch does not match", "no such ref was fetched", "couldn't find remote ref") || has("@{upstream}") && has("unknown revision", "bad revision") {
            return "Git couldn’t find the branch to sync with. Fetch updates and verify the branch’s upstream."
        }
        if has("conflict (", "automatic merge failed", "unmerged files", "unmerged paths", "you need to resolve your current index first", "merging is not possible because") {
            if result.command.hasPrefix("git stash pop"), has("stash entry is kept") {
                return "The stashed changes conflicted with your files. The stash was kept. Review the conflicted files in Changes."
            }
            return "Git found unresolved conflicts. Review the conflicted files in Changes before continuing."
        }
        if has("merge_head exists", "there is already a rebase-merge directory", "cherry-pick is already in progress", "revert is already in progress") {
            return "Another Git operation is in progress. Continue or abort it before starting this one."
        }
        if has("no rebase in progress", "no cherry-pick or revert in progress", "there is no merge to abort", "not in the middle of a merge") {
            return "The Git operation is no longer in progress. Refresh the repository to see its current state."
        }
        if has("previous cherry-pick is now empty", "previous cherry-pick became empty") {
            return "The cherry-pick has no remaining changes. Review the outcome, then skip it if the changes are already present."
        }
        if has("is a merge but no -m option was given") {
            return "This is a merge commit. Git needs a parent commit to determine which changes to apply or revert."
        }
        if has("is already checked out at", "is already used by worktree", "used by worktree", "checked out at") {
            return "This branch is checked out in a working copy. Switch branches there before trying again."
        }
        if has("not fully merged", "is not merged") {
            return "The branch contains unmerged commits. Review its history before deleting it."
        }
        if has("cannot delete branch") && has("checked out", "current branch") {
            return "Switch to a different branch before deleting the current branch."
        }
        if has("not a valid branch name", "not a valid tag name") {
            return "The branch or tag name is invalid. Use a different name."
        }
        if has("already exists") && has("branch", "tag") {
            return "A branch or tag with that name already exists. Choose a different name."
        }
        if result.command.hasPrefix("git stash "), has("no stash entries found", "not a valid reference", "invalid reference", "only has", "not a stash-like commit") {
            return "Git couldn’t find the selected stash. Refresh Stashes and select it again."
        }
        if has("destination path") && has("not an empty directory", "already exists") {
            return "The clone destination already exists and contains files. Choose a different folder."
        }
        if has("could not resolve 'head'", "does not have any commits yet") {
            return "Git couldn’t find a commit on this branch. Create an initial commit or switch to a branch with history."
        }
        if has("bad revision", "bad object", "invalid reference", "unknown revision", "pathspec", "not a valid object name") {
            return "Git couldn’t find the selected file, branch, or commit. Refresh the repository and select it again."
        }
        return "Git couldn’t complete this operation. See Details for the command output."
    }
}
