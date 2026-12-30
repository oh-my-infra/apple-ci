# Apple CI

Shared, secret-free signing and release automation maintained in
`oh-my-infra/apple-ci` for Apple apps owned by `oh-my-brew` and `oh-my-app`.

This public repository contains:

- reusable GitHub Actions workflows for Developer ID and TestFlight releases;
- shared Fastlane lanes imported by each app repository;
- an optional [iOS archive symbol gate](docs/onboarding.md#ios-archive-symbols) for private callers;
- an idempotent App Store Connect Bundle ID/capability helper.

Maintenance starts with [AGENTS.md](AGENTS.md) and this repository’s onboarding
and credential guides. This public repository remains secret-free.

Signing assets are stored separately in the private
`assassinor/apple-signing` Match repository. Never commit certificates,
provisioning profiles, API keys, passwords, or deploy keys here.

Start with [the onboarding guide](docs/onboarding.md). Credential bootstrap and
rotation are documented in [the credential runbook](docs/credentials.md).

## Versioning

Releases use immutable, signed `vYYYY.MM.DD.N` tags. `N` starts at `1` for each
date and is never zero-padded. Historical `v1.0.x` tags remain valid and are not
renamed or moved. App callers pin the shared Fastfile to the calendar tag and
the reusable workflow to its corresponding full commit SHA.

For tag-triggered publishing, the shared lanes query GitHub's tag object API and
require a valid cryptographic signature before accessing Match or Apple
credentials. Annotated but unsigned tags are rejected.

App callers can also opt into [compact product tags](docs/onboarding.md#compact-product-tags).
This does not change the shared library's own release format.

## Namespace migration

Consumers use `oh-my-infra/apple-ci` for both the Fastfile import URL and the
reusable workflow reference. Pin the import to the current signed calendar tag
and the workflow to its corresponding full commit SHA; GitHub Actions does not
redirect the former `assassinor/apple-ci` workflow references. Internal Actions
are pinned to the full commits resolved from their existing major tags.

`miniTools` distributes signed macOS builds directly. Its candidate promotion
uses `oh-my-infra/brew-ci`. Each app owns its release triggers and update policy.

## Dependency maintenance

Use the [coordinated upgrade procedure](docs/onboarding.md#coordinated-upgrades)
to refresh the Ruby lockfile and check each caller’s Fastfile and workflow pins
with `ruby scripts/check_callers.rb TAG APP_DIR ...`.

## Local maintenance checks

Use [AGENTS.md](AGENTS.md) for change boundaries and `.github/workflows/ci.yml`
for the check list and prerequisites. Relevant checks include Ruby unit tests,
Fastlane lane discovery, actionlint, shellcheck and `scripts/check-secrets.sh`.
Static checks do not authorize a signing operation or release.
