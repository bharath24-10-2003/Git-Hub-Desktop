// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct PullRequestChecksQuery: GraphQLQuery {
  public static let operationName: String = "PullRequestChecks"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"query PullRequestChecks($owner: String!, $name: String!, $number: Int!, $head: GitObjectID!, $cursor: String) { repository(owner: $owner, name: $name) { __typename object(oid: $head) { __typename ... on Commit { statusCheckRollup { __typename contexts(first: 50, after: $cursor) { __typename nodes { __typename ... on CheckRun { id name detailsUrl conclusion status isRequired(pullRequestNumber: $number) checkSuite { __typename workflowRun { __typename workflow { __typename name } } } } ... on StatusContext { id context targetUrl state isRequired(pullRequestNumber: $number) } } pageInfo { __typename ...PullRequestPageInfo } } } } } } }"#,
      fragments: [PullRequestPageInfo.self]
    ))

  public var owner: String
  public var name: String
  public var number: Int32
  public var head: GitObjectID
  public var cursor: GraphQLNullable<String>

  public init(
    owner: String,
    name: String,
    number: Int32,
    head: GitObjectID,
    cursor: GraphQLNullable<String>
  ) {
    self.owner = owner
    self.name = name
    self.number = number
    self.head = head
    self.cursor = cursor
  }

  @_spi(Unsafe) public var __variables: Variables? { [
    "owner": owner,
    "name": name,
    "number": number,
    "head": head,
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
      PullRequestChecksQuery.Data.self
    ] }

    public var repository: Repository? { __data["repository"] }

    /// Repository
    nonisolated public struct Repository: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Repository }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("object", Object?.self, arguments: ["oid": .variable("head")]),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PullRequestChecksQuery.Data.Repository.self
      ] }

      public var object: Object? { __data["object"] }

      /// Repository.Object
      nonisolated public struct Object: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Interfaces.GitObject }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .inlineFragment(AsCommit.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PullRequestChecksQuery.Data.Repository.Object.self
        ] }

        public var asCommit: AsCommit? { _asInlineFragment() }

        /// Repository.Object.AsCommit
        nonisolated public struct AsCommit: GitHubGraphQL.InlineFragment {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          public typealias RootEntityType = PullRequestChecksQuery.Data.Repository.Object
          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Commit }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("statusCheckRollup", StatusCheckRollup?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestChecksQuery.Data.Repository.Object.self,
            PullRequestChecksQuery.Data.Repository.Object.AsCommit.self
          ] }

          public var statusCheckRollup: StatusCheckRollup? { __data["statusCheckRollup"] }

          /// Repository.Object.AsCommit.StatusCheckRollup
          nonisolated public struct StatusCheckRollup: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.StatusCheckRollup }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("contexts", Contexts.self, arguments: [
                "first": 50,
                "after": .variable("cursor")
              ]),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.self
            ] }

            public var contexts: Contexts { __data["contexts"] }

            /// Repository.Object.AsCommit.StatusCheckRollup.Contexts
            nonisolated public struct Contexts: GitHubGraphQL.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.StatusCheckRollupContextConnection }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .field("nodes", [Node?]?.self),
                .field("pageInfo", PageInfo.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.self
              ] }

              public var nodes: [Node?]? { __data["nodes"] }
              public var pageInfo: PageInfo { __data["pageInfo"] }

              /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node
              nonisolated public struct Node: GitHubGraphQL.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Unions.StatusCheckRollupContext }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .inlineFragment(AsCheckRun.self),
                  .inlineFragment(AsStatusContext.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.self
                ] }

                public var asCheckRun: AsCheckRun? { _asInlineFragment() }
                public var asStatusContext: AsStatusContext? { _asInlineFragment() }

                /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun
                nonisolated public struct AsCheckRun: GitHubGraphQL.InlineFragment {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  public typealias RootEntityType = PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node
                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.CheckRun }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("id", GitHubGraphQL.ID.self),
                    .field("name", String.self),
                    .field("detailsUrl", GitHubGraphQL.URI?.self),
                    .field("conclusion", GraphQLEnum<GitHubGraphQL.CheckConclusionState>?.self),
                    .field("status", GraphQLEnum<GitHubGraphQL.CheckStatusState>.self),
                    .field("isRequired", Bool.self, arguments: ["pullRequestNumber": .variable("number")]),
                    .field("checkSuite", CheckSuite.self),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.self,
                    PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.self
                  ] }

                  public var id: GitHubGraphQL.ID { __data["id"] }
                  public var name: String { __data["name"] }
                  public var detailsUrl: GitHubGraphQL.URI? { __data["detailsUrl"] }
                  public var conclusion: GraphQLEnum<GitHubGraphQL.CheckConclusionState>? { __data["conclusion"] }
                  public var status: GraphQLEnum<GitHubGraphQL.CheckStatusState> { __data["status"] }
                  public var isRequired: Bool { __data["isRequired"] }
                  public var checkSuite: CheckSuite { __data["checkSuite"] }

                  /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.CheckSuite
                  nonisolated public struct CheckSuite: GitHubGraphQL.SelectionSet {
                    @_spi(Unsafe) public let __data: DataDict
                    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.CheckSuite }
                    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                      .field("__typename", String.self),
                      .field("workflowRun", WorkflowRun?.self),
                    ] }
                    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                      PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.CheckSuite.self
                    ] }

                    public var workflowRun: WorkflowRun? { __data["workflowRun"] }

                    /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.CheckSuite.WorkflowRun
                    nonisolated public struct WorkflowRun: GitHubGraphQL.SelectionSet {
                      @_spi(Unsafe) public let __data: DataDict
                      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.WorkflowRun }
                      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                        .field("__typename", String.self),
                        .field("workflow", Workflow.self),
                      ] }
                      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                        PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.CheckSuite.WorkflowRun.self
                      ] }

                      public var workflow: Workflow { __data["workflow"] }

                      /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.CheckSuite.WorkflowRun.Workflow
                      nonisolated public struct Workflow: GitHubGraphQL.SelectionSet {
                        @_spi(Unsafe) public let __data: DataDict
                        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Workflow }
                        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                          .field("__typename", String.self),
                          .field("name", String.self),
                        ] }
                        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                          PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsCheckRun.CheckSuite.WorkflowRun.Workflow.self
                        ] }

                        public var name: String { __data["name"] }
                      }
                    }
                  }
                }

                /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsStatusContext
                nonisolated public struct AsStatusContext: GitHubGraphQL.InlineFragment {
                  @_spi(Unsafe) public let __data: DataDict
                  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                  public typealias RootEntityType = PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node
                  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.StatusContext }
                  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                    .field("id", GitHubGraphQL.ID.self),
                    .field("context", String.self),
                    .field("targetUrl", GitHubGraphQL.URI?.self),
                    .field("state", GraphQLEnum<GitHubGraphQL.StatusState>.self),
                    .field("isRequired", Bool.self, arguments: ["pullRequestNumber": .variable("number")]),
                  ] }
                  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                    PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.self,
                    PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.Node.AsStatusContext.self
                  ] }

                  public var id: GitHubGraphQL.ID { __data["id"] }
                  public var context: String { __data["context"] }
                  public var targetUrl: GitHubGraphQL.URI? { __data["targetUrl"] }
                  public var state: GraphQLEnum<GitHubGraphQL.StatusState> { __data["state"] }
                  public var isRequired: Bool { __data["isRequired"] }
                }
              }

              /// Repository.Object.AsCommit.StatusCheckRollup.Contexts.PageInfo
              nonisolated public struct PageInfo: GitHubGraphQL.SelectionSet {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PageInfo }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("__typename", String.self),
                  .fragment(PullRequestPageInfo.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestChecksQuery.Data.Repository.Object.AsCommit.StatusCheckRollup.Contexts.PageInfo.self,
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
  }
}
