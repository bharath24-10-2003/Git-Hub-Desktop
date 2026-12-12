// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct EnablePullRequestAutoMergeMutation: GraphQLMutation {
  public static let operationName: String = "EnablePullRequestAutoMerge"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"mutation EnablePullRequestAutoMerge($input: EnablePullRequestAutoMergeInput!) { enablePullRequestAutoMerge(input: $input) { __typename pullRequest { __typename id } } }"#
    ))

  public var input: EnablePullRequestAutoMergeInput

  public init(input: EnablePullRequestAutoMergeInput) {
    self.input = input
  }

  @_spi(Unsafe) public var __variables: Variables? { ["input": input] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Mutation }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("enablePullRequestAutoMerge", EnablePullRequestAutoMerge?.self, arguments: ["input": .variable("input")]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      EnablePullRequestAutoMergeMutation.Data.self
    ] }

    public var enablePullRequestAutoMerge: EnablePullRequestAutoMerge? { __data["enablePullRequestAutoMerge"] }

    /// EnablePullRequestAutoMerge
    nonisolated public struct EnablePullRequestAutoMerge: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.EnablePullRequestAutoMergePayload }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("pullRequest", PullRequest?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        EnablePullRequestAutoMergeMutation.Data.EnablePullRequestAutoMerge.self
      ] }

      public var pullRequest: PullRequest? { __data["pullRequest"] }

      /// EnablePullRequestAutoMerge.PullRequest
      nonisolated public struct PullRequest: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", GitHubGraphQL.ID.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          EnablePullRequestAutoMergeMutation.Data.EnablePullRequestAutoMerge.PullRequest.self
        ] }

        public var id: GitHubGraphQL.ID { __data["id"] }
      }
    }
  }
}
