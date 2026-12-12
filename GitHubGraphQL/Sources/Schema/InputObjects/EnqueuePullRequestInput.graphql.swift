// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) @_spi(Unsafe) import ApolloAPI

nonisolated public struct EnqueuePullRequestInput: InputObject {
  @_spi(Unsafe) public private(set) var __data: InputDict

  @_spi(Unsafe) public init(_ data: InputDict) {
    __data = data
  }

  public init(
    clientMutationId: GraphQLNullable<String> = nil,
    pullRequestId: ID,
    jump: GraphQLNullable<Bool> = nil,
    expectedHeadOid: GraphQLNullable<GitObjectID> = nil
  ) {
    __data = InputDict([
      "clientMutationId": clientMutationId,
      "pullRequestId": pullRequestId,
      "jump": jump,
      "expectedHeadOid": expectedHeadOid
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

  public var jump: GraphQLNullable<Bool> {
    get { __data["jump"] }
    set { __data["jump"] = newValue }
  }

  public var expectedHeadOid: GraphQLNullable<GitObjectID> {
    get { __data["expectedHeadOid"] }
    set { __data["expectedHeadOid"] = newValue }
  }
}
