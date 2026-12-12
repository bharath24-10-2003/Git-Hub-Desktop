// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct EnqueuePullRequestMutation: GraphQLMutation {
  public static let operationName: String = "EnqueuePullRequest"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"mutation EnqueuePullRequest($input: EnqueuePullRequestInput!) { enqueuePullRequest(input: $input) { __typename mergeQueueEntry { __typename id } } }"#
    ))

  public var input: EnqueuePullRequestInput

  public init(input: EnqueuePullRequestInput) {
    self.input = input
  }

  @_spi(Unsafe) public var __variables: Variables? { ["input": input] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Mutation }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("enqueuePullRequest", EnqueuePullRequest?.self, arguments: ["input": .variable("input")]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      EnqueuePullRequestMutation.Data.self
    ] }

    public var enqueuePullRequest: EnqueuePullRequest? { __data["enqueuePullRequest"] }

    /// EnqueuePullRequest
    nonisolated public struct EnqueuePullRequest: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.EnqueuePullRequestPayload }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("mergeQueueEntry", MergeQueueEntry?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        EnqueuePullRequestMutation.Data.EnqueuePullRequest.self
      ] }

      public var mergeQueueEntry: MergeQueueEntry? { __data["mergeQueueEntry"] }

      /// EnqueuePullRequest.MergeQueueEntry
      nonisolated public struct MergeQueueEntry: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.MergeQueueEntry }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", GitHubGraphQL.ID.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          EnqueuePullRequestMutation.Data.EnqueuePullRequest.MergeQueueEntry.self
        ] }

        public var id: GitHubGraphQL.ID { __data["id"] }
      }
    }
  }
}
