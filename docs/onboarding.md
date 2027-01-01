# Existing app onboarding

Use this process when a working local Apple app is ready for GitHub signing and
release automation. It does not create an app or Xcode project.

## Repository defaults

- macOS app: propose `oh-my-app/<repo>`, public.
- iOS app: propose `oh-my-app/<repo>`, private.
- Confirm the owner, name, and visibility before creating a GitHub repository.
- Apple Developer Team: `566UG6DQ7E`.

## Inspect before changing

1. Require a clean Git worktree and inspect the remote/default branch.
2. Identify the platform, Xcode project/workspace or Swift package, schemes,
   release scripts, Bundle IDs, entitlements, and existing workflows.
3. Select `macos-developer-id.yml` for direct macOS distribution or
   `ios-testflight.yml` for App Store/TestFlight distribution.
4. Preserve project-specific triggers, version rules, packaging, artifact names,
   and release notes.

## Add the app-side contract

Add a locked Fastlane dependency, `fastlane/Appfile`, `fastlane/Matchfile`, a
thin `fastlane/Fastfile`, optional `fastlane/capabilities.yml`, and a caller
workflow. Import the shared Fastfile from `oh-my-app/apple-ci` at an immutable
signed calendar tag (`vYYMMDD.x` or historical `vYYYY.MM.DD.N`) and call the reusable workflow at the
corresponding full commit SHA.

Publishing tags must be created with `git tag -s`. The shared lane verifies the
GitHub tag object's cryptographic signature and rejects lightweight, annotated
but unsigned, invalid, or mismatched tags before reading Apple credentials.

Caller workflows explicitly map these standard secrets:

- `APPLE_ASC_KEY_ID`
- `APPLE_ASC_ISSUER_ID`
- `APPLE_ASC_PRIVATE_KEY_BASE64`
- `APPLE_MATCH_PASSWORD`
- `APPLE_MATCH_GIT_PRIVATE_KEY`

Apps with optional Sentry reporting may also map `SENTRY_DSN`. The reusable
iOS workflow passes it to Fastlane through the job environment. Fastlane writes
the value to a runner-private temporary xcconfig, passes only that file path to
`xcodebuild`, and removes the file during cleanup. It is never committed,
printed, or stored in the app repository.

The shared iOS lane writes manual signing settings to the caller's selected
application target before archiving. It intentionally avoids passing
`PROVISIONING_PROFILE_SPECIFIER`, `DEVELOPMENT_TEAM`, or `CODE_SIGN_IDENTITY` as
global `xcodebuild` arguments because Swift Package Manager dependency targets
do not accept application provisioning profiles. By default the scheme name is
used as the signing target. Callers whose scheme and application target names
differ should pass `signing_targets` to `shared_ios_testflight`.

Never use `secrets: inherit` across organizations.

### Compact product tags

Callers using signed `vyyMMdd.x` tags (for example `v261229.1`)
can call `apple_ci_compact_release_version(marketing_version: app_version, tag: tag)`
on a publishing push before invoking the shared iOS lane. It checks the date
in Shanghai at the instant of tagging, a positive sequence without leading
zeros and the exact Apple marketing version `yyMMdd.x.0`. It returns the
product version without the prefix (`261229.1`). The caller owns
sequence reservations across dates and its independent increasing build number.
The shared lanes still require a GitHub-verified annotated tag targeting a
commit, including at deferred upload. Existing `v`-prefixed callers keep their
calendar helper. Pin apple-ci separately by its signed tag and the corresponding
full workflow SHA.

### iOS archive symbols

Private callers can set `sentry-dsyms: true` and explicitly pass `SENTRY_DSN`
and `SENTRY_AUTH_TOKEN`. Pin both the new Fastfile release and its workflow SHA
together. Keep the app lane calling `shared_ios_testflight`. The default is off
and preserves the existing in-lane upload for other callers.

The opted-in lane defers publishing, verifies the main archive binary, dSYM
and exported IPA UUIDs for every architecture, and checks both app plists
against the requested bundle, version, build and injected `SENTRY_DSN` without
printing or retaining its value in the manifest. Only the main DWARF file and
`manifest.json` are retained in `ios-symbols-<run_number>-<run_attempt>` for
30 days. Treat this artifact as private. Its manifest contains `bundle_id`,
`version`, `build`, `commit`, `executable`, `uuids`, `sha256` and `ipa_sha256`.
No app bundle, signing material or source bundle belongs in this artifact.

