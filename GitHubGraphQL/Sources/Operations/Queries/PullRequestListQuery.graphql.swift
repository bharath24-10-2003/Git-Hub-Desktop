// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct PullRequestListQuery: GraphQLQuery {
  public static let operationName: String = "PullRequestList"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"query PullRequestList($owner: String!, $name: String!, $states: [PullRequestState!]!, $cursor: String) { repository(owner: $owner, name: $name) { __typename pullRequests( first: 40 after: $cursor states: $states orderBy: { field: UPDATED_AT, direction: DESC } ) { __typename nodes { __typename ...PullRequestSummaryFields } pageInfo { __typename ...PullRequestPageInfo } } } }"#,
      fragments: [PullRequestPageInfo.self, PullRequestSummaryFields.self]
    ))

  public var owner: String
  public var name: String
  public var states: [GraphQLEnum<PullRequestState>]
  public var cursor: GraphQLNullable<String>

  public init(
    owner: String,
    name: String,
    states: [GraphQLEnum<PullRequestState>],
    cursor: GraphQLNullable<String>
  ) {
    self.owner = owner
    self.name = name
    self.states = states
    self.cursor = cursor
  }

  @_spi(Unsafe) public var __variables: Variables? { [
    "owner": owner,
    "name": name,
    "states": states,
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
      PullRequestListQuery.Data.self
    ] }

    public var repository: Repository? { __data["repository"] }

    /// Repository
    nonisolated public struct Repository: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Repository }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("pullRequests", PullRequests.self, arguments: [
          "first": 40,
          "after": .variable("cursor"),
          "states": .variable("states"),
          "orderBy": [
            "field": "UPDATED_AT",
            "direction": "DESC"
          ]
        ]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PullRequestListQuery.Data.Repository.self
      ] }

      public var pullRequests: PullRequests { __data["pullRequests"] }

      /// Repository.PullRequests
      nonisolated public struct PullRequests: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestConnection }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("nodes", [Node?]?.self),
          .field("pageInfo", PageInfo.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PullRequestListQuery.Data.Repository.PullRequests.self
        ] }

        public var nodes: [Node?]? { __data["nodes"] }
        public var pageInfo: PageInfo { __data["pageInfo"] }

        /// Repository.PullRequests.Node
        nonisolated public struct Node: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .fragment(PullRequestSummaryFields.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestListQuery.Data.Repository.PullRequests.Node.self,
            PullRequestSummaryFields.self
          ] }

          public var number: Int { __data["number"] }
          public var title: String { __data["title"] }
          public var state: GraphQLEnum<GitHubGraphQL.PullRequestState> { __data["state"] }
          public var isDraft: Bool { __data["isDraft"] }
          public var updatedAt: GitHubGraphQL.DateTime { __data["updatedAt"] }
          public var author: Author? { __data["author"] }

          public struct Fragments: FragmentContainer {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            public var pullRequestSummaryFields: PullRequestSummaryFields { _toFragment() }
          }

          public typealias Author = PullRequestSummaryFields.Author
        }

        /// Repository.PullRequests.PageInfo
        nonisolated public struct PageInfo: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PageInfo }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .fragment(PullRequestPageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestListQuery.Data.Repository.PullRequests.PageInfo.self,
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
