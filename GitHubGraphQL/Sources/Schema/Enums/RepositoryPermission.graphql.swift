// @generated
// This file was automatically generated and should not be edited.

@_spi(Internal) import ApolloAPI

nonisolated public enum RepositoryPermission: String, EnumType {
  case admin = "ADMIN"
  case maintain = "MAINTAIN"
  case write = "WRITE"
  case moderate = "MODERATE"
  /// **Deprecated**: TRIAGE_PLUS has been renamed to MODERATE. Use MODERATE instead. Removal on 2027-04-01 UTC.
  case triagePlus = "TRIAGE_PLUS"
  case triage = "TRIAGE"
  case read = "READ"
}
