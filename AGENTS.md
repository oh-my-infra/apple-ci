# Apple CI maintenance

## Read first

- Read `README.md`, `docs/onboarding.md`, `docs/credentials.md`, and the workflow or Fastlane lane being changed. Check Git status and preserve concurrent edits; do not reset, clean, stash, force-push, or switch branches without instruction.
- This public repository owns reusable Apple signing/release workflows, shared Fastlane lanes, and the Bundle ID/capability helper. App behavior, app-side triggers and release approval belong to the caller repository.

## Contracts and credentials

- Keep caller inputs, outputs, explicit secret mappings, upload/publish controls, tag validation, and readonly Match defaults compatible. Document intentional contract changes and the caller migration required.
- Preserve immutable signed calendar tags and full-SHA workflow pins. Do not move tags, replace existing releases, weaken signature checks, or update downstream callers as an incidental change.
- Never commit or print signing assets, secret values, production configuration, or recovery copies. Match assets belong in the private signing repository; secret handling and rotation follow `docs/credentials.md`.
- Match writes, credential creation/revocation, capability changes with `--apply`, TestFlight uploads, notarization and publication require authorization for that specific operation. A documentation or workflow edit does not authorize them.

## Validation and handoff

- For relevant code changes use the checks in `.github/workflows/ci.yml`: Ruby syntax and unit tests, Fastlane lane discovery, actionlint, shellcheck, and `scripts/check-secrets.sh`. Inspect their prerequisites before installing tools; do not install or upgrade dependencies merely to edit documentation.
- Keep tests synthetic. A non-publishing workflow can still access Apple credentials or services; do not dispatch one as an automatic documentation check.
- If checks are explicitly skipped, report that fact. Passing static checks is not a signing, notarization or upload receipt.
- Update the onboarding or credential guide when its procedure changes, and the README when entry points change. Handoff includes the commit, checks actually run, compatibility impact, and any authorized rollout still outstanding.

## Delivery

- Use a topic branch and a PR against the latest `main`. Verify the exact head, required `Validate shared automation` check and resolved discussions before squash merge. Confirm main CI on the resulting commit.
- Review failures before retrying the same revision. Check for existing tags and downstream runs before any release action. A merge grants no release or credential authority. Report the commit, run and remaining external checks.

## Issue 与验收

简单修改可直接提 PR。跨次跟进、待决策或需要实际体验的任务先开 Bug、Feature 或 Task，写清验收条件，关联组织私有 Project。公开内容必须脱敏。
优先级用 `priority:P0`、`priority:P1` 或 `priority:P2`，依赖决策、受阻或待体验时分别加 `needs:decision`、`blocked` 或 `needs:verification`。
需要体验时用 `Refs #编号` 关联 PR，保留 Issue 到验收通过再关闭。自动化通过只说明已完成对应检查。
Ruby 依赖在 `apple-ci` 统一维护，安全更新也要核对两个调用方的 Gemfile 与锁文件。
