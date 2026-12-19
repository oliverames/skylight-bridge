---
name: verify
description: Run targeted local verification for skylight-bridge changes. Use before committing, when asked to verify or check a change, or before handoff in skylight-bridge (Mac menu bar app, Skylight API sync, SwiftPM package).
---

# Verify skylight-bridge

Run only the checks that cover what changed, then report them.

Run `bash script/check.sh` as the pre-PR gate; it runs every fast check and lists failures.

## Steps

1. Build and run the package tests, wrapped in `apple-development:apple-dev`'s `build-slots/scripts/slot-run.sh`:
   ```bash
   SLOT=~/Developer/Projects/personal-plugins/plugins/apple-development/skills/apple-dev/build-slots/scripts/slot-run.sh
   "$SLOT" skylight-bridge swift build
   "$SLOT" skylight-bridge swift test
   ```
   Narrow with `swift test --filter SkylightBridgeTests.<TestCase>` when only one area changed.
2. Verify malformed or unauthorized API responses fail cleanly without exposing tokens.
3. Report the exact commands, exit codes, and observed output.
