// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct DisablePullRequestAutoMergeMutation: GraphQLMutation {
  public static let operationName: String = "DisablePullRequestAutoMerge"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"mutation DisablePullRequestAutoMerge($input: DisablePullRequestAutoMergeInput!) { disablePullRequestAutoMerge(input: $input) { __typename pullRequest { __typename id } } }"#
    ))

  public var input: DisablePullRequestAutoMergeInput

  public init(input: DisablePullRequestAutoMergeInput) {
    self.input = input
  }

  @_spi(Unsafe) public var __variables: Variables? { ["input": input] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Mutation }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("disablePullRequestAutoMerge", DisablePullRequestAutoMerge?.self, arguments: ["input": .variable("input")]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      DisablePullRequestAutoMergeMutation.Data.self
    ] }

    public var disablePullRequestAutoMerge: DisablePullRequestAutoMerge? { __data["disablePullRequestAutoMerge"] }

    /// DisablePullRequestAutoMerge
    nonisolated public struct DisablePullRequestAutoMerge: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.DisablePullRequestAutoMergePayload }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("pullRequest", PullRequest?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        DisablePullRequestAutoMergeMutation.Data.DisablePullRequestAutoMerge.self
      ] }

      public var pullRequest: PullRequest? { __data["pullRequest"] }

      /// DisablePullRequestAutoMerge.PullRequest
      nonisolated public struct PullRequest: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", GitHubGraphQL.ID.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          DisablePullRequestAutoMergeMutation.Data.DisablePullRequestAutoMerge.PullRequest.self
        ] }

        public var id: GitHubGraphQL.ID { __data["id"] }
      }
    }
  }
}
