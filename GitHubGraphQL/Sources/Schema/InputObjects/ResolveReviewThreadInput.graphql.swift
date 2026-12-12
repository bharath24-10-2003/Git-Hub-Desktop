// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) @_spi(Unsafe) import ApolloAPI

nonisolated public struct ResolveReviewThreadInput: InputObject {
  @_spi(Unsafe) public private(set) var __data: InputDict

  @_spi(Unsafe) public init(_ data: InputDict) {
    __data = data
  }

  public init(
    clientMutationId: GraphQLNullable<String> = nil,
    resolutionReason: GraphQLNullable<GraphQLEnum<PullRequestReviewThreadResolutionReason>> = nil,
    threadId: ID
  ) {
    __data = InputDict([
      "clientMutationId": clientMutationId,
      "resolutionReason": resolutionReason,
      "threadId": threadId
    ])
  }

  public var clientMutationId: GraphQLNullable<String> {
    get { __data["clientMutationId"] }
    set { __data["clientMutationId"] = newValue }
  }

  public var resolutionReason: GraphQLNullable<GraphQLEnum<PullRequestReviewThreadResolutionReason>> {
    get { __data["resolutionReason"] }
    set { __data["resolutionReason"] = newValue }
  }

  public var threadId: ID {
    get { __data["threadId"] }
    set { __data["threadId"] = newValue }
  }
}
