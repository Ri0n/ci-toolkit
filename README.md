# CI toolkit

Shared GitHub Actions infrastructure for Psi, QCA, Iris, MatterLeast, AnyKeep and other projects.

Keep dependency locks, product build flags, application version codes and release policies in each consuming repository. Pin actions to a reviewed commit SHA (or an immutable release tag). The workflows here have their own tests.

## Versioned checkout

```yaml
steps:
  - uses: Ri0n/ci-toolkit/actions/checkout-source@main
    id: source
    with:
      mainline: master
  - run: cat .version
```

Use `actions/prepare-version` instead after your own checkout. Both resolve an explicit `version`, an existing `.version`, or a version from Git history, in that order. The source is the PR head by default for a PR; explicitly supplying `ref` to checkout-source counts the checked-out revision. The mainline defaults to the calling repository's default branch. A release tag `vX.Y` resets the first-parent mainline counter; the release itself is `X.Y`, subsequent commits are `X.Y.N`. Branches at the same mainline point intentionally share a version; do not use it as a unique build ID.

The resolver fetches commit metadata in a separate temporary bare repository with `--filter=tree:0`, leaving the shallow build checkout untouched. It expects readable Git history (the intended consumers are public repositories); private sources may need separate authentication. No Android versionCode or release publishing is performed here.

The example uses `@main` for development only. Pin production integrations before adoption.

## Provenance

The version actions and tests are adapted from [MatterLeast PR #671](https://github.com/Ri0n/matterleast/pull/671). The original GPL-3.0 license text is retained in [COPYING](COPYING).
