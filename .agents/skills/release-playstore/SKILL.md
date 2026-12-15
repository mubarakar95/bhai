---
name: release-playstore
description: >-
  Automate releasing the Bhai App to Google Play Store via GitHub Actions.
  Use whenever the user asks to build, release, deploy, or publish a new
  version to Google Play (production, internal, beta, or alpha).
---

# Release to Google Play Store

Use this runbook to verify, version-bump, push, and trigger the GitHub Actions
workflow `.github/workflows/deploy_playstore.yml`.

## Prerequisites

1. Verify GitHub CLI authentication:
   ```zsh
   gh auth status
   ```
   If not authenticated, stop and ask the user to run `gh auth login` (and ensure
   `git config user.name` / `user.email` and `git push` access are configured).
2. Verify current branch is `main` and check `git status -s`.
   - If there are unrelated untracked/modified files the user didn't ask to
     include, confirm with the user before staging/committing them.

## Steps

1. **Run local quality gates:**
   ```zsh
   flutter analyze --no-fatal-infos --no-fatal-warnings
   flutter test
   ```
   Do not proceed if tests or analyzer errors fail.

2. **Bump version in `pubspec.yaml`:**
   - Read `version: X.Y.Z+N` in `pubspec.yaml`.
   - Always strictly increment the Android `versionCode` (`N` -> `N + 1`).
   - Increment patch (`Z` -> `Z + 1`) by default unless the user specified a
     different version name (e.g., `1.2.1+39` -> `1.2.2+40`).

3. **Commit and push to `origin main`:**
   - Stage the release changes (`pubspec.yaml` plus any feature changes for the
     release), commit with a clear message such as
     `Release X.Y.Z+N to Google Play <track>`, and run `git push origin main`.

4. **Trigger the Play Store deployment workflow:**
   - Default track is `production` (valid options: `production`, `internal`,
     `beta`, `alpha`).
   ```zsh
   gh workflow run deploy_playstore.yml -f track=<track>
   ```

5. **Watch and verify the workflow run:**
   - Wait a few seconds for GitHub to register the run, then fetch the latest
     run ID and watch it to completion:
   ```zsh
   sleep 5
   RUN_ID="$(gh run list --workflow=deploy_playstore.yml --limit 1 --json databaseId --jq '.[0].databaseId')"
   gh run watch "$RUN_ID" --exit-status
   ```
   - Report the workflow run URL (`gh run view "$RUN_ID" --json url --jq '.url'`),
     the released version (`X.Y.Z+N`), and the target track.
