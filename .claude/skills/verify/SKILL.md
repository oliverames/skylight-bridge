---
name: verify
description: Run targeted local verification for skylight-bridge changes before committing.
---

# Verify skylight-bridge

Run targeted checks for what changed before committing or handing off.

## Steps

1. Run the project checks:
   ```bash
   swift build
swift test
   ```
2. Verify malformed/unauthorized API responses fail cleanly without exposing tokens.
3. Report the exact commands run, exit codes, and observed output.
