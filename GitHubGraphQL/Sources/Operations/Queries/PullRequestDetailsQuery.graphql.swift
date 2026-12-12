// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct PullRequestDetailsQuery: GraphQLQuery {
  public static let operationName: String = "PullRequestDetails"
  public static let operationDocument: ApolloAPI.OperationDocument = .init(
    definition: .init(
      #"query PullRequestDetails($owner: String!, $name: String!, $number: Int!) { viewer { __typename login } repository(owner: $owner, name: $name) { __typename pullRequest(number: $number) { __typename ...PullRequestSummaryFields id url body createdAt headRefOid headRefName headRepository { __typename nameWithOwner } baseRefName baseRefOid reviewDecision mergeStateStatus viewerCanClose viewerCanReopen viewerCanUpdate isInMergeQueue isMergeQueueEnabled viewerCanEnableAutoMerge viewerCanDisableAutoMerge autoMergeRequest { __typename mergeMethod } additions deletions changedFiles labels(first: 30) { __typename totalCount nodes { __typename name } } assignees(first: 30) { __typename totalCount nodes { __typename login } } milestone { __typename name: title } reviewRequests(first: 30) { __typename totalCount nodes { __typename requestedReviewer { __typename ... on User { login } ... on Bot { login } ... on Team { name: slug } ... on EnterpriseTeam { name: slug } ... on Mannequin { login } } } } repository { __typename viewerPermission mergeCommitAllowed squashMergeAllowed rebaseMergeAllowed } } } }"#,
      fragments: [PullRequestSummaryFields.self]
    ))

  public var owner: String
  public var name: String
  public var number: Int32

  public init(
    owner: String,
    name: String,
    number: Int32
  ) {
    self.owner = owner
    self.name = name
    self.number = number
  }

  @_spi(Unsafe) public var __variables: Variables? { [
    "owner": owner,
    "name": name,
    "number": number
  ] }

  nonisolated public struct Data: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Query }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("viewer", Viewer.self),
      .field("repository", Repository?.self, arguments: [
        "owner": .variable("owner"),
        "name": .variable("name")
      ]),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      PullRequestDetailsQuery.Data.self
    ] }

    public var viewer: Viewer { __data["viewer"] }
    public var repository: Repository? { __data["repository"] }

    /// Viewer
    nonisolated public struct Viewer: GitHubGraphQL.SelectionSet {
      @_spi(Unsafe) public let __data: DataDict
      @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

      @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.User }
      @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
        .field("__typename", String.self),
        .field("login", String.self),
      ] }
      @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
        PullRequestDetailsQuery.Data.Viewer.self
      ] }

      public var login: String { __data["login"] }
    }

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
        PullRequestDetailsQuery.Data.Repository.self
      ] }

      public var pullRequest: PullRequest? { __data["pullRequest"] }

      /// Repository.PullRequest
      nonisolated public struct PullRequest: GitHubGraphQL.SelectionSet {
        @_spi(Unsafe) public let __data: DataDict
        @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

        @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
        @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
          .field("__typename", String.self),
          .field("id", GitHubGraphQL.ID.self),
          .field("url", GitHubGraphQL.URI.self),
          .field("body", String.self),
          .field("createdAt", GitHubGraphQL.DateTime.self),
          .field("headRefOid", GitHubGraphQL.GitObjectID.self),
          .field("headRefName", String.self),
          .field("headRepository", HeadRepository?.self),
          .field("baseRefName", String.self),
          .field("baseRefOid", GitHubGraphQL.GitObjectID.self),
          .field("reviewDecision", GraphQLEnum<GitHubGraphQL.PullRequestReviewDecision>?.self),
          .field("mergeStateStatus", GraphQLEnum<GitHubGraphQL.MergeStateStatus>.self),
          .field("viewerCanClose", Bool.self),
          .field("viewerCanReopen", Bool.self),
          .field("viewerCanUpdate", Bool.self),
          .field("isInMergeQueue", Bool.self),
          .field("isMergeQueueEnabled", Bool.self),
          .field("viewerCanEnableAutoMerge", Bool.self),
          .field("viewerCanDisableAutoMerge", Bool.self),
          .field("autoMergeRequest", AutoMergeRequest?.self),
          .field("additions", Int.self),
          .field("deletions", Int.self),
          .field("changedFiles", Int.self),
          .field("labels", Labels?.self, arguments: ["first": 30]),
          .field("assignees", Assignees.self, arguments: ["first": 30]),
          .field("milestone", Milestone?.self),
          .field("reviewRequests", ReviewRequests?.self, arguments: ["first": 30]),
          .field("repository", Repository.self),
          .fragment(PullRequestSummaryFields.self),
        ] }
        @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
          PullRequestDetailsQuery.Data.Repository.PullRequest.self,
          PullRequestSummaryFields.self
        ] }

        public var id: GitHubGraphQL.ID { __data["id"] }
        public var url: GitHubGraphQL.URI { __data["url"] }
        public var body: String { __data["body"] }
        public var createdAt: GitHubGraphQL.DateTime { __data["createdAt"] }
        public var headRefOid: GitHubGraphQL.GitObjectID { __data["headRefOid"] }
        public var headRefName: String { __data["headRefName"] }
        public var headRepository: HeadRepository? { __data["headRepository"] }
        public var baseRefName: String { __data["baseRefName"] }
        public var baseRefOid: GitHubGraphQL.GitObjectID { __data["baseRefOid"] }
        public var reviewDecision: GraphQLEnum<GitHubGraphQL.PullRequestReviewDecision>? { __data["reviewDecision"] }
        public var mergeStateStatus: GraphQLEnum<GitHubGraphQL.MergeStateStatus> { __data["mergeStateStatus"] }
        public var viewerCanClose: Bool { __data["viewerCanClose"] }
        public var viewerCanReopen: Bool { __data["viewerCanReopen"] }
        public var viewerCanUpdate: Bool { __data["viewerCanUpdate"] }
        public var isInMergeQueue: Bool { __data["isInMergeQueue"] }
        public var isMergeQueueEnabled: Bool { __data["isMergeQueueEnabled"] }
        public var viewerCanEnableAutoMerge: Bool { __data["viewerCanEnableAutoMerge"] }
        public var viewerCanDisableAutoMerge: Bool { __data["viewerCanDisableAutoMerge"] }
        public var autoMergeRequest: AutoMergeRequest? { __data["autoMergeRequest"] }
        public var additions: Int { __data["additions"] }
        public var deletions: Int { __data["deletions"] }
        public var changedFiles: Int { __data["changedFiles"] }
        public var labels: Labels? { __data["labels"] }
        public var assignees: Assignees { __data["assignees"] }
        public var milestone: Milestone? { __data["milestone"] }
        public var reviewRequests: ReviewRequests? { __data["reviewRequests"] }
        public var repository: Repository { __data["repository"] }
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

        /// Repository.PullRequest.HeadRepository
        nonisolated public struct HeadRepository: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Repository }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("nameWithOwner", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.HeadRepository.self
          ] }

          public var nameWithOwner: String { __data["nameWithOwner"] }
        }

        /// Repository.PullRequest.AutoMergeRequest
        nonisolated public struct AutoMergeRequest: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.AutoMergeRequest }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("mergeMethod", GraphQLEnum<GitHubGraphQL.PullRequestMergeMethod>.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.AutoMergeRequest.self
          ] }

          public var mergeMethod: GraphQLEnum<GitHubGraphQL.PullRequestMergeMethod> { __data["mergeMethod"] }
        }

        /// Repository.PullRequest.Labels
        nonisolated public struct Labels: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.LabelConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("totalCount", Int.self),
            .field("nodes", [Node?]?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.Labels.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
          public var nodes: [Node?]? { __data["nodes"] }

          /// Repository.PullRequest.Labels.Node
          nonisolated public struct Node: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Label }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("name", String.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestDetailsQuery.Data.Repository.PullRequest.Labels.Node.self
            ] }

            public var name: String { __data["name"] }
          }
        }

        /// Repository.PullRequest.Assignees
        nonisolated public struct Assignees: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.UserConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("totalCount", Int.self),
            .field("nodes", [Node?]?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.Assignees.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
          public var nodes: [Node?]? { __data["nodes"] }

          /// Repository.PullRequest.Assignees.Node
          nonisolated public struct Node: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.User }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("login", String.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestDetailsQuery.Data.Repository.PullRequest.Assignees.Node.self
            ] }

            public var login: String { __data["login"] }
          }
        }

        /// Repository.PullRequest.Milestone
        nonisolated public struct Milestone: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Milestone }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("title", alias: "name", String.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.Milestone.self
          ] }

          public var name: String { __data["name"] }
        }

        /// Repository.PullRequest.ReviewRequests
        nonisolated public struct ReviewRequests: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.ReviewRequestConnection }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("totalCount", Int.self),
            .field("nodes", [Node?]?.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.self
          ] }

          public var totalCount: Int { __data["totalCount"] }
          public var nodes: [Node?]? { __data["nodes"] }

          /// Repository.PullRequest.ReviewRequests.Node
          nonisolated public struct Node: GitHubGraphQL.SelectionSet {
            @_spi(Unsafe) public let __data: DataDict
            @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

            @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.ReviewRequest }
            @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
              .field("__typename", String.self),
              .field("requestedReviewer", RequestedReviewer?.self),
            ] }
            @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
              PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.self
            ] }

            public var requestedReviewer: RequestedReviewer? { __data["requestedReviewer"] }

            /// Repository.PullRequest.ReviewRequests.Node.RequestedReviewer
            nonisolated public struct RequestedReviewer: GitHubGraphQL.SelectionSet {
              @_spi(Unsafe) public let __data: DataDict
              @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

              @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Unions.RequestedReviewer }
              @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                .field("__typename", String.self),
                .inlineFragment(AsUser.self),
                .inlineFragment(AsBot.self),
                .inlineFragment(AsTeam.self),
                .inlineFragment(AsEnterpriseTeam.self),
                .inlineFragment(AsMannequin.self),
              ] }
              @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.self
              ] }

              public var asUser: AsUser? { _asInlineFragment() }
              public var asBot: AsBot? { _asInlineFragment() }
              public var asTeam: AsTeam? { _asInlineFragment() }
              public var asEnterpriseTeam: AsEnterpriseTeam? { _asInlineFragment() }
              public var asMannequin: AsMannequin? { _asInlineFragment() }

              /// Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsUser
              nonisolated public struct AsUser: GitHubGraphQL.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.User }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("login", String.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.self,
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsUser.self
                ] }

                public var login: String { __data["login"] }
              }

              /// Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsBot
              nonisolated public struct AsBot: GitHubGraphQL.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Bot }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("login", String.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.self,
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsBot.self
                ] }

                public var login: String { __data["login"] }
              }

              /// Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsTeam
              nonisolated public struct AsTeam: GitHubGraphQL.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Team }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("slug", alias: "name", String.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.self,
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsTeam.self
                ] }

                public var name: String { __data["name"] }
              }

              /// Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsEnterpriseTeam
              nonisolated public struct AsEnterpriseTeam: GitHubGraphQL.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.EnterpriseTeam }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("slug", alias: "name", String.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.self,
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsEnterpriseTeam.self
                ] }

                public var name: String { __data["name"] }
              }

              /// Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsMannequin
              nonisolated public struct AsMannequin: GitHubGraphQL.InlineFragment {
                @_spi(Unsafe) public let __data: DataDict
                @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

                public typealias RootEntityType = PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer
                @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Mannequin }
                @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
                  .field("login", String.self),
                ] }
                @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.self,
                  PullRequestDetailsQuery.Data.Repository.PullRequest.ReviewRequests.Node.RequestedReviewer.AsMannequin.self
                ] }

                public var login: String { __data["login"] }
              }
            }
          }
        }

        /// Repository.PullRequest.Repository
        nonisolated public struct Repository: GitHubGraphQL.SelectionSet {
          @_spi(Unsafe) public let __data: DataDict
          @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

          @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.Repository }
          @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
            .field("__typename", String.self),
            .field("viewerPermission", GraphQLEnum<GitHubGraphQL.RepositoryPermission>?.self),
            .field("mergeCommitAllowed", Bool.self),
            .field("squashMergeAllowed", Bool.self),
            .field("rebaseMergeAllowed", Bool.self),
          ] }
          @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
            PullRequestDetailsQuery.Data.Repository.PullRequest.Repository.self
          ] }

          public var viewerPermission: GraphQLEnum<GitHubGraphQL.RepositoryPermission>? { __data["viewerPermission"] }
          public var mergeCommitAllowed: Bool { __data["mergeCommitAllowed"] }
          public var squashMergeAllowed: Bool { __data["squashMergeAllowed"] }
          public var rebaseMergeAllowed: Bool { __data["rebaseMergeAllowed"] }
        }

        public typealias Author = PullRequestSummaryFields.Author
      }
    }
  }
}
