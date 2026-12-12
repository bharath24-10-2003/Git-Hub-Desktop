// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct ResolvePullRequestThreadMutation: GraphQLMutation {
  public static let operationName: String = "ResolvePullRequestThread"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"mutation ResolvePullRequestThread($input: ResolveReviewThreadInput!) { resolveReviewThread(input: $input) { __typename thread { __typename id } } }"#
    ))

  public var input: ResolveReviewThreadInput

  public init(input: ResolveReviewThreadInput) {
    self.input = input
  }

  @_spi(Unsafe) public var __variables: Variables? { ["input": input] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Mutation }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("resolveReviewThread", ResolveReviewThread?.self, arguments: ["input": .variable("input")]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      ResolvePullRequestThreadMutation.Data.self
    ] }

    public var resolveReviewThread: ResolveReviewThread? { __data["resolveReviewThread"] }

    /// ResolveReviewThread
    nonisolated public struct ResolveReviewThread: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.ResolveReviewThreadPayload }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("thread", Thread?.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        ResolvePullRequestThreadMutation.Data.ResolveReviewThread.self
      ] }

      public var thread: Thread? { __data["thread"] }

      /// ResolveReviewThread.Thread
      nonisolated public struct Thread: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestReviewThread }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", GitHubGraphQL.ID.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          ResolvePullRequestThreadMutation.Data.ResolveReviewThread.Thread.self
        ] }

        public var id: GitHubGraphQL.ID { __data["id"] }
      }
    }
  }
}
