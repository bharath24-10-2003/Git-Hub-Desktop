import Foundation

nonisolated struct GitPushTarget {
    let remote: String
    let ref: String
    let commit: String
    let urls: [String]

    var branch: String { String(ref.dropFirst("refs/heads/".count)) }
}

nonisolated struct GitPushFailure: LocalizedError {
    let result: GitResult
    let remoteToFetch: String?
    let targetToCheck: GitPushTarget?
    let errorDescription: String?

    init(result: GitResult, remote: String, target: GitPushTarget? = nil) {
        self.result = result

        let rejectedRefs = result.output.split(separator: "\n").compactMap { line -> String? in
            let fields = line.split(separator: "\t", maxSplits: 2)
            return fields.count == 3 && fields[0] == "!" ? fields[2].lowercased() : nil
        }
        let diagnostics = result.error.lowercased()
        let remoteRejected = rejectedRefs.contains { $0.hasPrefix("[remote rejected]") }
        let needsFetch = !rejectedRefs.isEmpty && rejectedRefs.allSatisfy {
            $0 == "[rejected] (non-fast-forward)" || $0 == "[rejected] (fetch first)"
        }
        remoteToFetch = needsFetch ? remote : nil
        let interrupted = ["timed out", "http 408", "returned error: 408", "unexpected disconnect", "remote end hung up", "connection reset"]
            .contains { diagnostics.contains($0) } || rejectedRefs.contains { $0.hasPrefix("[remote failure]") }
        targetToCheck = interrupted && !needsFetch ? target : nil

        if needsFetch {
            errorDescription = "The remote branch has commits your branch is missing. Fetch from \(remote), then review the branches before pushing again."
        } else if diagnostics.contains("push protection") || diagnostics.contains("cannot contain secrets") {
            errorDescription = "Push protection detected a secret. Review the affected commits in Git’s output and remove the secret before pushing again. Revoke or rotate any real credential."
        } else if diagnostics.contains("gh001") || diagnostics.contains("exceeds github's file size limit") {
            errorDescription = "GitHub rejected a file that exceeds its size limit. Review the named file and remove it from the outgoing commits or move it to Git LFS."
        } else if diagnostics.contains("gh006") || diagnostics.contains("gh013") || diagnostics.contains("protected branch") {
            errorDescription = "The remote blocked this push under a repository rule. Review the rule in Git’s output."
        } else if diagnostics.contains("saml sso") || diagnostics.contains("saml single sign-on") {
            errorDescription = "The organization requires single sign-on. Authorize the Git credential for this organization and try again."
        } else if diagnostics.contains("permission denied (publickey") {
            errorDescription = "The remote rejected your SSH credentials. Check which SSH key Git uses for this remote."
        } else if diagnostics.contains("authentication failed") || diagnostics.contains("could not read username") || diagnostics.contains("terminal prompts disabled") || diagnostics.contains("returned error: 401") {
            errorDescription = "Git couldn’t authenticate with the remote. Check the Git credentials configured for this repository."
        } else if diagnostics.contains("write access") || diagnostics.contains("returned error: 403") {
            errorDescription = "The remote denied write access. Verify your Git account and repository permissions."
        } else if diagnostics.contains("repository not found") || diagnostics.contains("does not appear to be a git repository") || diagnostics.contains("no configured push destination") {
            errorDescription = "Git couldn’t find the push destination. Verify the remote URL and your access to it."
        } else if diagnostics.contains("could not resolve host") || diagnostics.contains("could not resolve hostname") || diagnostics.contains("failed to connect") {
            errorDescription = "Git couldn’t connect to the remote. Check your connection and the remote address."
        } else if interrupted {
            errorDescription = "Git lost contact with the remote. Check the branch on the remote before retrying, since the push may have reached it."
        } else if diagnostics.contains("src refspec") && diagnostics.contains("does not match any") {
            errorDescription = "Git couldn’t find a commit to push for this branch. Check that the branch exists and has a commit."
        } else if remoteRejected {
            errorDescription = "The remote rejected the push. Review the server’s reason in Git’s output."
        } else {
            errorDescription = "Git couldn’t complete the push. Open Git’s output for the error from the command or a local hook."
        }
    }
}
