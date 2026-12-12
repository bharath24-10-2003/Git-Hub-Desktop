// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) @_spi(Unsafe) import ApolloAPI

nonisolated public struct DisablePullRequestAutoMergeInput: InputObject {
  @_spi(Unsafe) public private(set) var __data: InputDict

  @_spi(Unsafe) public init(_ data: InputDict) {
    __data = data
  }

  public init(
    clientMutationId: GraphQLNullable<String> = nil,
    pullRequestId: ID,
    includeStack: GraphQLNullable<Bool> = nil
  ) {
    __data = InputDict([
      "clientMutationId": clientMutationId,
      "pullRequestId": pullRequestId,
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

  public var includeStack: GraphQLNullable<Bool> {
    get { __data["includeStack"] }
    set { __data["includeStack"] = newValue }
  }
}
