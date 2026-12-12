// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct DequeuePullRequestMutation: GraphQLMutation {
  public static let operationName: String = "DequeuePullRequest"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"mutation DequeuePullRequest($input: DequeuePullRequestInput!) { dequeuePullRequest(input: $input) { __typename mergeQueueEntry { __typename id } } }"#
    ))

  public var input: DequeuePullRequestInput

  public init(input: DequeuePullRequestInput) {
    self.input = input
  }

  @_spi(Unsafe) public var __variables: Variables? { ["input": input] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Mutation }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("dequeuePullRequest", DequeuePullRequest?.self, arguments: ["input": .variable("input")]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      DequeuePullRequestMutation.Data.self
    ] }

    public var dequeuePullRequest: DequeuePullRequest? { __data["dequeuePullRequest"] }

    /// DequeuePullRequest
    nonisolated public struct DequeuePullRequest: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.DequeuePullRequestPayload }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("mergeQueueEntry", MergeQueueEntry?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        DequeuePullRequestMutation.Data.DequeuePullRequest.self
      ] }

      public var mergeQueueEntry: MergeQueueEntry? { __data["mergeQueueEntry"] }

      /// DequeuePullRequest.MergeQueueEntry
      nonisolated public struct MergeQueueEntry: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.MergeQueueEntry }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", GitHubGraphQL.ID.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          DequeuePullRequestMutation.Data.DequeuePullRequest.MergeQueueEntry.self
        ] }

        public var id: GitHubGraphQL.ID { __data["id"] }
      }
    }
  }
}
