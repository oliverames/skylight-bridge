---
name: verify
description: Verify skylight-bridge changes with the tests on GitHub's macOS runners. Use before committing, when asked to verify or check a change, or before handoff in skylight-bridge (Mac menu bar app, Skylight API sync, SwiftPM package).
---

# Verify skylight-bridge

Tests and builds run on GitHub's macOS runners, not on Oliver's Macs. Don't run `swift test`, `xcodebuild test`, `make test` or the check script on a local Mac.

## Steps

1. Commit on a branch, push it and open a pull request. `ci.yml` runs the checks on macOS 27 with the newest Xcode GitHub offers:
   ```bash
   gh pr create --repo oliverames/skylight-bridge --fill
   gh pr checks --repo oliverames/skylight-bridge --watch
   ```
   For a branch without a pull request, use `gh workflow run ci.yml --repo oliverames/skylight-bridge --ref <branch>`.
2. When a check fails, read it with `gh run view <run-id> --repo oliverames/skylight-bridge --log-failed`, fix it and push again.
3. Cover malformed or unauthorized API responses with a test that fails cleanly without exposing tokens.
4. Report the run link, its result and the test counts.
