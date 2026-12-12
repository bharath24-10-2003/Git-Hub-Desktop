# GitHub GraphQL operations

`Queries/` contains the GitHub GraphQL operations. Apollo generates the `GitHubGraphQL` Swift package at the repository root, and the app imports it as a local package.

Save the [public GitHub schema](https://docs.github.com/en/graphql/overview/public-schema) as `GraphQL/schema.graphqls`. Run the Apollo CLI version pinned in the Xcode workspace's `Package.resolved` from the repository root.

```sh
apollo-ios-cli generate
```

Commit changes to operations and their generated Swift files together.
