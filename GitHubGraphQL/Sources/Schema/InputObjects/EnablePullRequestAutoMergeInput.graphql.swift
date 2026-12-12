// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) @_spi(Unsafe) import ApolloAPI

nonisolated public struct EnablePullRequestAutoMergeInput: InputObject {
  @_spi(Unsafe) public private(set) var __data: InputDict

  @_spi(Unsafe) public init(_ data: InputDict) {
    __data = data
  }

  public init(
    clientMutationId: GraphQLNullable<String> = nil,
    pullRequestId: ID,
    commitHeadline: GraphQLNullable<String> = nil,
    commitBody: GraphQLNullable<String> = nil,
    mergeMethod: GraphQLNullable<GraphQLEnum<PullRequestMergeMethod>> = nil,
    authorEmail: GraphQLNullable<String> = nil,
    expectedHeadOid: GraphQLNullable<GitObjectID> = nil,
    includeStack: GraphQLNullable<Bool> = nil
  ) {
    __data = InputDict([
      "clientMutationId": clientMutationId,
      "pullRequestId": pullRequestId,
      "commitHeadline": commitHeadline,
      "commitBody": commitBody,
      "mergeMethod": mergeMethod,
      "authorEmail": authorEmail,
      "expectedHeadOid": expectedHeadOid,
      "includeStack": includeStack
    ])
  }

  public var clientMutationId: GraphQLNullable<String> {
    get { __data["clientMutationId"] }
    set { __data["clientMutationId"] = newValue }
  }

  public var pullRequestId: ID {
    get { __data["pullRequestId"] }
    set { __data["pullRequestId"] = newValue }
  }

  public var commitHeadline: GraphQLNullable<String> {
    get { __data["commitHeadline"] }
    set { __data["commitHeadline"] = newValue }
  }

  public var commitBody: GraphQLNullable<String> {
    get { __data["commitBody"] }
    set { __data["commitBody"] = newValue }
  }

  public var mergeMethod: GraphQLNullable<GraphQLEnum<PullRequestMergeMethod>> {
    get { __data["mergeMethod"] }
    set { __data["mergeMethod"] = newValue }
  }

  public var authorEmail: GraphQLNullable<String> {
    get { __data["authorEmail"] }
    set { __data["authorEmail"] = newValue }
  }

  public var expectedHeadOid: GraphQLNullable<GitObjectID> {
    get { __data["expectedHeadOid"] }
    set { __data["expectedHeadOid"] = newValue }
  }

  public var includeStack: GraphQLNullable<Bool> {
    get { __data["includeStack"] }
    set { __data["includeStack"] = newValue }
  }
}
