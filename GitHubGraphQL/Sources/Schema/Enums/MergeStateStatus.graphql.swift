// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

nonisolated public enum MergeStateStatus: String, EnumType {
  case dirty = "DIRTY"
  case unknown = "UNKNOWN"
  case blocked = "BLOCKED"
  case behind = "BEHIND"
  /// **Deprecated**: DRAFT state will be removed from this enum and `isDraft` should be used instead Use PullRequest.isDraft instead. Removal on 2021-01-01 UTC.
  case draft = "DRAFT"
  case unstable = "UNSTABLE"
  case hasHooks = "HAS_HOOKS"
  case clean = "CLEAN"
}
