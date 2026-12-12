// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct PullRequestReviewThreadsQuery: GraphQLQuery {
  public static let operationName: String = "PullRequestReviewThreads"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"query PullRequestReviewThreads($owner: String!, $name: String!, $number: Int!, $cursor: String) { repository(owner: $owner, name: $name) { __typename pullRequest(number: $number) { __typename reviewThreads(first: 50, after: $cursor) { __typename nodes { __typename id isResolved isOutdated viewerCanReply viewerCanResolve viewerCanUnresolve comments(first: 1) { __typename nodes { __typename id } } } pageInfo { __typename ...PullRequestPageInfo } } } } }"#,
      fragments: [PullRequestPageInfo.self]
    ))

  public var owner: String
  public var name: String
  public var number: Int32
  public var cursor: GraphQLNullable<String>

  public init(
    owner: String,
    name: String,
    number: Int32,
    cursor: GraphQLNullable<String>
  ) {
    self.owner = owner
    self.name = name
    self.number = number
    self.cursor = cursor
  }

  @_spi(Unsafe) public var __variables: Variables? { [
    "owner": owner,
    "name": name,
    "number": number,
    "cursor": cursor
  ] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Query }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("repository", Repository?.self, arguments: [
        "owner": .variable("owner"),
        "name": .variable("name")
      ]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      PullRequestReviewThreadsQuery.Data.self
    ] }

    public var repository: Repository? { __data["repository"] }

    /// Repository
    nonisolated public struct Repository: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Repository }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("pullRequest", PullRequest?.self, arguments: ["number": .variable("number")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PullRequestReviewThreadsQuery.Data.Repository.self
      ] }

      public var pullRequest: PullRequest? { __data["pullRequest"] }

      /// Repository.PullRequest
      nonisolated public struct PullRequest: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("reviewThreads", ReviewThreads.self, arguments: [
            "first": 50,
            "after": .variable("cursor")
          ]),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PullRequestReviewThreadsQuery.Data.Repository.PullRequest.self
        ] }

        public var reviewThreads: ReviewThreads { __data["reviewThreads"] }

        /// Repository.PullRequest.ReviewThreads
        nonisolated public struct ReviewThreads: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestReviewThreadConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("nodes", [Node?]?.self),
            .field("pageInfo", PageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestReviewThreadsQuery.Data.Repository.PullRequest.ReviewThreads.self
          ] }

          public var nodes: [Node?]? { __data["nodes"] }
          public var pageInfo: PageInfo { __data["pageInfo"] }

          /// Repository.PullRequest.ReviewThreads.Node
          nonisolated public struct Node: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestReviewThread }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("id", GitHubGraphQL.ID.self),
              .field("isResolved", Bool.self),
              .field("isOutdated", Bool.self),
              .field("viewerCanReply", Bool.self),
              .field("viewerCanResolve", Bool.self),
              .field("viewerCanUnresolve", Bool.self),
              .field("comments", Comments.self, arguments: ["first": 1]),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestReviewThreadsQuery.Data.Repository.PullRequest.ReviewThreads.Node.self
            ] }

            public var id: GitHubGraphQL.ID { __data["id"] }
            public var isResolved: Bool { __data["isResolved"] }
            public var isOutdated: Bool { __data["isOutdated"] }
            public var viewerCanReply: Bool { __data["viewerCanReply"] }
            public var viewerCanResolve: Bool { __data["viewerCanResolve"] }
            public var viewerCanUnresolve: Bool { __data["viewerCanUnresolve"] }
            public var comments: Comments { __data["comments"] }

            /// Repository.PullRequest.ReviewThreads.Node.Comments
            nonisolated public struct Comments: GitHubGraphQL.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestReviewCommentConnection }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("nodes", [Node?]?.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PullRequestReviewThreadsQuery.Data.Repository.PullRequest.ReviewThreads.Node.Comments.self
              ] }

              public var nodes: [Node?]? { __data["nodes"] }

              /// Repository.PullRequest.ReviewThreads.Node.Comments.Node
              nonisolated public struct Node: GitHubGraphQL.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestReviewComment }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("id", GitHubGraphQL.ID.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestReviewThreadsQuery.Data.Repository.PullRequest.ReviewThreads.Node.Comments.Node.self
                ] }

                public var id: GitHubGraphQL.ID { __data["id"] }
              }
            }
          }

          /// Repository.PullRequest.ReviewThreads.PageInfo
          nonisolated public struct PageInfo: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PageInfo }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(PullRequestPageInfo.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestReviewThreadsQuery.Data.Repository.PullRequest.ReviewThreads.PageInfo.self,
              PullRequestPageInfo.self
            ] }

            public var endCursor: String? { __data["endCursor"] }
            public var hasNextPage: Bool { __data["hasNextPage"] }

            public struct Fragments: FragmentContainer {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              public var pullRequestPageInfo: PullRequestPageInfo { _toFragment() }
            }
          }
        }
      }
    }
  }
}
