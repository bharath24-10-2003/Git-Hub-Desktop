// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct PullRequestCommitsQuery: GraphQLQuery {
  public static let operationName: String = "PullRequestCommits"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"query PullRequestCommits($owner: String!, $name: String!, $number: Int!, $cursor: String) { repository(owner: $owner, name: $name) { __typename pullRequest(number: $number) { __typename commits(first: 100, after: $cursor) { __typename nodes { __typename commit { __typename oid headline: messageHeadline url author { __typename name date } } } pageInfo { __typename ...PullRequestPageInfo } } } } }"#,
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
      PullRequestCommitsQuery.Data.self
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
        PullRequestCommitsQuery.Data.Repository.self
      ] }

      public var pullRequest: PullRequest? { __data["pullRequest"] }

      /// Repository.PullRequest
      nonisolated public struct PullRequest: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("commits", Commits.self, arguments: [
            "first": 100,
            "after": .variable("cursor")
          ]),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PullRequestCommitsQuery.Data.Repository.PullRequest.self
        ] }

        public var commits: Commits { __data["commits"] }

        /// Repository.PullRequest.Commits
        nonisolated public struct Commits: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestCommitConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("nodes", [Node?]?.self),
            .field("pageInfo", PageInfo.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestCommitsQuery.Data.Repository.PullRequest.Commits.self
          ] }

          public var nodes: [Node?]? { __data["nodes"] }
          public var pageInfo: PageInfo { __data["pageInfo"] }

          /// Repository.PullRequest.Commits.Node
          nonisolated public struct Node: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequestCommit }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("commit", Commit.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestCommitsQuery.Data.Repository.PullRequest.Commits.Node.self
            ] }

            public var commit: Commit { __data["commit"] }

            /// Repository.PullRequest.Commits.Node.Commit
            nonisolated public struct Commit: GitHubGraphQL.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Commit }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("oid", GitHubGraphQL.GitObjectID.self),
                .field("messageHeadline", alias: "headline", String.self),
                .field("url", GitHubGraphQL.URI.self),
                .field("author", Author?.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PullRequestCommitsQuery.Data.Repository.PullRequest.Commits.Node.Commit.self
              ] }

              public var oid: GitHubGraphQL.GitObjectID { __data["oid"] }
              public var headline: String { __data["headline"] }
              public var url: GitHubGraphQL.URI { __data["url"] }
              public var author: Author? { __data["author"] }

              /// Repository.PullRequest.Commits.Node.Commit.Author
              nonisolated public struct Author: GitHubGraphQL.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.GitActor }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .field("name", String?.self),
                  .field("date", GitHubGraphQL.GitTimestamp?.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestCommitsQuery.Data.Repository.PullRequest.Commits.Node.Commit.Author.self
                ] }

                public var name: String? { __data["name"] }
                public var date: GitHubGraphQL.GitTimestamp? { __data["date"] }
              }
            }
          }

          /// Repository.PullRequest.Commits.PageInfo
          nonisolated public struct PageInfo: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PageInfo }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .fragment(PullRequestPageInfo.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestCommitsQuery.Data.Repository.PullRequest.Commits.PageInfo.self,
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
