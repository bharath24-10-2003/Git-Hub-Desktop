# Pull request design audit and implementation plan

## Summary

**Original screen rating — Critical issues.** The SwiftUI macOS screen is for developers reviewing and landing a change. The title, branch route, and current merge decision should answer where the change will land and what needs attention. In the original screen, large list cards competed with the selected PR and the comment footer hid repository-level actions.

The audit covers the PR list, selection, details, creation, review flow, and merge actions in the workspace. It uses the original window and accessibility tree alongside the SwiftUI source. Line references to the original screen use the baseline at `b42cbf0`.

## Critical

- **The comment composer lacked a programmatic label.** The `TextEditor` used an overlay for its empty prompt, and the state picker had an empty label. Give each control a persistent purpose and a programmatic label. The rebuilt screen labels both controls and uses native selection for the PR and file lists. `GitHubPullRequestsView.swift:233,423` · `accessibility.md › Vision` asks designers to “Describe your app’s interface and content for VoiceOver.”
- **Three columns required at least 780 points within the PR area.** The original split declared a 280-point list and a 420-point detail minimum. Within the detail, Files required a 200-point list plus a 300-point diff. That places the Files workflow under structural pressure before app spacing or the repository sidebar. The rebuilt PR and file workspaces switch to one pane with a visible Back control below their split thresholds. `GitHubPullRequestsView.swift:100,776` · `layout.md › Adaptability` asks for layouts that “adapt gracefully and consistently.”

## Improvements

