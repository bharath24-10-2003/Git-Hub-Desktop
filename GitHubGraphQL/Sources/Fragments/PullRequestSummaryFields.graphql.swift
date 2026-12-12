// @generated
// This file was automatically generated and should not be edited.

@_exported import ApolloAPI
@_spi(Execution) @_spi(Unsafe) import ApolloAPI

nonisolated public struct PullRequestSummaryFields: GitHubGraphQL.SelectionSet, Fragment {
  public static var fragmentDefinition: StaticString {
    #"fragment PullRequestSummaryFields on PullRequest { __typename number title state isDraft updatedAt author { __typename login } }"#
  }

  @_spi(Unsafe) public let __data: DataDict
  @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

  @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Objects.PullRequest }
  @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
    .field("__typename", String.self),
    .field("number", Int.self),
    .field("title", String.self),
    .field("state", GraphQLEnum<GitHubGraphQL.PullRequestState>.self),
    .field("isDraft", Bool.self),
    .field("updatedAt", GitHubGraphQL.DateTime.self),
    .field("author", Author?.self),
  ] }
  @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
    PullRequestSummaryFields.self
  ] }

  public var number: Int { __data["number"] }
  public var title: String { __data["title"] }
  public var state: GraphQLEnum<GitHubGraphQL.PullRequestState> { __data["state"] }
  public var isDraft: Bool { __data["isDraft"] }
  public var updatedAt: GitHubGraphQL.DateTime { __data["updatedAt"] }
  public var author: Author? { __data["author"] }

  /// Author
  nonisolated public struct Author: GitHubGraphQL.SelectionSet {
    @_spi(Unsafe) public let __data: DataDict
    @_spi(Unsafe) public init(_dataDict: DataDict) { __data = _dataDict }

    @_spi(Execution) public static var __parentType: any ApolloAPI.ParentType { GitHubGraphQL.Interfaces.Actor }
    @_spi(Execution) public static var __selections: [ApolloAPI.Selection] { [
      .field("__typename", String.self),
      .field("login", String.self),
    ] }
    @_spi(Execution) public static var __fulfilledFragments: [any ApolloAPI.SelectionSet.Type] { [
      PullRequestSummaryFields.Author.self
    ] }

    public var login: String { __data["login"] }
  }
}