Provide an executable `scripts/upload-sentry-dsyms.sh` in the app repository.
On publishing pushes it receives `--prepared <directory>`, pinned `sentry-cli`
on PATH and the Sentry token only in this step. Check the manifest and file
digest, constrain the destination, wait for processing and verify every UUID
in Sentry. Return nonzero on any failure. The workflow only then runs
`shared_ios_upload_verified`, which rechecks the signed tag, commit, build
and IPA digest. Manual runs validate and retain symbols without sending them
or publishing. To retry only the symbols, use the same hook on the trusted
original artifact. Never substitute a rebuilt binary for a missing archive.

Prefer organization secrets with selected-repository access. Before configuring
them, check the organization plan and repository visibility. GitHub Free does
not expose organization secrets to private repositories, so a private app in a
Free organization must use repository-level secrets with the same names.

## Configure secret access for a new repository

For a public `oh-my-app` repository, do not read or copy secret values. Add the new
repository to the selected-repository policy of each existing organization
secret with the per-repository additive API. Do not replace the existing
selected-repository list. Afterward, verify that all five secrets preserve the
previous repositories and include the new repository.

For a private `oh-my-app` repository while the organization is on GitHub Free,
configure the five names as repository secrets. On any trusted Mac with access
to the approved recovery store, verify all five values documented in the
[credential runbook](credentials.md), then stream each value directly into its
matching GitHub secret without displaying or logging it. A validated Keychain
cache may supply the values. Resolve the ASC private key account from the current
`APPLE_ASC_KEY_ID` so key rotation does not leave a hard-coded Key ID behind.

If any recovery value is missing, stop onboarding. Do not silently create a new
ASC key, Match password, certificate, or deploy key. A local login Keychain is a
cache and must not be assumed to synchronize through iCloud.

Normal app onboarding never enables Match writes. Only an explicitly authorized
certificate/profile maintenance operation may set
`APPLE_MATCH_WRITE_SESSION=1`, and it must clear the flag after the serialized
write session.

## Validate and roll out

Run capability reconciliation without `--apply` first. Use a manual workflow
dispatch with publishing/upload disabled, then perform one real canary. Remove
legacy repository P12/profile/API secrets only after the canary succeeds.

Creating an App Store Connect app record, accepting agreements, requesting a
managed capability, and creating new Apple credentials remain explicit manual
checkpoints.

## Coordinated upgrades

Keep the signed tag and workflow commit paired when changing owners. For tags
that predate the transfer, set `ENV["MATCH_GIT_URL"]` to
`git@github.com:oh-my-app/apple-signing.git` before importing the shared
Fastfile and update the caller's Matchfile to match. Keep Match read-only.


1. Resolve Fastlane in `apple-ci` first. Review transitive changes, advisory
   fixes, the Ruby and Darwin platforms and lockfile checksums. Run
   `BUNDLE_FROZEN=true bundle install`, the CI tests and `bundle exec fastlane lanes`.
   Merge after CI passes. The bundle baseline is the reviewed `apple-ci` commit.
2. Copy its `Gemfile` and `Gemfile.lock` together into each participating app
   after reviewing local differences. Each caller installs its own locked bundle.
   A dependency-only update does not require a new shared release.
3. For shared lane or workflow changes, adopt a reviewed, published signed tag.
   Update the Fastfile import and every reusable workflow SHA in the same app PR.
   From the baseline checkout, use Ruby 3.4 and authenticated GitHub CLI access
   to check the standard import form above and all local caller checkouts.

   ```sh
   ruby scripts/check_callers.rb v261231.1 ../mac-app ../ios-app
   ```

   The checker reads local files and GitHub tag metadata. It requires the
   standard literal `url`, `path`, `branch` import in that order with double
   quotes. It never evaluates caller code or writes to a checkout.
4. Run each caller's CI and its authorized no-upload signing rehearsal before
   release. Check external effects first. `publish: false` alone still permits
   macOS notarization. Keep Match read-only. Roll back through reviewed PRs
   restoring the previous bundle or tag and SHA pair. Never retarget a tag.