- **High · Merge readiness was missing from the decision point.** The summary fetched merge state, while all three merge methods remained available for any open PR. Move the latest GitHub merge state beside the branch route. Show conflicts, draft status, required review, check status, auto-merge, and queue status where applicable. Offer repository-enabled merge methods and confirm the destination and reviewed commit. `GitHubPullRequestsView.swift:310,459` · `feedback.md › Best practices` places feedback “near the items it describes.”
- **High · PR rows had four competing anchors.** The badge, title, card, and internal divider made each row heavy. Give the title primary weight and keep the number, state, and author on one supporting line. Use the native list selection highlight and reserve monospaced type for branches, SHAs, and code. `GitHubPullRequestsView.swift:155` · `layout.md › Visual hierarchy` says “Order content by relative importance.”
- **High · Repository actions appeared in the comment footer.** Reviewer management, close, merge, and posting all competed beside the editor. Keep posting with the comment and move lifecycle actions into the PR action menu. Keep merge choices near readiness. `GitHubPullRequestsView.swift:443–486` · `buttons.md › Style` recommends a prominent style for the most likely action.
- **Medium · Selection and refresh hid useful context.** The list refresh covered the list, and PR detail refresh cleared the title, selected file, and old results while requests ran. Keep loaded list rows visible during refresh. Show progress and errors where they apply, and ignore responses after the selection changes. `GitHubPullRequestsView.swift:210,931` · `feedback.md › Best practices` recommends integrating status feedback into the interface.
- **Medium · The header mixed link and identifier roles.** The underlined, blue PR number looked clickable and had no action, while the actual GitHub link sat across the header. Present the number as text and give browser links a named action. `GitHubPullRequestsView.swift:268,283` · `color.md › Best practices` calls for consistent use of color.
- **High · The API limited what the screen could show.** The list made a single capped read. Detail depended on the CLI’s aggregate arrays, and files were matched against parsed diff header paths. Page through PRs, commits, activity, and files using GitHub’s actual identifiers and paths. Surface GitHub’s return limit and unavailable patches in the file view. `GitHubCLIService.swift:112,121` · `GitHubPullRequestsView.swift:966,1066`. [GitHub pull request REST API](https://docs.github.com/en/rest/pulls/pulls)

## Craft and platform

Keep a split view where there is room, native selections, searchable file paths, Markdown descriptions, and the shared diff renderer. The distinguishing element is the branch route with its merge decision. It stays beside the title as reviewers move between conversation, commits, files, and checks. The large numbered list badge can go. The create editor uses the whole window, with a large writing area and separate branch and draft controls. Conversation entries use a single bordered panel that contains the author, message, and actions.

Use semantic system colors for surfaces, text, and separators. The selected PR uses the 26-point macOS Large Title style, section headings use Title 2, and conversation prose starts at 15 points and fills the available detail pane. Monospaced text identifies branches, filenames, PR numbers, and commit SHAs. Status and change counts use light and dark color variants with text and symbols, and Increase Contrast uses the primary system foreground. Validate macOS light, dark, Increase Contrast, and Reduce Transparency with resolved colors. Apple’s small-text contrast target is 4.5:1. `color.md › System colors` · `typography.md › Using system fonts` · `accessibility.md › Vision` · `designing-for-macos.md › Best practices`

```text
Split                                      Single pane
┌ Pull Requests ┬ #42 · Open         ⋯ ┐   ┌ ‹ Pull Requests     Refresh ┐
│ State Filter  │ PR title             │   │ #42 · Open                ⋯ │
│ Search        │ feature → develop    │   │ PR title                    │
│ PR list       │ Review Required      │   │ feature → develop           │
│               │ Conversation | …     │   │ Review Required             │
│ Load More     │ Active panel         │   │ Conversation | …            │
└───────────────┴──────────────────────┘   │ Active panel                │
                                           └─────────────────────────────┘
```

## Implemented in this change

- **Browse and inspect.** Cursor-paged Open, Closed, Merged, and All lists. Filter loaded results by title, number, or author. Inspect branch and fork names, author, timestamps, requested reviewers, labels, assignees, milestone, commits, changed files, patches, and CI results. Required checks have a text label, and results link to their source. [GitHub GraphQL pull requests](https://docs.github.com/en/graphql/reference/pulls), [GitHub GraphQL checks](https://docs.github.com/en/graphql/reference/checks)
- **Participate in review.** Post discussion comments, comment on a specific changed line, reply to line discussions, resolve or reopen threads, request and remove individual or team reviews, and submit a comment, approval, or change request. Individual reviewer lookup has an exact-login fallback. [GitHub issue comments](https://docs.github.com/en/rest/issues/comments), [GitHub review comments](https://docs.github.com/en/rest/pulls/comments), [GitHub reviews](https://docs.github.com/en/rest/pulls/reviews), [GitHub review requests](https://docs.github.com/en/rest/pulls/review-requests)
- **Manage and merge.** Create a PR from a published branch, edit its title and description, convert to or from draft, close or reopen, merge with an allowed method, toggle auto-merge, and join or leave a configured queue. GitHub authorizes mutations, and immediate merges, auto-merge, and queue entry are bound to the displayed head commit. [GitHub pull request REST API](https://docs.github.com/en/rest/pulls/pulls), [GitHub GraphQL pull requests](https://docs.github.com/en/graphql/reference/pulls)

## Plan for the remaining workflows

1. **Complete review sessions.** Create a pending review through the REST API and submit it when the reviewer is ready. Use GraphQL’s `addPullRequestReviewThread` to attach a multiline discussion to that pending review. Add edit and delete for eligible comments, outdated discussion navigation from Files, and viewed-file progress. Verify drafts survive a panel change and that stale line anchors reopen against the correct commit. [GitHub reviews](https://docs.github.com/en/rest/pulls/reviews), [GitHub GraphQL pull requests](https://docs.github.com/en/graphql/reference/pulls)
2. **Complete PR maintenance.** Use the Issues REST API for labels, assignees, and milestones, and the Pull Requests REST API for retargeting and update from base. Use `gh pr checkout` for local checkout. Use existing Git status and branch-switch handling for local changes. Add remote branch selection for fork PRs and paginated GitHub search scoped by `repo:` and `is:pr`. [GitHub search API](https://docs.github.com/en/rest/search/search#search-issues-and-pull-requests) Verify read-only, author, and maintainer behavior, including on forks. [GitHub issues API](https://docs.github.com/en/rest/issues), [GitHub pull request REST API](https://docs.github.com/en/rest/pulls/pulls), [GitHub CLI checkout](https://cli.github.com/manual/gh_pr_checkout)
3. **Complete checks and landing.** Use the Actions REST API to rerun eligible workflows or failed jobs with repository write access. External CI reruns depend on the provider’s API. Add failed-job navigation, custom merge commit title and body, and continued refresh while GitHub is computing mergeability or processing a queue. Test protected branches, required and optional checks, stale heads, merge restrictions, merge conflicts, asynchronous queue transitions, and lost permission. [GitHub workflows and runs](https://docs.github.com/en/rest/actions/workflow-runs), [GitHub pull request REST API](https://docs.github.com/en/rest/pulls/pulls)
4. **Verify the desktop flow.** Use a disposable GitHub repository with open, draft, fork, closed, and merged PRs. Exercise every write as author, reviewer, and maintainer. Check keyboard traversal, VoiceOver names and reading order, light and dark appearances, Increase Contrast, and minimum supported width. Verify long branch and file names, response failures, and a large PR with paginated results.

## Verification

The macOS Debug build passed. In the app, I opened a merged PR, read its accessible comment editor, opened a changed file, reached the checks panel, and checked the create form through cancellation. The Files panel and selected patch stayed open when the window narrowed, and Command–[ returned to the file list.

Read-only GitHub checks passed on this repository and on `cli/cli`. The public fixture returned two 40-item PR pages. Its PR #15310 returned 10 commits, 14 files, 12 reviews, 13 inline comments, 18 CI checks, and five review threads whose root IDs matched the REST comments. A patch fixture covered added and deleted lines, multiple hunks, and a missing final newline. Live write flows, full VoiceOver traversal, and appearance contrast measurement remain open. [Public GitHub CLI pull request #15310](https://github.com/cli/cli/pull/15310)

The typography pass built successfully and was inspected in the native dark-mode window at full and narrow widths. The four status colors reached at least 5.0:1 against the sampled light and dark reference backgrounds, including the status badge tint. Full light-appearance and VoiceOver traversal remain open.

The full-window composer and full-width conversation passed a native macOS check. The creator kept its window controls, focused the title field, enabled the draft action when the form was valid, and returned to the selected PR on Cancel. A long conversation scrolled through author headings and inline threads to the comment editor.
