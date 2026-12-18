# Review instructions

Failure in this repo means broken Skylight calendar/photo/list sync, leaking Skylight credentials, or SwiftPM build/test regressions. Those are always Important.

- Every claim about behavior needs a file path and line number as evidence.
- If a bug is part of a pattern, name the pattern so every call site gets fixed.
- Check error handling and retry/backoff behavior on external Skylight API failures.
- Skip `.build/`, lockfiles, and anything `swift test` already checks.
- Style and naming are a Nit. Report five of those at most.
