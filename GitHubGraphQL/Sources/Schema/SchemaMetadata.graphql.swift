// @generated
// This file was automatically generated and should not be edited.

import ApolloAPI

nonisolated public protocol SelectionSet: ApolloAPI.SelectionSet & ApolloAPI.RootSelectionSet & Swift.CustomDebugStringConvertible
where Schema == GitHubGraphQL.SchemaMetadata {}

nonisolated public protocol InlineFragment: ApolloAPI.SelectionSet & ApolloAPI.InlineFragment & Swift.CustomDebugStringConvertible
where Schema == GitHubGraphQL.SchemaMetadata {}

nonisolated public protocol MutableSelectionSet: ApolloAPI.MutableRootSelectionSet & Swift.CustomDebugStringConvertible
where Schema == GitHubGraphQL.SchemaMetadata {}

nonisolated public protocol MutableInlineFragment: ApolloAPI.MutableSelectionSet & ApolloAPI.InlineFragment & Swift.CustomDebugStringConvertible
where Schema == GitHubGraphQL.SchemaMetadata {}

nonisolated public enum SchemaMetadata: ApolloAPI.SchemaMetadata {
  public static let configuration: any ApolloAPI.SchemaConfiguration.Type = SchemaConfiguration.self

  private static let objectTypeMap: [String: ApolloAPI.Object] = [
    "AutoMergeRequest": GitHubGraphQL.Objects.AutoMergeRequest,
    "Bot": GitHubGraphQL.Objects.Bot,
    "CheckRun": GitHubGraphQL.Objects.CheckRun,
    "CheckSuite": GitHubGraphQL.Objects.CheckSuite,
    "Commit": GitHubGraphQL.Objects.Commit,
    "ConvertPullRequestToDraftPayload": GitHubGraphQL.Objects.ConvertPullRequestToDraftPayload,
    "DequeuePullRequestPayload": GitHubGraphQL.Objects.DequeuePullRequestPayload,
    "DisablePullRequestAutoMergePayload": GitHubGraphQL.Objects.DisablePullRequestAutoMergePayload,
    "EnablePullRequestAutoMergePayload": GitHubGraphQL.Objects.EnablePullRequestAutoMergePayload,
    "EnqueuePullRequestPayload": GitHubGraphQL.Objects.EnqueuePullRequestPayload,
    "EnterpriseTeam": GitHubGraphQL.Objects.EnterpriseTeam,
    "GitActor": GitHubGraphQL.Objects.GitActor,
    "Label": GitHubGraphQL.Objects.Label,
    "LabelConnection": GitHubGraphQL.Objects.LabelConnection,
    "Mannequin": GitHubGraphQL.Objects.Mannequin,
    "MarkPullRequestReadyForReviewPayload": GitHubGraphQL.Objects.MarkPullRequestReadyForReviewPayload,
    "MergeQueueEntry": GitHubGraphQL.Objects.MergeQueueEntry,
    "Milestone": GitHubGraphQL.Objects.Milestone,
    "Mutation": GitHubGraphQL.Objects.Mutation,
    "PageInfo": GitHubGraphQL.Objects.PageInfo,
    "PullRequest": GitHubGraphQL.Objects.PullRequest,
    "PullRequestCommit": GitHubGraphQL.Objects.PullRequestCommit,
    "PullRequestCommitConnection": GitHubGraphQL.Objects.PullRequestCommitConnection,
    "PullRequestConnection": GitHubGraphQL.Objects.PullRequestConnection,
    "PullRequestReviewComment": GitHubGraphQL.Objects.PullRequestReviewComment,
    "PullRequestReviewCommentConnection": GitHubGraphQL.Objects.PullRequestReviewCommentConnection,
    "PullRequestReviewThread": GitHubGraphQL.Objects.PullRequestReviewThread,
    "PullRequestReviewThreadConnection": GitHubGraphQL.Objects.PullRequestReviewThreadConnection,
    "Query": GitHubGraphQL.Objects.Query,
    "Repository": GitHubGraphQL.Objects.Repository,
    "ResolveReviewThreadPayload": GitHubGraphQL.Objects.ResolveReviewThreadPayload,
    "ReviewRequest": GitHubGraphQL.Objects.ReviewRequest,
    "ReviewRequestConnection": GitHubGraphQL.Objects.ReviewRequestConnection,
    "StatusCheckRollup": GitHubGraphQL.Objects.StatusCheckRollup,
    "StatusCheckRollupContextConnection": GitHubGraphQL.Objects.StatusCheckRollupContextConnection,
    "StatusContext": GitHubGraphQL.Objects.StatusContext,
    "Team": GitHubGraphQL.Objects.Team,
    "UnresolveReviewThreadPayload": GitHubGraphQL.Objects.UnresolveReviewThreadPayload,
    "User": GitHubGraphQL.Objects.User,
    "UserConnection": GitHubGraphQL.Objects.UserConnection,
    "Workflow": GitHubGraphQL.Objects.Workflow,
    "WorkflowRun": GitHubGraphQL.Objects.WorkflowRun
  ]

  @_spi(Execution) public static func objectType(forTypename typename: String) -> ApolloAPI.Object? {
    objectTypeMap[typename]
  }
}

nonisolated public enum Objects {}
nonisolated public enum Interfaces {}
nonisolated public enum Unions {}
